defmodule Macaw.Layers.Url.Policy do
  @moduledoc """
  A host's URL policy (spec/01 §8.3): which URLs a document read on this host may use.
  The host knows where its documents come from and what its pages may load, so the policy
  is its intent, built once and passed as a value to the reads it makes
  (`Macaw.Layers.Form.read/3`'s `urls:`). It is never application config, and never part
  of a document's value: a document is well formed everywhere (`Macaw.Layers.Url`), and
  allowed or not by the host that reads it.

  **Closed by default.** `new([])` allows nothing; each scheme, host and data type is
  allowed only by being named.

      iex> {:ok, policy} = Macaw.Layers.Url.Policy.new(schemes: ["https"], hosts: ["tiles.example"])
      iex> {:ok, url} = Macaw.Layers.Url.new("https://tiles.example/{z}/{x}/{y}.png")
      iex> Macaw.Layers.Url.Policy.allows(policy, url)
      :ok
      iex> {:ok, url} = Macaw.Layers.Url.new("javascript:alert(1)")
      iex> Macaw.Layers.Url.Policy.allows(policy, url)
      {:error, :scheme}

  **Bounded.** Only `https`, `http` and `data` can be allowed, and `data` only as an image of
  `image/png`, `image/jpeg` or `image/webp`: `image/svg+xml` can carry script. Naming any
  other is a fault, so the loosest policy a host can write is "https and http to any host,
  and those images".

  Ported from visualize's `Visualize.Chart.Urls` (its spec/14 §10.3), whose default
  (https to any host) a host now writes out if it wants it.
  """

  alias Macaw.Base.Fault
  alias Macaw.Layers.Url

  defstruct schemes: [], hosts: [], data: []

  @typedoc "The schemes, the hosts (`:any`, or hosts and `*.domain`) and the data types allowed."
  @type t :: %__MODULE__{
          schemes: [String.t()],
          hosts: :any | [String.t()],
          data: [String.t()]
        }

  @typedoc """
  Why a policy refuses a URL: `:scheme`, a scheme it does not allow; `:http`, `http:` where
  it allows only `https:`; `:data_type`, a `data:` URL of a type it does not allow; `:host`,
  a host (or, for a `{s}` host, any of its subdomains' hosts) it does not list.
  """
  @type reason :: :scheme | :http | :data_type | :host

  @schemes ~w(https http data)
  @data ~w(image/png image/jpeg image/webp)

  @doc """
  The policy that allows exactly what it names:

  - `schemes:` a list drawn from `"https"`, `"http"` and `"data"`;
  - `hosts:` `:any`, or a list of hosts (`"tiles.example"`, an IPv6 literal in brackets)
    and `"*.domain"`, any host under the domain, matched without regard to case;
  - `data:` a list drawn from `"image/png"`, `"image/jpeg"` and `"image/webp"`, the types a
    `data:` URL may have. It needs `"data"` among the schemes, and `"data"` needs it.

  Each defaults to `[]`. The answer is `{:ok, policy}`, or every fault of `opts` by its
  key: an unknown key, `:unknown_key`; a scheme or a data type outside its set, `{:enum,
  allowed}` at its index; a host that is not one, `{:type, :host}` at its index; a key's
  value of the wrong shape, `{:type, …}`; `data:` types without the `data` scheme,
  `:needs_data_scheme` at `[:data]`, and the reverse, `:needs_data_types` at `[:schemes]`.

      iex> Macaw.Layers.Url.Policy.new([])
      {:ok, %Macaw.Layers.Url.Policy{schemes: [], hosts: [], data: []}}
      iex> Macaw.Layers.Url.Policy.new(schemes: ["https"], data: ["image/svg+xml"])
      {:error, [{[:data], :needs_data_scheme}, {[:data, 0], {:enum, ["image/png", "image/jpeg", "image/webp"]}}]}
  """
  @spec new(keyword()) :: {:ok, t()} | {:error, [Fault.t(), ...]}
  def new(opts) do
    case {build(%__MODULE__{}, opts), pairing(opts)} do
      {{:ok, policy}, []} -> {:ok, policy}
      {{:ok, _policy}, faults} -> {:error, faults}
      {{:error, faults}, more} -> {:error, Fault.sort(faults ++ more)}
    end
  end

  # The `data` scheme and the `data:` types come together, judged as given, so a type
  # outside its set given without the scheme is said both ways and fixed in one pass.
  defp pairing(opts) do
    if Keyword.keyword?(opts) do
      schemes = Keyword.get(opts, :schemes, [])
      data = Keyword.get(opts, :data, [])
      scheme? = is_list(schemes) and "data" in schemes

      cond do
        scheme? and data == [] -> [{[:schemes], :needs_data_types}]
        not scheme? and data != [] -> [{[:data], :needs_data_scheme}]
        true -> []
      end
    else
      []
    end
  end

  @doc "`new/1`, or an `ArgumentError` naming every fault: a host's policy written in code."
  @spec new!(keyword()) :: t()
  def new!(opts) do
    case new(opts) do
      {:ok, policy} ->
        policy

      {:error, faults} ->
        raise ArgumentError,
              "the URL policy can't be built:\n" <>
                Enum.map_join(faults, "\n", &("  " <> format(&1)))
    end
  end

  @doc """
  The policy made stricter by `opts`, written as `new/1` takes them: each key given keeps
  only what both allow, and a key not given keeps the policy's. A read can be stricter than
  its host, never looser: a host the policy does not cover, or a scheme it does not allow,
  is dropped, never added. `{:ok, policy}`, or `opts`' faults as `new/1` gives them.

      iex> host = Macaw.Layers.Url.Policy.new!(schemes: ["https", "http"], hosts: ["*.example"])
      iex> Macaw.Layers.Url.Policy.narrow(host, schemes: ["https", "data"], hosts: ["a.example", "b.test"])
      {:ok, %Macaw.Layers.Url.Policy{schemes: ["https"], hosts: ["a.example"], data: []}}
  """
  @spec narrow(t(), keyword()) :: {:ok, t()} | {:error, [Fault.t(), ...]}
  def narrow(%__MODULE__{} = policy, opts) do
    with {:ok, read} <- build(%__MODULE__{schemes: @schemes, hosts: :any, data: @data}, opts) do
      {:ok,
       %__MODULE__{
         schemes: Enum.filter(policy.schemes, &(&1 in read.schemes)),
         hosts: narrow_hosts(policy.hosts, read.hosts),
         data: Enum.filter(policy.data, &(&1 in read.data))
       }}
    end
  end

  @doc "`narrow/2`, or an `ArgumentError` naming every fault."
  @spec narrow!(t(), keyword()) :: t()
  def narrow!(policy, opts) do
    case narrow(policy, opts) do
      {:ok, narrowed} ->
        narrowed

      {:error, faults} ->
        raise ArgumentError,
              "the URL policy can't be narrowed:\n" <>
                Enum.map_join(faults, "\n", &("  " <> format(&1)))
    end
  end

  defp format(fault),
    do: Fault.format(fault, root: "policy", words: &Macaw.Layers.Words.words/1)

  @doc """
  Whether the policy allows the URL: `:ok`, or `{:error, reason}`. A URL is read as
  `Macaw.Layers.Url` reads it, from its text, so a struct built around `Url.new/2` is
  judged as its text is.
  """
  @spec allows(t(), Url.t()) :: :ok | {:error, reason()}
  def allows(%__MODULE__{} = policy, %Url{} = url) do
    scheme = Url.scheme(url)

    cond do
      scheme == "http" and "http" not in policy.schemes and "https" in policy.schemes ->
        {:error, :http}

      scheme not in policy.schemes ->
        {:error, :scheme}

      scheme == "data" ->
        if Url.data_type(url) in policy.data, do: :ok, else: {:error, :data_type}

      true ->
        hosts(policy.hosts, Url.hosts(url))
    end
  end

  @doc """
  Every URL the value holds that the policy refuses, `{path, {:url, reason}}` by path from
  the value, ordered: its maps, lists, tuples and structs are walked, so a URL is found wherever
  any type holds one. A fault names the reason and never the URL.

      iex> {:ok, url} = Macaw.Layers.Url.new("http://a.example/")
      iex> Macaw.Layers.Url.Policy.check(%{marks: [%{url: url}]}, Macaw.Layers.Url.Policy.new!(schemes: ["https"], hosts: :any))
      [{[:marks, 0, :url], {:url, :http}}]
  """
  @spec check(term(), t()) :: [Fault.t()]
  def check(value, %__MODULE__{} = policy), do: value |> walk([], policy) |> Fault.sort()

  # -- walking a value ---------------------------------------------------------------------

  defp walk(%Url{} = url, path, policy) do
    case allows(policy, url) do
      :ok -> []
      {:error, reason} -> [{path, {:url, reason}}]
    end
  end

  defp walk(%_{} = struct, path, policy), do: struct |> Map.from_struct() |> walk(path, policy)

  defp walk(map, path, policy) when is_map(map),
    do: Enum.flat_map(map, fn {k, v} -> walk(v, path ++ [k], policy) end)

  defp walk(list, path, policy) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.flat_map(fn {v, i} -> walk(v, path ++ [i], policy) end)
  end

  # A type's own tuple (a value it writes under its own tag) is walked by position.
  defp walk(tuple, path, policy) when is_tuple(tuple),
    do: walk(Tuple.to_list(tuple), path, policy)

  defp walk(_leaf, _path, _policy), do: []

  # -- building ----------------------------------------------------------------------------

  # The policy with `opts` read over it, or every fault of `opts` by key.
  defp build(policy, opts) do
    if Keyword.keyword?(opts) do
      {policy, faults} =
        Enum.reduce(opts, {policy, []}, fn {key, value}, {acc, faults} ->
          case read(key, value) do
            {:ok, read} -> {Map.put(acc, key, read), faults}
            {:error, own} -> {acc, faults ++ own}
          end
        end)

      if faults == [], do: {:ok, policy}, else: {:error, Fault.sort(faults)}
    else
      {:error, [{[], {:type, :keyword}}]}
    end
  end

  defp read(:schemes, schemes), do: members(:schemes, schemes, @schemes)
  defp read(:data, types), do: members(:data, types, @data)
  defp read(:hosts, hosts), do: hosts(hosts)
  defp read(key, _value), do: {:error, [{[key], :unknown_key}]}

  defp members(key, list, allowed) when is_list(list) do
    case for({m, i} <- Enum.with_index(list), m not in allowed, do: {[key, i], {:enum, allowed}}) do
      [] -> {:ok, Enum.uniq(list)}
      faults -> {:error, faults}
    end
  end

  defp members(key, _other, _allowed), do: {:error, [{[key], {:type, :list}}]}

  defp hosts(:any), do: {:ok, :any}

  defp hosts(hosts) when is_list(hosts) do
    case for(
           {h, i} <- Enum.with_index(hosts),
           not (is_binary(h) and host?(String.downcase(h))),
           do: {[:hosts, i], {:type, :host}}
         ) do
      [] -> {:ok, hosts |> Enum.map(&String.downcase/1) |> Enum.uniq()}
      faults -> {:error, faults}
    end
  end

  defp hosts(_other), do: {:error, [{[:hosts], {:type, {:one_of, [{:enum, [:any]}, :list]}}}]}

  defp host?("*." <> domain), do: name?(domain)
  defp host?("[" <> _ = literal), do: Regex.match?(~r/\A\[[0-9a-f:.]+\]\z/, literal)
  defp host?(host), do: name?(host)

  defp name?(name),
    do:
      Regex.match?(~r/\A[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*\z/, name)

  # -- hosts -------------------------------------------------------------------------------

  defp hosts(:any, _hosts), do: :ok

  defp hosts(allowed, hosts) do
    if hosts != [] and Enum.all?(hosts, &covered?(&1, allowed)), do: :ok, else: {:error, :host}
  end

  defp covered?(host, allowed) do
    Enum.any?(allowed, fn
      "*." <> domain -> String.ends_with?(host, "." <> domain)
      entry -> host == entry
    end)
  end

  defp narrow_hosts(:any, read), do: read
  defp narrow_hosts(policy, :any), do: policy

  # A read's entry stays when the policy covers it: a host the policy names or a wildcard
  # covers, or a wildcard under one of the policy's.
  defp narrow_hosts(policy, read) do
    Enum.filter(read, fn
      "*." <> domain -> Enum.any?(policy, &(&1 == "*." <> domain or wider?(&1, domain)))
      host -> covered?(host, policy)
    end)
  end

  defp wider?("*." <> wide, domain), do: String.ends_with?(domain, "." <> wide)
  defp wider?(_host, _domain), do: false
end
