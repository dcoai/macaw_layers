defmodule Macaw.Layers.Theme.Fields do
  @moduledoc false
  # A theme's fields judged, as terms, the one way for a theme written in code
  # (`Macaw.Layers.Theme.new/1`, `merge/2`) and a theme document's node
  # (`Macaw.Layers.Theme.Document`): every name a string, every field of the shape it holds,
  # no variable left, and the theme built from them free of unsafe text and holding every
  # contract (spec/04 §2, §5, #31, #34). A fault's path is from the fields; a document puts
  # its node's under `[:theme]`.

  alias Macaw.Base.Fault
  alias Macaw.Layers.{Color, Theme, Var}
  alias Macaw.Layers.Theme.{Names, Words}

  @unions [:ramps, :colors, :styles, :defaults]
  @furniture [:axis, :grid, :text, :background, :surface]
  @series_max Macaw.Layers.Theme.Slots.max()

  @doc false
  # The theme `base` with `fields` judged and replaced over it, `extensions` already
  # checked: `{:ok, theme}`, or every fault by path from the fields. `roles: true` takes the
  # role colors of before visualize#663 as a name map, as code may still give them.
  @spec judge(Theme.t(), map(), [module()], keyword()) ::
          {:ok, Theme.t()} | {:error, [Fault.t(), ...]}
  def judge(%Theme{} = base, fields, extensions, opts \\ []) when is_map(fields) do
    with {:ok, fields} <- names(fields),
         :ok <- faults(variables(fields, [])),
         :ok <- faults(shape(fields, Keyword.get(opts, :roles, false))) do
      theme =
        base |> Theme.build(Map.put(fields, :extensions, extensions)) |> Theme.keep_added()

      case Theme.unsafe(theme) ++ Enum.map(Theme.violations(theme), &contract/1) do
        [] -> {:ok, theme}
        faults -> {:error, Fault.sort(faults)}
      end
    end
  end

  defp faults([]), do: :ok
  defp faults(faults), do: {:error, Fault.sort(faults)}

  defp contract({{kind, name}, message}), do: {[plural(kind), name], {:contract, message}}

  defp plural(:ramp), do: :ramps
  defp plural(:color), do: :colors
  defp plural(:style), do: :styles

  # The fields' names as strings, by the theme's one normalization (`Theme.Names`): a name
  # given both ways in one map is `{:duplicate, :name}`.
  defp names(fields) do
    case Names.normalize(fields) do
      {:ok, fields} -> {:ok, fields}
      {:duplicate, [key, name]} -> {:error, [{[key, name], {:duplicate, :name}}]}
    end
  end

  defp variables(%Var{name: name}, path), do: [{path, {:unresolved, :var, name}}]
  defp variables(%_{}, _path), do: []

  defp variables(map, path) when is_map(map),
    do: Enum.flat_map(map, fn {k, v} -> variables(v, path ++ [k]) end)

  defp variables(list, path) when is_list(list),
    do: list |> Enum.with_index() |> Enum.flat_map(fn {v, i} -> variables(v, path ++ [i]) end)

  defp variables(_leaf, _path), do: []

  # Every field a theme has, each of the shape it holds.
  defp shape(fields, roles?) do
    Enum.flat_map(fields, fn {key, value} ->
      cond do
        roles? and key == :roles -> union(:roles, value)
        key not in Words.fields() -> [{[key], :unknown_key}]
        true -> field(key, value)
      end
    end)
  end

  defp field(:series, series) when is_list(series) and length(series) > @series_max,
    do: [{[:series], {:limit, :series, @series_max, length(series)}}]

  # The series and the furniture are literal colors, terms: a string is never one.
  defp field(:series, [_ | _] = series) do
    for {c, i} <- Enum.with_index(series),
        not Color.literal?(c),
        do: {[:series, i], {:type, :color}}
  end

  defp field(:series, _other), do: [{[:series], {:type, :colors}}]

  defp field(key, value) when key in @furniture,
    do: if(Color.literal?(value), do: [], else: [{[key], {:type, :color}}])

  defp field(:font_family, value) when is_binary(value), do: []
  defp field(:font_family, _value), do: [{[:font_family], {:type, :string}}]

  defp field(key, value)
       when key in [:font_size, :label_size, :title_size] and is_number(value) and value > 0,
       do: []

  defp field(key, _value) when key in [:font_size, :label_size, :title_size],
    do: [{[key], {:type, :pos_number}}]

  defp field(key, value) when key in @unions, do: union(key, value)
  # A theme's name is its stylesheet class, so it is lower-case words (§6).
  defp field(:name, value) when is_binary(value),
    do: if(Theme.Table.word?(value), do: [], else: [{[:name], {:type, :word}}])

  defp field(:name, _value), do: [{[:name], {:type, :string}}]

  defp field(key, value) when key in [:dark, :light] do
    if value == nil or Theme.builtin(value) != nil,
      do: [],
      else: [{[key], {:unknown_theme, value}}]
  end

  # A name map: its keys names, strings or atoms, as normalized (§2.1).
  defp union(key, value) when is_map(value) and not is_struct(value) do
    if value |> Map.keys() |> Enum.all?(&is_binary(Names.name(&1))),
      do: [],
      else: [{[key], {:type, :name_map}}]
  end

  defp union(key, _value), do: [{[key], {:type, :map}}]

  @doc false
  # A theme's own reasons' words, `nil` for any other: `Theme.format/1` gives layers' and
  # base's after it.
  @spec words(term()) :: String.t() | nil
  def words({:type, :color}),
    do:
      "must be a literal color, and text never is one: read it with " <>
        "Macaw.Layers.Color.parse/1, or write ~RGB\"...\""

  def words({:type, :colors}), do: "must be a non-empty list of literal colors"
  def words({:type, :pos_number}), do: "must be a positive number"
  def words({:type, :name_map}), do: "must be a map from names (strings, or atoms) to entries"

  def words({:type, :style_name}),
    do: "must be a palette name, or {:style, i} with i a positive integer"

  def words({:type, :slot}), do: "must be a slot, a color name or a ramp position"

  def words({:unknown_slot, name}),
    do: "#{inspect(name)} is not a slot or a color of this theme: see slots/1 and color_names/1"

  def words({:unknown_style, name}),
    do: "#{inspect(name)} is not a name of this theme's palette: see style_names/1"

  def words({:unresolved_ramp, name}),
    do: "the ramp #{inspect(name)} has an anchor that is no literal color"

  def words({:literal_color, _value}),
    do: "holds a literal color, which a theme under :roles refuses: name the color by its role"

  def words({:type, :words}), do: "must be %{keys: [atom], atoms: [atom]}"

  def words({:type, :fragment_type}),
    do: "must be a fragment type (Macaw.Layers.Fragment): a module with root/0 and key/2"

  def words({:limit, :series, max, given}),
    do: "holds #{given} colors; a theme holds at most #{max}"

  def words({:unknown_theme, name}), do: "#{inspect(name)} is not a built-in theme"
  def words({:duplicate, :name}), do: "is given both as an atom and as a string: give it once"
  def words({:contract, message}), do: "breaks its contract: #{message}"

  def words({:unresolved, :var, name}),
    do: "is the variable #{inspect(name)}, which a theme can't hold"

  def words(:not_an_extension),
    do: "is not a theme extension: a loaded module with name/0, styles/0 and colors/0"

  def words(:library_name), do: "is a name the library already has"
  def words({:added_by, other}), do: "is a name the extension #{inspect(other)} adds too"

  def words({:style_types, [a, b]}),
    do: "#{inspect(a)} and #{inspect(b)} both give a style type; a theme stacks with one"

  def words(_other), do: nil
end
