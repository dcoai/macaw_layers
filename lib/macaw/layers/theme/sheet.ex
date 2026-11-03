defmodule Macaw.Layers.Theme.Sheet do
  @moduledoc """
  A theme compiled to a stylesheet (spec/04 §6): custom properties scoped by a class,
  `.mw-theme-<name>`, so every element under that class draws in the theme and a page
  switches theme by its class alone. Adopters emit the same class and properties, so a
  visualize chart standalone and on a page reads the same properties.

      Macaw.Layers.Theme.Sheet.stylesheet(
        [Macaw.Layers.Theme.default(), Macaw.Layers.Theme.dark()],
        auto: {Macaw.Layers.Theme.default(), Macaw.Layers.Theme.dark()}
      )

  The sheet's bytes are a pure function of its themes, so it is cached and served by its
  digest. There is never a `<style>` element per component.

  Ported from visualize's `Visualize.Theme.stylesheet/1` and `color_scheme/2`.
  """

  alias Macaw.Layers.Theme
  alias Macaw.Layers.Theme.Table

  # In high-contrast mode the furniture is the user's system colors, so what is drawn from
  # the theme agrees with the palette the browser forces.
  @forced [
    text: "CanvasText",
    axis: "CanvasText",
    background: "Canvas",
    surface: "Canvas",
    grid: "GrayText"
  ]

  @doc """
  The theme's rule: `.mw-theme-<name>` declaring every slot, then each of the theme's own
  colors that is not a slot and each step it pins other than 500, then the forced-colors
  block: `{:ok, css}`. A theme `new/1` built has a name of lower-case words; one written by
  hand whose name isn't is `{:type, :word}` at `[:name]`, so a sheet can never be broken
  out of through a name.

      iex> {:ok, css} = Macaw.Layers.Theme.Sheet.rule(Macaw.Layers.Theme.default())
      iex> css |> String.split("\\n") |> Enum.take(2)
      [".mw-theme-default {", "  --mw-series-1: #3b6fa8;"]
  """
  @spec rule(Theme.t()) :: {:ok, String.t()} | {:error, [Macaw.Layers.Fault.t(), ...]}
  def rule(%Theme{} = theme) do
    with {:ok, class} <- class(theme.name),
         do: {:ok, block(class, declarations(theme), "") <> forced(class)}
  end

  @doc """
  The rule `.mw-theme-auto`: `light`'s properties, and `dark`'s under
  `@media (prefers-color-scheme: dark)`, then the forced-colors block: `{:ok, css}`. It
  names no theme, so it has no fault; the answer is a value as every sheet's is.
  """
  @spec auto(Theme.t(), Theme.t()) :: {:ok, String.t()}
  def auto(%Theme{} = light, %Theme{} = dark) do
    class = ".mw-theme-auto"

    {:ok,
     block(class, declarations(light), "") <>
       "@media (prefers-color-scheme: dark) {\n" <>
       block(class, declarations(dark), "  ") <> "}\n" <> forced(class)}
  end

  @doc """
  The whole static sheet: one rule per theme, in order, then, with `auto: {light, dark}`,
  the auto rule: `{:ok, css}`, or every theme's fault at its index, `[i, :name]`.
  """
  @spec stylesheet([Theme.t()], keyword()) ::
          {:ok, String.t()} | {:error, [Macaw.Layers.Fault.t(), ...]}
  def stylesheet(themes, opts \\ []) when is_list(themes) do
    {rules, faults} =
      themes
      |> Enum.with_index()
      |> Enum.map_reduce([], fn {theme, i}, faults ->
        case rule(theme) do
          {:ok, css} -> {css, faults}
          {:error, own} -> {"", faults ++ for({path, reason} <- own, do: {[i | path], reason})}
        end
      end)

    auto =
      case Keyword.fetch(opts, :auto) do
        {:ok, {light, dark}} -> elem(auto(light, dark), 1)
        :error -> ""
      end

    if faults == [], do: {:ok, Enum.join(rules) <> auto}, else: {:error, faults}
  end

  defp class(name) do
    if is_binary(name) and Table.word?(name),
      do: {:ok, ".mw-theme-" <> String.replace(name, "_", "-")},
      else: {:error, [{[:name], {:type, :word}}]}
  end

  defp block(class, lines, indent),
    do:
      "#{indent}#{class} {\n" <> Enum.map_join(lines, "", &"#{indent}  #{&1}\n") <> "#{indent}}\n"

  defp forced(class) do
    lines =
      Enum.map_join(@forced, "", fn {slot, system} ->
        "    #{Table.css_property(Kernel.to_string(slot))}: #{system};\n"
      end)

    "@media (forced-colors: active) {\n  #{class} {\n" <> lines <> "  }\n}\n"
  end

  # One `--mw-<name>: value;` per slot, then per own color that is not a slot, in name
  # order, each followed by the steps it pins.
  defp declarations(theme) do
    slots = Theme.slots(theme)
    taken = MapSet.new(slots)

    own =
      theme
      |> Table.own_colors()
      |> Map.keys()
      |> Enum.reject(&(&1 in taken))
      |> Enum.sort()

    for name <- slots ++ own, line <- declaration(theme, name), do: line
  end

  # A name the theme can't resolve (a struct written by hand) declares nothing.
  defp declaration(theme, name) do
    case Table.value(theme, name) do
      {:ok, {kind, value}} ->
        property = Table.css_property(name)
        ["#{property}: #{Table.css_value(kind, value)};" | pinned(theme, name, property)]

      {:error, _reason} ->
        []
    end
  end

  defp pinned(theme, name, property) do
    case Map.get(Table.own_colors(theme), name) do
      %{} = steps when not is_struct(steps) ->
        for {n, literal} <- Enum.sort(steps),
            n != 500,
            do: "#{property}-#{n}: #{Table.css_value(:color, literal)};"

      _other ->
        []
    end
  end
end
