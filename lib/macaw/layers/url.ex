defmodule Macaw.Layers.Url do
  @moduledoc """
  A URL a document holds, a kernel term (spec/01 §8.2): the text as written, and for a
  template whose host rotates over `{s}`, the subdomains it rotates over. Because a URL is a
  term of its own, the kernel finds every URL in any document by its type, and a host's
  policy (`Macaw.Layers.Url.Policy`) judges them all the same way; no document type lists
  its URL fields.

  Whether a URL is well formed is the value's, and every host agrees on it: `new/2` judges
  it, and the reader of its map form, `{"$url": text}`, calls `new/2`. Whether a host
  allows it is the host's, and is never part of the value.

      iex> {:ok, url} = Macaw.Layers.Url.new("https://tiles.example/{z}/{x}/{y}.png")
      iex> Macaw.Layers.Url.text(url)
      "https://tiles.example/{z}/{x}/{y}.png"
      iex> Macaw.Layers.Url.new("/relative/path")
      {:error, :relative}
      iex> Macaw.Layers.Url.new("https://user:secret@host.example/")
      {:error, :userinfo}

  `%URI{}` is not used: it holds no template, and parses `{` and `}` as it pleases.
  """

  @enforce_keys [:text]
  defstruct text: nil, subdomains: []

  @typedoc "A URL: its text, and the subdomains a `{s}` host rotates over."
  @type t :: %__MODULE__{text: String.t(), subdomains: [String.t()]}

  @typedoc """
  Why a text is not a URL:
  - `:relative`, it has no scheme;
  - `:malformed`, it holds whitespace, a control character, invalid UTF-8 or an unclosed
    or unnamed placeholder, or a `data:` URL has no `,`;
  - `:userinfo`, it has a user or a password before its host, which a document may never
    carry;
  - `:no_host`, an `http:` or `https:` URL without a host;
  - `:subdomains`, a `{s}` outside the host, a `{s}` host with no subdomains or subdomains
    with no `{s}`, or a subdomain that is not a host label.
  """
  @type reason :: :relative | :malformed | :userinfo | :no_host | :subdomains

  @scheme ~r/\A([A-Za-z][A-Za-z0-9+.\-]*):/
  @placeholder ~r/\{([^{}]*)\}/
  @label ~r/\A[a-z0-9]([a-z0-9-]*[a-z0-9])?\z/

  @doc """
  The URL `text` names, or why it is none. `subdomains:` the hosts' labels a `{s}` host
  rotates over, `[]` by default.

      iex> {:ok, url} = Macaw.Layers.Url.new("https://{s}.tile.example/{z}.png", subdomains: ["a", "b"])
      iex> Macaw.Layers.Url.hosts(url)
      ["a.tile.example", "b.tile.example"]
      iex> Macaw.Layers.Url.new("https://{s}.tile.example/{z}.png")
      {:error, :subdomains}
  """
  @spec new(term(), keyword()) :: {:ok, t()} | {:error, reason()}
  def new(text, opts \\ [])

  def new(text, opts) when is_binary(text) do
    subdomains = Keyword.get(opts, :subdomains, [])

    with :ok <- characters(text),
         :ok <- placeholders(text),
         {:ok, scheme} <- parse_scheme(text),
         :ok <- shape(scheme, text),
         :ok <- subdomains(text, scheme, subdomains) do
      {:ok, %__MODULE__{text: text, subdomains: subdomains}}
    end
  end

  def new(_other, _opts), do: {:error, :malformed}

  @doc "The URL's text, as written."
  @spec text(t()) :: String.t()
  def text(%__MODULE__{text: text}), do: text

  @doc """
  The URL's scheme, lower-cased.

      iex> Macaw.Layers.Url.scheme(%Macaw.Layers.Url{text: "HTTPS://a.example/"})
      "https"
  """
  @spec scheme(t()) :: String.t() | nil
  def scheme(%__MODULE__{text: text}) do
    case parse_scheme(text) do
      {:ok, scheme} -> scheme
      {:error, :relative} -> nil
    end
  end

  @doc """
  The hosts the URL reaches, lower-cased: its host, or one per subdomain of a `{s}` host;
  `[]` for a URL with no host (`data:`).
  """
  @spec hosts(t()) :: [String.t()]
  def hosts(%__MODULE__{text: text, subdomains: subdomains}) do
    case authority(text) do
      nil ->
        []

      host ->
        host = String.downcase(host)

        if String.contains?(host, "{s}"),
          do: Enum.map(subdomains, &String.replace(host, "{s}", &1)),
          else: [host]
    end
  end

  @doc """
  A `data:` URL's media type, lower-cased (`"image/png"`), or `nil` for another scheme.
  """
  @spec data_type(t()) :: String.t() | nil
  def data_type(%__MODULE__{text: text} = url) do
    if scheme(url) == "data" do
      [_scheme, rest] = String.split(text, ":", parts: 2)
      rest |> String.split([";", ","], parts: 2) |> hd() |> String.downcase()
    end
  end

  # -- the checks --------------------------------------------------------------------------

  defp characters(text) do
    if String.valid?(text) and not Regex.match?(~r/[\s\x00-\x1f\x7f-\x9f]/u, text),
      do: :ok,
      else: {:error, :malformed}
  end

  # Every `{` closes before another opens, and names a placeholder.
  defp placeholders(text) do
    names = for [_, name] <- Regex.scan(@placeholder, text), do: name
    stripped = Regex.replace(@placeholder, text, "")

    if String.contains?(stripped, ["{", "}"]) or
         not Enum.all?(names, &Regex.match?(~r/\A[a-z_][a-z0-9_]*\z/, &1)),
       do: {:error, :malformed},
       else: :ok
  end

  defp parse_scheme(text) do
    case Regex.run(@scheme, text) do
      [_, scheme] -> {:ok, String.downcase(scheme)}
      nil -> {:error, :relative}
    end
  end

  defp shape("data", text) do
    if String.contains?(text, ","), do: :ok, else: {:error, :malformed}
  end

  defp shape(scheme, text) do
    case {userinfo?(text), authority(text)} do
      {true, _host} -> {:error, :userinfo}
      {false, host} when scheme in ["http", "https"] and host in [nil, ""] -> {:error, :no_host}
      {false, _host} -> :ok
    end
  end

  defp subdomains(text, scheme, subdomains) do
    host = authority(text) || ""
    in_host? = String.contains?(host, "{s}")
    rest = String.replace(text, host, "", global: false)

    cond do
      not is_list(subdomains) ->
        {:error, :subdomains}

      scheme in ["http", "https"] and String.contains?(rest, "{s}") ->
        {:error, :subdomains}

      in_host? and (subdomains == [] or not Enum.all?(subdomains, &label?/1)) ->
        {:error, :subdomains}

      not in_host? and subdomains != [] ->
        {:error, :subdomains}

      true ->
        :ok
    end
  end

  defp label?(label), do: is_binary(label) and Regex.match?(@label, label)

  # The text between `//` and the path, the port dropped; nil without `//`.
  defp authority(text) do
    case String.split(text, "//", parts: 2) do
      [_scheme, rest] ->
        rest |> String.split(["/", "?", "#"], parts: 2) |> hd() |> host_of()

      [_no_authority] ->
        nil
    end
  end

  # An IPv6 literal keeps its brackets and colons; any other host ends at its port.
  defp host_of(authority) do
    case authority |> String.split("@") |> List.last() do
      "[" <> _ = literal -> literal |> String.split("]", parts: 2) |> hd() |> Kernel.<>("]")
      host -> host |> String.split(":", parts: 2) |> hd()
    end
  end

  defp userinfo?(text) do
    case String.split(text, "//", parts: 2) do
      [_scheme, rest] -> rest |> String.split(["/", "?", "#"], parts: 2) |> hd() =~ "@"
      [_no_authority] -> false
    end
  end
end
