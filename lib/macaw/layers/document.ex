defmodule Macaw.Layers.Document do
  @moduledoc """
  A document type's validity, judged on its value (spec/01 §5).

  A document type implements this behavior: `c:validate/1`, which judges the type's
  **value**, the terms Elixir holds (atom keys where the type has a key, string names
  elsewhere, atoms, times, the type's own structs), never a representation of it. `check/2`
  is how any value is judged, whether built in Elixir or read from an encoding:

      {:ok, value} = Macaw.Layers.Document.check(value, MyApp.Page)

  The kernel knows no encoding here. Reading one is an adapter's: `Macaw.Layers.Form` is the
  JSON adapter, whose `read/3` takes a JSON document through the gates (the bytes, the
  scan, the version, the migration, the recount), reads its value from the map form, and
  then judges the value by `check/2`. The limits bound what reading an encoding costs, so
  they are the adapter's; a value is judged with none.
  """

  alias Macaw.Layers.Fault

  @doc """
  `:ok`, or every fault of the type's value. Unknown keys are refused by name (see
  `unknown_keys/3`).
  """
  @callback validate(value :: term()) :: :ok | {:error, [Fault.t(), ...]}

  @doc """
  The value judged by its type's `c:validate/1`: `{:ok, value}`, or every fault, ordered by
  path. No encoding is involved: a value holding a term no adapter can write is judged as
  the type's own rules say, and fails only at that adapter.
  """
  @spec check(term(), module()) :: {:ok, term()} | {:error, [Fault.t(), ...]}
  def check(value, type) when is_atom(type) do
    case type.validate(value) do
      :ok -> {:ok, value}
      {:error, [_ | _] = faults} -> {:error, Fault.sort(faults)}
    end
  end

  @doc """
  The faults of `map`'s keys that are not among `known`, each at its own key under `path`:
  `{path ++ [key], :unknown_key}`, ordered by path.

  `known` is the type's keys as its value holds them, atoms in a value. A key the type
  knows stays the type's to read; one it does not is refused by name, never dropped. A key
  a reader kept at its own spelling, a string, is named as it was written.

      iex> Macaw.Layers.Document.unknown_keys(%{:title => "t", "ttle" => "x"}, [:title], [:page])
      [{[:page, "ttle"], :unknown_key}]
  """
  @spec unknown_keys(map(), [term()], Fault.path()) :: [Fault.t()]
  def unknown_keys(map, known, path \\ []) when is_map(map) and is_list(known) do
    map
    |> Map.keys()
    |> Enum.reject(&(&1 in known))
    |> Enum.map(&{path ++ [&1], :unknown_key})
    |> Fault.sort()
  end

  # The canonical encoding's version byte (spec/01 §7).
  @encoding 1

  @doc """
  The canonical digest of a value (spec/01 §7): 64 lowercase hex characters, the SHA-256
  of the value's canonical encoding. The encoding is of the term itself, never of a
  representation of it, so a value has one digest however it is written or read back.

  The encoding is a version byte, then the term, each part tagged by its type and
  self-delimiting:

  | Term | Encoding |
  |---|---|
  | an atom (`nil`, `true` and `false` too) | `a`, its name's byte size, its name in UTF-8 |
  | a binary | `b`, its byte size, its bytes |
  | a bitstring of another size | `s`, its bit size, its bits padded with zeros to a byte |
  | an integer | `i`, the byte size of its decimal spelling, that spelling |
  | a float | `f`, its IEEE 754 64-bit form |
  | a list | `l`, its length, each element |
  | a tuple | `t`, its size, each element |
  | a map | `m`, its size, each key's encoding then its value's, in the bytewise order of the keys' encodings |

  Sizes are 64-bit, and every number is big-endian. So key order never matters, and
  different terms have different encodings: `1` and `1.0`, `0.0` and `-0.0` (as under
  `===`), `:a` and `"a"`, `{:a}` and `[:a]` all differ. A struct is its canonical term
  (`Macaw.Layers.Digest`), which unless its type says otherwise is its map, `__struct__`
  and all, so a `DateTime` carries its zone and precision, and a struct differs from its
  bare map.

  The encoding is part of the kernel's contract: changing it changes every digest, so it
  changes only with a new major version.

  `{:ok, digest}`, or a term that is not data (a function, a PID, a reference, a port or an
  improper list) as `:not_data` at its path, every one. `digest!/1` raises there instead.

      iex> Macaw.Layers.Document.digest(%{b: 1, a: [true, nil]}) ==
      ...>   Macaw.Layers.Document.digest(%{a: [true, nil], b: 1})
      true

      iex> Macaw.Layers.Document.digest(%{v: 1}) == Macaw.Layers.Document.digest(%{v: 1.0})
      false

      iex> Macaw.Layers.Document.digest(%{rows: [1, [2 | 3]]})
      {:error, [{[:rows, 1], :not_data}]}
  """
  @spec digest(term()) :: {:ok, String.t()} | {:error, [Fault.t(), ...]}
  def digest(value) do
    with {:ok, bytes} <- encode(value), do: {:ok, hash(bytes)}
  end

  @doc """
  `digest/1`'s digest, for a value the caller built and knows is data. Raises
  `ArgumentError` naming every term that is not, where `digest/1` answers them.
  """
  @spec digest!(term()) :: String.t()
  def digest!(value), do: value |> encode!() |> hash()

  defp hash(bytes),
    do: :sha256 |> :crypto.hash([encoding_version() | bytes]) |> Base.encode16(case: :lower)

  @doc """
  The canonical encoding's version byte, which `digest/1` hashes ahead of `encode/1`'s
  bytes: what a change to the encoding would move.
  """
  @spec encoding_version() :: 1
  def encoding_version, do: @encoding

  @doc """
  A term's canonical encoding (the table in `digest/1`), without the version byte: so a
  type whose canonical term is large can hash its parts as it goes, with the version
  byte first, and get `digest/1`'s digest without a second encoder.

      iex> alias Macaw.Layers.Document
      iex> value = %{b: 1, a: [true, nil]}
      iex> {:ok, bytes} = Document.encode(value)
      iex> {:ok, :crypto.hash(:sha256, [Document.encoding_version() | bytes])
      ...>  |> Base.encode16(case: :lower)} == Document.digest(value)
      true

  `{:ok, iodata}`, or every term that is not data as `:not_data` at its path, as
  `digest/1` answers them. `encode!/1` raises there instead.
  """
  @spec encode(term()) :: {:ok, iodata()} | {:error, [Fault.t(), ...]}
  def encode(term) do
    case enc(term, []) do
      {:not_data, paths} ->
        {:error, paths |> Enum.map(&{Enum.reverse(&1), :not_data}) |> Fault.sort()}

      bytes ->
        {:ok, bytes}
    end
  end

  @doc """
  `encode/1`'s encoding, for a term the caller built and knows is data. Raises
  `ArgumentError` naming every term that is not, where `encode/1` answers them.
  """
  @spec encode!(term()) :: iodata()
  def encode!(term) do
    case encode(term) do
      {:ok, bytes} ->
        bytes

      {:error, faults} ->
        raise ArgumentError,
              "not data, so it has no digest, at " <>
                Enum.map_join(faults, ", ", fn {path, _} ->
                  Fault.format_path(path, root: "the value")
                end)
    end
  end

  # The bytes, or `{:not_data, paths}`, each path reversed. A tuple is never iodata, so the
  # two can't be confused; the bytes are the same however the iodata nests.
  defp enc(atom, _path) when is_atom(atom), do: sized(?a, Atom.to_string(atom))
  defp enc(binary, _path) when is_binary(binary), do: sized(?b, binary)
  defp enc(int, _path) when is_integer(int), do: sized(?i, Integer.to_string(int))
  defp enc(float, _path) when is_float(float), do: [?f | <<float::float-64>>]

  defp enc(bits, _path) when is_bitstring(bits) do
    size = bit_size(bits)
    [?s, <<size::64>>, <<bits::bitstring, 0::size(8 - rem(size, 8))>>]
  end

  defp enc(list, path) when is_list(list) do
    case length_of(list, 0) do
      :improper -> {:not_data, [path]}
      n -> elements([?l, <<n::64>>], list, path)
    end
  end

  defp enc(tuple, path) when is_tuple(tuple),
    do: elements([?t, <<tuple_size(tuple)::64>>], Tuple.to_list(tuple), path)

  # A struct is its canonical term; one that answers itself (the fallback) is its map.
  defp enc(%_{} = struct, path) do
    case Macaw.Layers.Digest.canonical(struct) do
      ^struct -> map(struct, path)
      canonical -> enc(canonical, path)
    end
  end

  defp enc(map, path) when is_map(map), do: map(map, path)
  defp enc(_other, path), do: {:not_data, [path]}

  # A key that is not data is named at its own entry's path.
  defp map(map, path) do
    {entries, bad} =
      map
      |> :maps.to_list()
      |> Enum.map_reduce([], fn {k, v}, bad ->
        at = [k | path]

        case {enc(k, at), enc(v, at)} do
          {{:not_data, _}, _} -> {nil, [at | bad]}
          {_, {:not_data, paths}} -> {nil, paths ++ bad}
          {key, value} -> {{IO.iodata_to_binary(key), value}, bad}
        end
      end)

    case bad do
      [] ->
        sorted = entries |> Enum.sort_by(&elem(&1, 0)) |> Enum.map(fn {k, v} -> [k | v] end)
        [?m, <<map_size(map)::64>> | sorted]

      bad ->
        {:not_data, bad}
    end
  end

  defp sized(tag, bytes), do: [tag, <<byte_size(bytes)::64>> | bytes]

  defp elements(head, list, path) do
    {parts, {_i, bad}} =
      Enum.map_reduce(list, {0, []}, fn element, {i, bad} ->
        case enc(element, [i | path]) do
          {:not_data, paths} -> {[], {i + 1, paths ++ bad}}
          bytes -> {bytes, {i + 1, bad}}
        end
      end)

    case bad do
      [] -> [head | parts]
      bad -> {:not_data, bad}
    end
  end

  # A proper list's length; an improper tail is not data.
  defp length_of([_ | tail], n), do: length_of(tail, n + 1)
  defp length_of([], n), do: n
  defp length_of(_tail, _n), do: :improper
end
