defmodule Macaw.Layers.Url.PolicyTest do
  @moduledoc """
  A host's URL policy (spec/01 §8.3): closed by default, bounded in what it can allow,
  narrowed but never loosened by a read, and held by `Form.read/3` over every URL a value
  holds; a refusal names the path and the reason, never the URL. Ported from visualize's
  untrusted_test "URLs".
  """
  use ExUnit.Case, async: true

  alias Macaw.Base.Vocabulary
  alias Macaw.Layers.{Form, Url}
  alias Macaw.Layers.Url.Policy

  doctest Policy

  # A fault as layers words it (spec/01 §3).
  defp format(fault), do: Macaw.Base.Fault.format(fault, words: &Macaw.Layers.Words.words/1)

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
    def keys, do: Vocabulary.table([:url, :title])
    @impl Macaw.Layers.Form
    def atoms, do: Vocabulary.table([])
  end

  defmodule Box do
    defstruct [:url]
  end

  @https Policy.new!(schemes: ["https"], hosts: :any)

  # The reason a JSON document holding `text` (a template's with `subdomains`) is refused
  # under the policy, or :ok.
  defp url_fault(text, policy, subdomains \\ []) do
    payload = if subdomains == [], do: text, else: [text, subdomains]
    json = JSON.encode!(%{"$version" => 1, "url" => %{"$url" => payload}})

    case Form.read(json, Page, urls: policy) do
      {:ok, %{url: %Url{}}} -> :ok
      {:error, [{[:url], {:url, reason}}]} -> reason
    end
  end

  @tag verifies: "url-policy-rules"
  test "https passes; javascript, file, ftp and a relative URL do not" do
    assert url_fault("https://tile.example/{z}/{x}/{y}.png", @https) == :ok
    assert url_fault("javascript:alert(1)//{z}{x}{y}", @https) == :scheme
    assert url_fault("file:///etc/{z}/{x}/{y}", @https) == :scheme
    assert url_fault("ftp://host/{z}/{x}/{y}", @https) == :scheme
    assert url_fault("/tiles/{z}/{x}/{y}.png", @https) == :relative
    assert url_fault("tile.example/{z}/{x}/{y}.png", @https) == :relative
  end

  @tag verifies: "url-policy-rules"
  test "data is an image of png, jpeg or webp, never svg, and only the types named" do
    images = Policy.new!(schemes: ["data"], data: ["image/png", "image/webp"])
    assert url_fault("data:image/png;base64,{z}{x}{y}", images) == :ok
    assert url_fault("DATA:image/webp,{z}{x}{y}", images) == :ok
    assert url_fault("data:image/jpeg,{z}", images) == :data_type
    assert url_fault("data:image/svg+xml,<svg>{z}{x}{y}", images) == :data_type
    assert url_fault("data:text/html,{z}{x}{y}", images) == :data_type
    assert url_fault("data:image/png,{z}", @https) == :scheme

    assert Policy.new(schemes: ["data"], data: ["image/svg+xml"]) ==
             {:error, [{[:data, 0], {:enum, ["image/png", "image/jpeg", "image/webp"]}}]}
  end

  @tag verifies: "url-policy-rules"
  test "http passes only where the policy allows it, and a narrowed policy cannot loosen that" do
    http = "http://tile.example/{z}/{x}/{y}.png"
    both = Policy.new!(schemes: ["https", "http"], hosts: :any)

    assert url_fault(http, @https) == :http
    assert url_fault(http, Policy.narrow!(@https, schemes: ["https", "http"])) == :http
    assert url_fault(http, both) == :ok
    assert url_fault(http, Policy.narrow!(both, schemes: ["https"])) == :http
    assert url_fault(http, Policy.new!(schemes: ["data"], data: ["image/png"])) == :scheme
  end

  @tag verifies: "url-policy-rules"
  test "a host list, its *.domain and its {s} checked for every subdomain, a read narrowing it" do
    url = "https://{s}.tile.example/{z}/{x}/{y}.png"
    abc = ["a", "b", "c"]
    hosts = &Policy.new!(schemes: ["https"], hosts: &1)

    assert url_fault(url, hosts.(["*.tile.example"]), abc) == :ok
    assert url_fault(url, hosts.(["a.tile.example", "b.tile.example"]), abc) == :host

    assert url_fault(url, hosts.(["A.tile.example", "b.tile.example", "c.tile.example"]), abc) ==
             :ok

    assert url_fault("https://tile.example/", hosts.(["*.tile.example"])) == :host
    assert url_fault("https://evil.example/{z}", hosts.(["*.tile.example"])) == :host
    assert url_fault("https://[::1]:8080/", hosts.(["[::1]"])) == :ok
    assert url_fault("https://EVIL.example/", hosts.(["evil.example"])) == :ok

    # A read naming a host the policy does not allow gains nothing.
    tiles = hosts.(["*.tile.example"])

    assert url_fault("https://evil.example/{z}", Policy.narrow!(tiles, hosts: ["evil.example"])) ==
             :host

    assert Policy.narrow!(tiles, hosts: ["a.tile.example", "*.x.tile.example", "*.example"]).hosts ==
             ["a.tile.example", "*.x.tile.example"]

    assert Policy.narrow!(hosts.(:any), hosts: ["a.example"]).hosts == ["a.example"]
    assert Policy.narrow!(tiles, hosts: :any).hosts == ["*.tile.example"]
    assert Policy.narrow!(tiles, []) == tiles
  end

  @tag verifies: "url-policy-rules"
  test "a refusal names the path and the reason, and never the URL" do
    json =
      JSON.encode!(%{
        "$version" => 1,
        "url" => %{"$url" => "javascript:steal('secret-token')//{z}"}
      })

    assert {:error, [fault]} = Form.read(json, Page, urls: @https)
    line = format(fault)
    assert line == "url: the URL's scheme is refused: this host does not allow it"
    refute line =~ "secret-token"
    refute line =~ "javascript"

    for reason <- [:scheme, :http, :data_type, :host],
        do: refute(format({[:url], {:url, reason}}) =~ "{:url")
  end

  @tag verifies: "url-policy-new"
  test "new/1 allows exactly what it names, and answers what can never be allowed as faults" do
    assert Policy.new([]) == {:ok, %Policy{schemes: [], hosts: [], data: []}}
    assert {:ok, %Policy{hosts: ["a.example"]}} = Policy.new(hosts: ["A.Example", "a.example"])

    schemes = {:enum, ["https", "http", "data"]}
    types = {:enum, ["image/png", "image/jpeg", "image/webp"]}
    host = {:type, :host}

    refusals = [
      {[scheme: ["https"]], [{[:scheme], :unknown_key}]},
      {[schemes: ["javascript"]], [{[:schemes, 0], schemes}]},
      {[schemes: ["https", "ftp"]], [{[:schemes, 1], schemes}]},
      {[schemes: [:https]], [{[:schemes, 0], schemes}]},
      {[schemes: "https"], [{[:schemes], {:type, :list}}]},
      {[schemes: ["data"]], [{[:schemes], :needs_data_types}]},
      {[data: ["image/png"]], [{[:data], :needs_data_scheme}]},
      {[schemes: ["data"], data: ["text/html"]], [{[:data, 0], types}]},
      {[schemes: ["https"], data: ["image/svg+xml"]],
       [{[:data], :needs_data_scheme}, {[:data, 0], types}]},
      {[hosts: ["https://a.example"]], [{[:hosts, 0], host}]},
      {[hosts: ["a.example", "a.example/x"]], [{[:hosts, 1], host}]},
      {[hosts: ["*"]], [{[:hosts, 0], host}]},
      {[hosts: [:any]], [{[:hosts, 0], host}]},
      {[hosts: "a.example"], [{[:hosts], {:type, {:one_of, [{:enum, [:any]}, :list]}}}]},
      {["https"], [{[], {:type, :keyword}}]},
      {%{schemes: ["https"]}, [{[], {:type, :keyword}}]}
    ]

    for {opts, faults} <- refusals do
      assert Policy.new(opts) == {:error, faults}, inspect(opts)
      assert_raise ArgumentError, ~r/the URL policy can't be built/, fn -> Policy.new!(opts) end

      for {path, reason} <- faults,
          do: refute(format({path, reason}) =~ "{:", inspect(reason))
    end

    assert Policy.narrow(@https, schemes: ["https"], http: true) ==
             {:error, [{[:http], :unknown_key}]}

    assert_raise ArgumentError, ~r/can't be narrowed/, fn ->
      Policy.narrow!(@https, schemes: ["https"], http: true)
    end
  end

  @tag verifies: "url-policy-read"
  test "read/3 without urls: refuses every URL, reads it under a policy that allows it, and refuses a non-policy" do
    {:ok, json} = Form.to_json(%{url: elem(Url.new("https://a.example/"), 1)}, Page)

    assert Form.read(json, Page) == {:error, [{[:url], {:url, :scheme}}]}
    assert {:ok, %{url: %Url{text: "https://a.example/"}}} = Form.read(json, Page, urls: @https)

    # A non-policy is refused before anything is read, with a bad vocabulary beside it.
    assert Form.read(json, Page, urls: [schemes: ["https"]]) ==
             {:error, [{[:urls], {:type, :url_policy}}]}

    assert Form.read(json, Page, urls: nil, vocabulary: :none) ==
             {:error, [{[:urls], {:type, :url_policy}}, {[:vocabulary], {:type, :vocabulary}}]}

    # A document holding no URL reads as it did, with no policy given.
    assert Form.read(~s({"$version": 1, "title": "Sales"}), Page) == {:ok, %{title: "Sales"}}
    assert Form.read(%{"title" => "Sales"}, Page) == {:ok, %{title: "Sales"}}
  end

  @tag verifies: "url-policy-read"
  test "check/2 finds every URL a value holds, in maps, lists, tuples and structs, ordered by path" do
    {:ok, ok} = Url.new("https://a.example/")
    {:ok, http} = Url.new("http://a.example/")
    {:ok, ftp} = Url.new("ftp://a.example/")

    value = %{
      z: [ok, %{deep: http}],
      a: %URI{host: "no url here"},
      m: {:tuple, ftp},
      s: %Box{url: ftp}
    }

    assert Policy.check(value, @https) == [
             {[:m, 1], {:url, :scheme}},
             {[:s, :url], {:url, :scheme}},
             {[:z, 1, :deep], {:url, :http}}
           ]
  end
end
