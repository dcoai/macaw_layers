defmodule Macaw.Layers.UrlTest do
  @moduledoc """
  A URL is a kernel term (spec/01 §8.2): well formed or not by its value, whatever host
  reads it, written and read as `$url`, judged again when written, and digested as any
  struct is. A fault names the reason and never quotes the URL.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Macaw.Base.{Encoding, Vocabulary}
  alias Macaw.Layers.{Form, Url}

  doctest Url

  # A fault as layers words it (spec/01 §3).
  defp format(fault), do: Macaw.Base.Fault.format(fault, words: &Macaw.Layers.Words.words/1)

  # A document holding URLs anywhere: under `url`, or in a list under `urls`.
  defmodule Page do
    @behaviour Macaw.Base.Version
    @behaviour Macaw.Layers.Document
    @behaviour Macaw.Layers.Form

    defmodule Tags do
      use Macaw.Layers.Tags, live: []
    end

    @impl Macaw.Base.Version
    def current, do: 1
    @impl Macaw.Base.Version
    def step(_doc, from), do: raise("Page has no step from #{from}")
    @impl Macaw.Layers.Document
    def validate(_doc), do: :ok
    @impl Macaw.Layers.Form
    def tags, do: Tags
    @impl Macaw.Layers.Form
    def keys, do: Vocabulary.table([:url, :urls])
    @impl Macaw.Layers.Form
    def atoms, do: Vocabulary.table([])
  end

  @widest Url.Policy.new!(
            schemes: ["https", "http", "data"],
            hosts: :any,
            data: ["image/png", "image/jpeg", "image/webp"]
          )

  defp url!(text, opts \\ []) do
    {:ok, url} = Url.new(text, opts)
    url
  end

  @tag verifies: "url-term-structure"
  test "a URL is well formed by its value: each refusal, and what passes" do
    for good <- [
          "https://tiles.example/{z}/{x}/{y}.png",
          "http://a.example:8080/p?q=1#f",
          "data:image/png;base64,iVBORw0KGgo=",
          "javascript:alert(1)",
          "ftp://files.example/x",
          "HTTPS://A.EXAMPLE/"
        ],
        do: assert({:ok, %Url{text: ^good}} = Url.new(good))

    refusals = [
      {"/relative/path", :relative},
      {"//host.example/x", :relative},
      {"tiles.example/x.png", :relative},
      {"https://a.example/a b", :malformed},
      {"https://a.example/\nx", :malformed},
      {"https://a.example/\u0085", :malformed},
      {<<"https://a.example/", 0xFF>>, :malformed},
      {"https://a.example/{z", :malformed},
      {"https://a.example/{Z}", :malformed},
      {"https://a.example/{}", :malformed},
      {"data:image/png;base64", :malformed},
      {"https://user:secret@a.example/", :userinfo},
      {"https://user@a.example/", :userinfo},
      {"https:///path", :no_host},
      {"https:path", :no_host},
      {"https://a.example/{s}/x", :subdomains}
    ]

    for {text, reason} <- refusals, do: assert(Url.new(text) == {:error, reason}, inspect(text))

    assert Url.new(:not_text) == {:error, :malformed}
    assert Url.new("https://{s}.t.example/") == {:error, :subdomains}
    assert Url.new("https://t.example/", subdomains: ["a"]) == {:error, :subdomains}
    assert Url.new("https://{s}.t.example/", subdomains: ["A_b"]) == {:error, :subdomains}
    assert Url.new("https://{s}.t.example/", subdomains: :a) == {:error, :subdomains}
  end

  @tag verifies: "url-term-structure"
  test "a URL's scheme, hosts and data type, as a policy reads them" do
    tiles = url!("https://{s}.Tile.example:443/{z}.png", subdomains: ["a", "b"])
    assert Url.text(tiles) == "https://{s}.Tile.example:443/{z}.png"
    assert Url.scheme(tiles) == "https"
    assert Url.hosts(tiles) == ["a.tile.example", "b.tile.example"]
    assert Url.data_type(tiles) == nil

    data = url!("data:Image/PNG;base64,AAAA")
    assert {Url.scheme(data), Url.hosts(data), Url.data_type(data)} == {"data", [], "image/png"}
    assert Url.data_type(url!("data:,plain")) == ""
    assert Url.hosts(url!("https://[::1]:8080/x")) == ["[::1]"]
    assert Url.hosts(url!("https://a.example/x@y:1")) == ["a.example"]
  end

  @tag verifies: "url-term-form"
  test "the map form is $url, a template's with its subdomains, and a reader refuses the rest at its path" do
    plain = url!("https://a.example/x.png")
    tiles = url!("https://{s}.t.example/{z}.png", subdomains: ["a", "b"])
    value = %{url: plain, urls: [tiles]}

    assert {:ok, map} = Form.to_map(value, Page)

    assert map == %{
             "url" => %{"$url" => "https://a.example/x.png"},
             "urls" => [%{"$url" => ["https://{s}.t.example/{z}.png", ["a", "b"]]}]
           }

    assert Form.from_map(map, Page) == {:ok, value}

    assert Form.from_map(%{"urls" => [%{"$url" => "/x"}]}, Page) ==
             {:error, [{[:urls, 0], {:url, :relative}}]}

    for payload <- [1, ["https://a.example/", []], ["https://a.example/"], %{}] do
      assert Form.from_map(%{"url" => %{"$url" => payload}}, Page) ==
               {:error, [{[:url], {:type, :url}}]}
    end
  end

  @tag verifies: "url-term-form"
  test "a struct that skipped new/2 is refused when written, and no fault quotes a URL" do
    secret = "https://user:hunter2@a.example/"

    assert Form.to_map(%{url: %Url{text: secret}}, Page) ==
             {:error, [{[:url], {:url, :userinfo}}]}

    assert {:error, [fault]} = Form.from_map(%{"url" => %{"$url" => secret}}, Page)

    for reason <- [:relative, :malformed, :userinfo, :no_host, :subdomains] do
      words = format({[:url], {:url, reason}})
      refute words =~ "hunter2"
      refute words =~ "{:url"
    end

    refute format(fault) =~ "hunter2"
    assert format({[:url], {:type, :url}}) =~ "a URL"
  end

  @tag verifies: "forms-terms"
  test "a URL is the kernel term $url in every type's table, as the table of terms gives it" do
    assert "$url" in Macaw.Layers.Tags.kernel()

    assert Form.to_map(%{url: url!("https://a.example/")}, Page) ==
             {:ok, %{"url" => %{"$url" => "https://a.example/"}}}

    assert {:ok, %{url: %Url{text: "https://a.example/"}}} =
             Form.from_map(%{"url" => %{"$url" => "https://a.example/"}}, Page)
  end

  @tag verifies: "url-term-digest"
  test "a document holding a URL digests by its text and subdomains" do
    a = %{url: url!("https://a.example/")}
    assert Encoding.digest(a) == Encoding.digest(%{url: url!("https://a.example/")})
    refute Encoding.digest(a) == Encoding.digest(%{url: url!("https://b.example/")})

    t1 = %{url: url!("https://{s}.t.example/", subdomains: ["a"])}
    t2 = %{url: url!("https://{s}.t.example/", subdomains: ["b"])}
    refute Encoding.digest(t1) == Encoding.digest(t2)
  end

  # -- generated URLs ---------------------------------------------------------------------

  defp label, do: string(?a..?z, min_length: 1, max_length: 6)

  defp segment do
    one_of([
      string(:alphanumeric, min_length: 1, max_length: 6),
      member_of(["{z}", "{x}", "{y}", "{tile_id}"])
    ])
  end

  defp web_url do
    gen all(
          scheme <- member_of(["https", "http", "HTTPS"]),
          host <- list_of(label(), min_length: 1, max_length: 3),
          template? <- boolean(),
          subdomains <- uniq_list_of(label(), min_length: 1, max_length: 3),
          port <- one_of([constant(""), map(integer(1..65_535), &":#{&1}")]),
          path <- list_of(segment(), max_length: 4),
          query <-
            one_of([constant(""), map(string(:alphanumeric, max_length: 5), &("?q=" <> &1))])
        ) do
      host = Enum.join(if(template?, do: ["{s}" | host], else: host), ".")
      text = "#{scheme}://#{host}#{port}/#{Enum.join(path, "/")}#{query}"
      {text, if(template?, do: subdomains, else: [])}
    end
  end

  defp data_url do
    gen(
      all(
        type <- member_of(["image/png", "image/jpeg", "image/svg+xml", "text/plain"]),
        body <- string(:alphanumeric, max_length: 12)
      ),
      do: {"data:#{type};base64,#{body}", []}
    )
  end

  @tag verifies: "url-term-form"
  property "every generated URL is well formed and round-trips through the map and JSON forms" do
    check all({text, subdomains} <- one_of([web_url(), data_url()])) do
      assert {:ok, url} = Url.new(text, subdomains: subdomains)
      value = %{url: url, urls: [url]}

      assert {:ok, map} = Form.to_map(value, Page)
      assert Form.from_map(map, Page) == {:ok, value}
      assert Form.to_map(elem(Form.from_map(map, Page), 1), Page) == {:ok, map}

      assert {:ok, json} = Form.to_json(value, Page)
      # The reader's policy is closed by default (spec/01 §8.3): every URL is refused
      # until a host allows it, and the widest policy allows all but the unsafe data types.
      assert Form.read(json, Page) ==
               {:error, [{[:url], {:url, :scheme}}, {[:urls, 0], {:url, :scheme}}]}

      expected =
        case Url.Policy.allows(@widest, url) do
          :ok -> {:ok, value}
          {:error, reason} -> {:error, [{[:url], {:url, reason}}, {[:urls, 0], {:url, reason}}]}
        end

      assert Form.read(json, Page, urls: @widest) == expected
    end
  end
end
