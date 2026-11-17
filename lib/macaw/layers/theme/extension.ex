defmodule Macaw.Layers.Theme.Extension do
  @moduledoc """
  What an adopter registers beyond the library's vocabulary (spec/04 §3.4), so one theme
  styles it: palette names in a group of the palette, and names of the color table, each
  with its default, and the words its styles and defaults use, for the theme's JSON reader.

      defmodule MyApp.Marks do
        @behaviour Macaw.Layers.Theme.Extension
        def name, do: "marks"
        def styles, do: %{lane: {:furniture, %{stroke: %{type: :solid, color: {:color, :lane}}}}}
        def colors, do: %{lane: Macaw.Layers.Color.parse!("#8a8f99")}
        def words, do: %{keys: [:curve_kind], atoms: [:monotone_x]}
      end

      Macaw.Layers.Theme.new(extensions: [MyApp.Marks])

  A name is a string inside a theme, an extension's as the library's (spec/04 §2.1): the
  names `styles/0` and `colors/0` give, and the names in their entries' typed colors, are
  read as their strings, so `:lane` and `"lane"` are one name; giving one both ways in one
  map raises `ArgumentError` naming the extension.

  `words/0`, optional, is the vocabulary its styles and defaults use beyond the library's:
  the keys and the atom values a theme document's JSON form may spell (spec/01 §5). A theme
  built in Elixir keeps every word as given; the JSON reader makes an atom of a word only
  from the library's tables and the registered extensions' `words/0`
  (`Macaw.Layers.Theme.Document.from_json/2`'s `extensions:`), so no atom is made from a
  document.

  `style_type/0`, optional, is the adopter's style type: a fragment type of a style node
  (`Macaw.Layers.Fragment`, as `Macaw.Layers.Theme.Style` is) with its own hooks,
  `normalize/4` and `under/3` (spec/02 §3.3), with which the theme stacks its palette
  entries in place of `Macaw.Layers.Theme.Style`, in `style/2`, its list entries and its
  contracts alike. At most one of a theme's extensions gives one; two raise
  `ArgumentError` naming both.

  A theme carries its extensions in `extensions`, given explicitly and **default closed**:
  a palette or color name that neither the library nor an extension has is a fault naming
  it. The names an extension adds are held to the contracts of their group, its default
  entries included. Two extensions adding one name, or an extension adding a library name,
  raise `ArgumentError` naming both. A color an extension adds is a color value, a literal
  `%Macaw.Layers.Color{}` or a typed color; text raises `ArgumentError` naming the
  extension, since a string is never a color.
  """

  @typedoc "A group of the palette an extension's style joins."
  @type group :: :state | :furniture | :modifier

  @doc "The extension's name, for faults."
  @callback name() :: String.t()
  @doc "The palette names it adds, each in a group with its default entry."
  @callback styles() :: %{(atom() | String.t()) => {group(), map() | list()}}
  @doc "The names it adds to the color table, each with its default value: a color value."
  @callback colors() :: %{(atom() | String.t()) => Macaw.Layers.Color.value() | map()}
  @doc """
  The words its styles and defaults use beyond the library's: the keys, and the atom
  values, a theme document's JSON form may spell.
  """
  @callback words() :: %{optional(:keys) => [atom()], optional(:atoms) => [atom()]}
  @doc """
  The style type the theme stacks its palette entries with: a fragment type of a style
  node with the adopter's own hooks (spec/02 §3.3).
  """
  @callback style_type() :: module()
  @optional_callbacks words: 0, style_type: 0

  alias Macaw.Layers.Callback
  alias Macaw.Layers.Theme.Names

  @groups [:state, :furniture, :modifier]

  @doc false
  # The extensions, checked: each a module of this behavior whose names are its own. `:ok`,
  # or every fault at `[:extensions, i | …]`, `i` the extension's index: a module that is
  # no extension, `:not_an_extension`; a style in no group, `{:enum, groups}` at `[i,
  # :styles, name]`; a color that is no color value, at `[i, :colors, name]`; words of the
  # wrong shape, `{:type, :words}` at `[i, :words]`; a name given both as its atom and its
  # string, `{:duplicate, :name}`; a library name added, `:library_name`; a name two
  # extensions add, `{:added_by, other}` at the later; a style type that is no fragment
  # type, `{:type, :fragment_type}` at `[i, :style_type]`; and two style types,
  # `{:style_types, [a, b]}` at `[:extensions]`.
  @spec check(term(), [String.t()], [String.t()]) :: :ok | {:error, [Macaw.Layers.Fault.t(), ...]}
  def check(extensions, library_styles, library_colors) when is_list(extensions) do
    indexed = Enum.with_index(extensions)

    case for({ext, i} <- indexed, not extension?(ext), do: {[:extensions, i], :not_an_extension}) do
      [] ->
        faults =
          Enum.flat_map(indexed, &own_faults/1) ++
            owners(indexed, :styles, library_styles) ++
            owners(indexed, :colors, library_colors) ++ style_types(indexed)

        if faults == [], do: :ok, else: {:error, Macaw.Layers.Fault.sort(faults)}

      faults ->
        {:error, faults}
    end
  end

  def check(_other, _library_styles, _library_colors),
    do: {:error, [{[:extensions], {:type, :list}}]}

  defp extension?(ext),
    do:
      is_atom(ext) and Code.ensure_loaded?(ext) and
        Enum.all?([name: 0, styles: 0, colors: 0], fn {f, a} -> Callback.exported?(ext, f, a) end)

  # An extension's own faults: its names, their groups and colors, and its words.
  defp own_faults({ext, i}) do
    at = [:extensions, i]

    duplicates =
      for kind <- [:styles, :colors],
          {:duplicate, name} <- [raw_names(ext, kind)],
          do: {at ++ [kind, name], {:duplicate, :name}}

    groups =
      for {name, entry} <- names(ext, :styles),
          not match?({group, _entry} when group in @groups, entry),
          do: {at ++ [:styles, name], {:enum, @groups}}

    colors =
      for {name, value} <- names(ext, :colors), not color?(value) do
        {at ++ [:colors, name],
         if(is_binary(value), do: :color_text, else: {:type, :color_value})}
      end

    words = if words?(own_words(ext)), do: [], else: [{at ++ [:words], {:type, :words}}]
    duplicates ++ groups ++ colors ++ words
  end

  # At most one extension gives the style type, and it is a fragment type.
  defp style_types(indexed) do
    case Enum.filter(indexed, fn {ext, _i} -> Callback.exported?(ext, :style_type, 0) end) do
      [] ->
        []

      [{ext, i}] ->
        type = ext.style_type()

        if is_atom(type) and Callback.exported?(type, :root, 0) and
             Callback.exported?(type, :key, 2),
           do: [],
           else: [{[:extensions, i, :style_type], {:type, :fragment_type}}]

      [{a, _}, {b, _} | _] ->
        [{[:extensions], {:style_types, [a.name(), b.name()]}}]
    end
  end

  defp words?(%{} = words) when not is_struct(words) do
    Enum.all?(words, fn {k, v} ->
      k in [:keys, :atoms] and is_list(v) and
        Enum.all?(v, &(is_atom(&1) and &1 not in [nil, true, false]))
    end)
  end

  defp words?(_other), do: false

  # A default is a color value, or a literal's pinned steps (spec/04 §2.2).
  defp color?(%{} = steps) when not is_struct(steps),
    do: Enum.all?(steps, fn {n, c} -> is_integer(n) and Macaw.Layers.Color.literal?(c) end)

  defp color?(value), do: Macaw.Layers.Color.value?(value)

  # A name of `kind` is the library's or one extension's: a library name added, and a name
  # an earlier extension added, are each a fault at the later.
  defp owners(indexed, kind, library) do
    {_seen, faults} =
      Enum.reduce(indexed, {%{}, []}, fn {ext, i}, acc ->
        ext
        |> names(kind)
        |> Map.keys()
        |> Enum.sort()
        |> Enum.reduce(acc, fn name, {seen, faults} ->
          at = [:extensions, i, kind, name]

          cond do
            name in library -> {seen, faults ++ [{at, :library_name}]}
            Map.has_key?(seen, name) -> {seen, faults ++ [{at, {:added_by, seen[name].name()}}]}
            true -> {Map.put(seen, name, ext), faults}
          end
        end)
      end)

    faults
  end

  @doc false
  # Every style the extensions add, `name => {group, entry}`, each name a string and each
  # entry's names too.
  @spec styles([module()]) :: %{String.t() => {group(), map() | list()}}
  def styles(extensions), do: Enum.reduce(extensions, %{}, &Map.merge(&2, names(&1, :styles)))

  @doc false
  # Every color the extensions add, `name => value`, each name a string and each value's
  # names too.
  @spec colors([module()]) :: %{String.t() => term()}
  def colors(extensions), do: Enum.reduce(extensions, %{}, &Map.merge(&2, names(&1, :colors)))

  @typedoc false
  @type added :: %{styles: map(), colors: map(), style_type: module()}

  @doc false
  # What a list of extensions adds, normalized: its styles, its colors and the style type
  # the palette stacks with. A theme works it out once, when it is built, and keeps it
  # (`Macaw.Layers.Theme`'s `added`, spec/04 §2.7), so no lookup normalizes per call.
  @spec added([module()]) :: added()
  def added(extensions),
    do: %{
      styles: styles(extensions),
      colors: colors(extensions),
      style_type: style_type(extensions)
    }

  @doc """
  The words the extensions' styles and defaults use, as the JSON reader's vocabulary
  (`Macaw.Layers.Form.read/3`'s `vocabulary:`): what a host gives a bundle holding
  themes, `Macaw.Layers.Bundle.from_json(json, types, vocabularies: %{Theme.Document =>
  words(extensions)})`, as `Macaw.Layers.Theme.Document.from_json/2` does from
  `extensions:`.
  """
  @spec words([module()]) :: %{keys: [atom()], atoms: [atom()]}
  def words(extensions) do
    Enum.reduce(extensions, %{keys: [], atoms: []}, fn ext, acc ->
      words = own_words(ext)

      %{
        keys: Enum.uniq(acc.keys ++ Map.get(words, :keys, [])),
        atoms: Enum.uniq(acc.atoms ++ Map.get(words, :atoms, []))
      }
    end)
  end

  @doc false
  # The style type the palette stacks with: the one an extension gives, else the library's.
  @spec style_type([module()]) :: module()
  def style_type(extensions) do
    case Enum.find(extensions, &Callback.exported?(&1, :style_type, 0)) do
      nil -> Macaw.Layers.Theme.Style
      ext -> ext.style_type()
    end
  end

  defp own_words(ext),
    do: if(Callback.exported?(ext, :words, 0), do: ext.words(), else: %{})

  defp style_entry({group, entry}), do: {group, Names.entry(:styles, entry)}
  defp style_entry(other), do: other

  # An extension's names, read as a theme holds them, by the theme's one normalization. A
  # name given both ways in one map is `check/3`'s fault; read here, the string's entry is
  # the name's, so this answers for any extension.
  defp names(ext, kind) do
    case raw_names(ext, kind) do
      {:ok, names} when is_map(names) ->
        names

      {:ok, _not_a_map} ->
        %{}

      {:duplicate, _name} ->
        ext
        |> apply(kind, [])
        |> Enum.sort_by(fn {name, _entry} -> is_binary(name) end)
        |> Map.new(fn {name, value} -> {Names.name(name), entry(kind).(value)} end)
    end
  end

  defp raw_names(ext, kind), do: Names.name_map(apply(ext, kind, []), entry(kind))

  defp entry(:styles), do: &style_entry/1
  defp entry(:colors), do: &Names.entry(:colors, &1)
end
