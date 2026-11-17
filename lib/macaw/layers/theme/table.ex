defmodule Macaw.Layers.Theme.Table do
  @moduledoc false
  # A theme's color table (spec/04 §2.2): a name's entry looked up in the theme's own
  # `colors`, then the default theme's, then the extensions', then the CSS named colors, by
  # the name's string, as every name of a theme is; a name's literal color through any chain
  # of names; a ramp's anchors as literals; and each own entry held to what an entry may be.
  # A literal is the term `%Macaw.Layers.Color{}`; a string is never a color (spec/04 §1.1).
  #
  # Ported from the color-table half of visualize's `Visualize.Theme`.

  alias Macaw.Layers.{Color, Theme}
  alias Macaw.Layers.Color.Typed
  alias Macaw.Layers.Theme.{Contract, Names}

  # The CSS named colors as literals, read once when this compiles.
  @css_colors Map.new(Color.named_colors(), &{&1, Color.parse!(&1)})

  @doc false
  @spec own_colors(Theme.t()) :: map()
  def own_colors(%Theme{colors: colors}) when is_map(colors), do: colors
  def own_colors(%Theme{}), do: %{}

  @doc false
  @spec extra_colors(Theme.t()) :: map()
  def extra_colors(%Theme{} = theme), do: Theme.added(theme).colors

  @doc false
  # A name's entry, or `nil` when the table has no such name. A theme lacking a role takes
  # the default's, never a series color (§2.3).
  @spec lookup(Theme.t(), atom() | String.t()) :: term()
  def lookup(theme, name) do
    name = Names.name(name)

    Map.get(own_colors(theme), name) || Map.get(Theme.default_colors(), name) ||
      Map.get(extra_colors(theme), name) || Map.get(@css_colors, name)
  end

  @doc false
  # A name's literal, or `nil` where it reaches none: a chain of names that reaches itself
  # (`Theme.violations/1` reports it), or a ramp position the theme can't place.
  @spec literal(Theme.t(), atom() | String.t()) :: Color.t() | nil
  def literal(theme, name), do: literal(theme, Names.name(name), [])

  defp literal(theme, name, seen) do
    if name in seen, do: nil, else: entry_literal(theme, name, lookup(theme, name), seen)
  end

  # The literal a name's entry, already looked up, reaches.
  defp entry_literal(theme, name, entry, seen) do
    case entry do
      %Color{} = literal ->
        literal

      {:ramp, ramp, t} ->
        with({:ok, literal} <- Theme.ramp(theme, ramp, t), do: literal, else: (_ -> nil))

      {:color, other} ->
        literal(theme, Names.name(other), [name | seen])

      %{500 => %Color{} = base} ->
        base

      value ->
        Typed.resolve(value, theme, :literal)
    end
  end

  @doc false
  # The literal a theme pins at step `n` of a name, `nil` when it pins none there.
  @spec step(Theme.t(), atom() | String.t(), number()) :: Color.t() | nil
  def step(theme, name, n) do
    case lookup(theme, name) do
      %{^n => %Color{} = literal} -> literal
      _unpinned -> nil
    end
  end

  @doc false
  # A ramp's anchors as literals, the default theme's where the theme lacks the ramp.
  # `nil` for a name that is no ramp of the contract.
  @spec anchors(Theme.t(), String.t()) :: [Color.t() | term()] | nil
  def anchors(theme, name) do
    if name in Contract.ramps() do
      anchors =
        case Map.get(theme.ramps || %{}, name) do
          [_, _ | _] = anchors -> anchors
          _missing -> Map.fetch!(Theme.default_ramps(), name)
        end

      Enum.map(anchors, &(anchor_literal(theme, &1) || &1))
    end
  end

  @doc false
  # An anchor as the literal color it is: a literal as itself, a name the literal it holds
  # through any chain of names, a transform the literal it computes; `nil` for one that
  # reaches none. An anchor never reads a ramp, so it cannot loop.
  @spec anchor_literal(Theme.t(), term()) :: Color.t() | nil
  def anchor_literal(theme, anchor), do: anchor_literal(theme, anchor, [])

  defp anchor_literal(_theme, %Color{} = literal, _seen),
    do: if(Color.literal?(literal), do: literal)

  defp anchor_literal(theme, {:color, name}, seen) do
    name = Names.name(name)

    if name in seen do
      nil
    else
      case lookup(theme, name) do
        %Color{} = literal -> anchor_literal(theme, literal, seen)
        {:color, _} = next -> anchor_literal(theme, next, [name | seen])
        %{500 => %Color{} = base} -> anchor_literal(theme, base, seen)
        _other -> nil
      end
    end
  end

  defp anchor_literal(theme, value, seen) when is_tuple(value) do
    with true <- Color.value?(value),
         literals when literals != nil <- literal_names(theme, value, seen) do
      Typed.resolve(literals, theme, :literal)
    else
      _no -> nil
    end
  end

  defp anchor_literal(_theme, _anchor, _seen), do: nil

  defp literal_names(_theme, %Color{} = literal, _seen), do: literal
  defp literal_names(theme, {:color, _} = name, seen), do: anchor_literal(theme, name, seen)
  defp literal_names(_theme, {:contrast, :under}, _seen), do: nil

  defp literal_names(theme, {:blend, list}, seen) do
    literals = Enum.map(list, &literal_names(theme, &1, seen))
    if nil in literals, do: nil, else: {:blend, literals}
  end

  defp literal_names(theme, {:contrast, c}, seen) do
    with c when c != nil <- literal_names(theme, c, seen), do: {:contrast, c}
  end

  defp literal_names(theme, {op, c, t}, seen) when is_atom(op) and is_number(t) do
    with c when c != nil <- literal_names(theme, c, seen), do: {op, c, t}
  end

  defp literal_names(_theme, _other, _seen), do: nil

  @doc false
  # An entry of the theme's own `colors` held to what an entry may be: a literal color, a
  # color value whose names are the table's and do not reach the entry again, or pinned
  # steps. Text is refused naming the edges that read it.
  @spec entry(Theme.t(), atom() | String.t()) :: :ok | {:error, String.t()}
  def entry(theme, name) do
    value = Map.fetch!(own_colors(theme), name)

    cond do
      not word?(to_string(name)) ->
        {:error, "a color name is lower-case letters, digits and _, starting with a letter"}

      is_binary(value) ->
        {:error, Typed.text_hint(value)}

      Color.value?(value) ->
        names_resolve(theme, value, [name])

      is_map(value) and not is_struct(value) ->
        steps(value)

      true ->
        {:error,
         "#{inspect(value)} is not a color: a literal color, a color value or pinned steps"}
    end
  end

  defp steps(steps) do
    cond do
      not Map.has_key?(steps, 500) ->
        {:error,
         "pinned steps must include 500, the name's own color; got " <>
           inspect(Map.keys(steps), charlists: :as_lists)}

      bad = Enum.find(Map.keys(steps), &(not (is_integer(&1) and &1 >= 0 and &1 <= 1000))) ->
        {:error, "a pinned step is an integer in 0..1000, got #{inspect(bad)}"}

      bad = Enum.find(Map.values(steps), &(not Color.literal?(&1))) ->
        {:error, "a pinned step is a literal color#{step_words(bad)}"}

      true ->
        :ok
    end
  end

  defp step_words(text) when is_binary(text), do: ": " <> Typed.text_hint(text)
  defp step_words(other), do: ", got " <> inspect(other)

  @doc false
  # Whether every name in a color value is the table's, without a loop back to `seen`.
  @spec names_resolve(Theme.t(), term(), list()) :: :ok | {:error, String.t()}
  def names_resolve(theme, {:color, other}, seen) do
    other = Names.name(other)

    cond do
      other in seen ->
        {:error, "reaches itself through #{inspect(other)}"}

      lookup(theme, other) == nil and not Theme.color_name?(theme, other) ->
        {:error, "names #{inspect(other)}, which is not a color"}

      true ->
        names_resolve(theme, lookup(theme, other), [other | seen])
    end
  end

  def names_resolve(_theme, {:ramp, name, _t}, _seen) do
    if Names.name(name) in Contract.ramps(),
      do: :ok,
      else: {:error, "names the ramp #{inspect(name)}, which is not a ramp"}
  end

  def names_resolve(theme, {:blend, list}, seen),
    do: Enum.find_value(list, :ok, &error_or_nil(names_resolve(theme, &1, seen)))

  def names_resolve(theme, {_op, c, _t}, seen), do: names_resolve(theme, c, seen)
  def names_resolve(theme, {:contrast, c}, seen), do: names_resolve(theme, c, seen)
  def names_resolve(_theme, _value, _seen), do: :ok

  defp error_or_nil(:ok), do: nil
  defp error_or_nil(error), do: error

  # -- a slot's value ---------------------------------------------------------------------

  @doc false
  # A slot or name as `{:ok, {kind, value}}`, `kind` saying how CSS writes it; an unknown
  # name, or a series slot beyond the palette, `{:error, {:unknown_slot, name}}`, and a name
  # whose chain reaches no literal `{:error, {:unresolved_color, name}}`.
  @spec value(Theme.t(), atom() | String.t()) ::
          {:ok, {:color | :font | :size, term()}} | {:error, term()}
  def value(theme, slot) do
    case Theme.field(slot) do
      :font_family -> {:ok, {:font, theme.font_family}}
      nil -> table_value(theme, slot)
      field -> {:ok, {kind(field), Map.fetch!(theme, field)}}
    end
  end

  defp kind(field), do: if(field in Theme.size_slots(), do: :size, else: :color)

  defp table_value(%Theme{series: series} = theme, slot) do
    case series_index(slot) do
      k when is_integer(k) and k >= 1 and k <= length(series) ->
        {:ok, {:color, Enum.at(series, k - 1)}}

      _other ->
        name = Names.name(slot)

        # One lookup: the entry found is the one its literal is read from.
        case lookup(theme, name) do
          nil ->
            {:error, {:unknown_slot, slot}}

          entry ->
            case entry_literal(theme, name, entry, []) do
              nil -> {:error, {:unresolved_color, slot}}
              literal -> {:ok, {:color, literal}}
            end
        end
    end
  end

  @doc false
  # The custom-property name of a name the theme holds, a word: `--mw-` and the name with
  # `_` as `-` (`Theme.css_name/1` checks one given).
  @spec css_property(String.t()) :: String.t()
  def css_property(name), do: "--mw-" <> String.replace(name, "_", "-")

  @doc false
  @spec series_index(term()) :: pos_integer() | nil
  def series_index(slot) when is_binary(slot) do
    with "series_" <> rest <- slot,
         {k, ""} <- Integer.parse(rest) do
      k
    else
      _ -> nil
    end
  end

  def series_index(_slot), do: nil

  @doc false
  @spec word?(String.t()) :: boolean()
  # A spelling in the grammar of a theme's names, `Color.name?/1`.
  def word?(spelling) when is_binary(spelling), do: Color.name?(spelling)

  @doc false
  # A value as CSS writes it: a size in px, a literal color its CSS text (spec/04 §1.6), and
  # a string with the characters that would end its declaration, its rule or a `<style>`
  # around the sheet, and every control character, written as CSS escapes. A reader refuses
  # these in a font family (spec/01 §8); the writer does not rely on it.
  @spec css_value(atom(), term()) :: String.t()
  def css_value(:size, n), do: "#{n}px"
  def css_value(:color, %Color{} = literal), do: Color.to_css(literal)
  def css_value(_kind, value) when is_binary(value), do: css_escape(value)
  def css_value(_kind, value), do: to_string(value)

  @escaped ["<", ">", ";", "{", "}", "\\" | Enum.map(Enum.to_list(0..31) ++ [127], &<<&1>>)]

  defp css_escape(value) do
    case :binary.match(value, @escaped) do
      :nomatch ->
        value

      _found ->
        String.replace(value, @escaped, fn char ->
          "\\" <> (char |> :binary.first() |> Integer.to_string(16)) <> " "
        end)
    end
  end
end
