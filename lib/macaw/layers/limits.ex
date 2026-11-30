defmodule Macaw.Layers.Limits do
  @moduledoc """
  Sanity limits on a document read from elsewhere (spec/01 §5).

  | Limit | Default | Bounds |
  |---|---|---|
  | `bytes` | `8_000_000` | the encoded document's size |
  | `depth` | `64` | how deeply objects and arrays nest; the document itself is depth 1 |
  | `items` | `100_000` | the entries any one object or array holds |

  They bound what reading a document can be made to cost. **A host may tighten every
  limit:** a host loading untrusted input knows its inputs and lowers the numbers at its
  layer, and a limit it does not name keeps its default. **A host may raise a limit only
  by saying so, per limit:** `{:raise, max}` for a host whose inputs are trusted and large
  (a bundle import). A plain value above the default is a fault, so no limit is loosened
  by mistake.

  A fault is `{path, {:limit, name, max, given}}`, worded by `Macaw.Layers.Words`.

  The walk over a decoded term is the generic part of visualize's
  `Visualize.Chart.Limits.structure/2`.
  """

  alias Macaw.Base.Fault

  @defaults %{bytes: 8_000_000, depth: 64, items: 100_000}

  @typedoc "A limit's name."
  @type name :: :bytes | :depth | :items

  @typedoc "The limits a reader applies, one positive integer per name."
  @type t :: %{name() => pos_integer()}

  @doc "The system's sanity values."
  @spec defaults() :: t()
  def defaults, do: @defaults

  @doc """
  The limits a reader applies, `given` over `defaults/0`: `{:ok, limits}`, or every fault
  of `given` by its name. A plain value tightens a limit; `{:raise, max}` raises it above
  its default.

  The faults: a name that is not a limit, `:unknown_key`; a value that is neither a
  positive integer nor `{:raise, max}`, `{:limit_value, default}`; a plain value above the
  default, `{:limit_loosened, default}` (a host can't loosen a sanity limit by mistake);
  a raise that is not above it, `{:limit_not_raised, default}`; and `given` neither a
  keyword list nor a map, `{:type, :keyword}` at `[]`.

      iex> {:ok, limits} = Macaw.Layers.Limits.new(items: 10)
      iex> limits.items
      10

      iex> {:ok, limits} = Macaw.Layers.Limits.new(items: {:raise, 500_000})
      iex> limits.items
      500000

      iex> Macaw.Layers.Limits.new(items: 500_000, pages: 3)
      {:error, [{[:items], {:limit_loosened, 100000}}, {[:pages], :unknown_key}]}
  """
  @spec new(keyword() | map()) :: {:ok, t()} | {:error, [Fault.t(), ...]}
  def new(given) when is_map(given) and not is_struct(given), do: given |> Map.to_list() |> new()

  def new(given) when is_list(given) do
    {limits, faults} =
      Enum.reduce(given, {@defaults, []}, fn entry, {acc, faults} ->
        case limit(entry) do
          {:ok, name, max} -> {Map.put(acc, name, max), faults}
          {:error, fault} -> {acc, [fault | faults]}
        end
      end)

    case faults do
      [] -> {:ok, limits}
      faults -> {:error, Fault.sort(faults)}
    end
  end

  def new(_other), do: {:error, [{[], {:type, :keyword}}]}

  @doc "`new/1`, or an `ArgumentError` naming every fault: a host's limits written in code."
  @spec new!(keyword() | map()) :: t()
  def new!(given) do
    case new(given) do
      {:ok, limits} ->
        limits

      {:error, faults} ->
        raise ArgumentError,
              "the limits can't be built:\n" <>
                Enum.map_join(faults, "\n", fn fault ->
                  "  " <> Fault.format(fault, root: "limits", words: &Macaw.Layers.Words.words/1)
                end)
    end
  end

  defp limit({name, max}) when is_map_key(@defaults, name) and is_integer(max) and max > 0 do
    if max > @defaults[name],
      do: {:error, {[name], {:limit_loosened, @defaults[name]}}},
      else: {:ok, name, max}
  end

  defp limit({name, {:raise, max}}) when is_map_key(@defaults, name) and is_integer(max) do
    if max > @defaults[name],
      do: {:ok, name, max},
      else: {:error, {[name], {:limit_not_raised, @defaults[name]}}}
  end

  defp limit({name, _max}) when is_map_key(@defaults, name),
    do: {:error, {[name], {:limit_value, @defaults[name]}}}

  defp limit({name, _max}) when is_atom(name), do: {:error, {[name], :unknown_key}}
  defp limit(_entry), do: {:error, {[], {:type, :keyword}}}

  @doc """
  Every `depth` and `items` fault of a decoded term, ordered by path.

  The term itself is depth 1. A struct is a leaf, and so is an improper list: neither has
  a form, which its reader refuses at its path (`{:type, :term}`, #37). Past the depth
  limit a branch is reported once, at the first map or list beyond it, and not walked
  further. A map or list over the items limit is reported at its own path, with the
  number of entries it holds.
  """
  @spec structure(term(), t()) :: [Fault.t()]
  def structure(term, limits), do: term |> walk([], 1, limits) |> Fault.sort()

  defp walk(%_{}, _path, _depth, _limits), do: []

  defp walk([_ | _] = list, path, depth, limits) do
    if List.improper?(list), do: [], else: branch(list, path, depth, limits)
  end

  defp walk(term, path, depth, limits), do: branch(term, path, depth, limits)

  defp branch(term, path, depth, %{depth: max})
       when (is_map(term) or is_list(term)) and depth > max,
       do: [{path, {:limit, :depth, max, depth}}]

  defp branch(term, path, depth, limits) when is_map(term) do
    items(map_size(term), path, limits) ++
      Enum.flat_map(term, fn {k, v} -> walk(v, path ++ [k], depth + 1, limits) end)
  end

  defp branch(term, path, depth, limits) when is_list(term) do
    items(length(term), path, limits) ++
      (term
       |> Enum.with_index()
       |> Enum.flat_map(fn {v, i} -> walk(v, path ++ [i], depth + 1, limits) end))
  end

  defp branch(_leaf, _path, _depth, _limits), do: []

  defp items(n, path, %{items: max}) when n > max, do: [{path, {:limit, :items, max, n}}]
  defp items(_n, _path, _limits), do: []
end
