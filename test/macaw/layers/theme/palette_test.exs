defmodule Macaw.Layers.Theme.PaletteTest do
  @moduledoc """
  A theme's style palette (spec/04 §2.4, §2.6): every built-in theme defines it, in compound
  parts, and holds its contracts, each contract refuses a breaking entry naming the theme,
  the entry and the term, a missing name falls back to the default theme's entry whole,
  and `style/2` and `style_names/1` read it.
  """
  use ExUnit.Case, async: true

  import Macaw.Layers.Color, only: [sigil_RGB: 2]

  alias Macaw.Layers.Theme

  @themes [Theme.default(), Theme.dark(), Theme.color_safe(), Theme.print()]
  # The palette's names are strings, as every name of a theme is (spec/04 §2.1).
  @roles ~w(good warning bad info neutral)
  @states ~w(hover focused selected active disabled muted emphasis breakpoint)
  @furniture ~w(axis grid label title caption value annotation)
  @modifiers ~w(bold italic thin thick dashed dotted outline)

  # A palette entry holds its colors typed: a name is `{:color, name}`, the name a string.
  # Entries are written in their parts, a paint as `%{type: :solid, color: …}`: unlike
  # visualize, the library reads no shorthand paint such as `fill: :bad`.
  defp solid(color) when is_atom(color) or is_binary(color),
    do: %{type: :solid, color: {:color, to_string(color)}}

  defp solid(color), do: %{type: :solid, color: color}

  # The contract a theme's fields break, worded as the theme names it: new/1's
  # first `{:contract, message}` fault, at `[:styles | :colors | :ramps, name]`: every
  # contract broken is a fault now, the first the one it raised for.
  defp refusal(fields) do
    assert {:error, [{[kind, name], {:contract, message}} | _]} =
             Theme.new([name: :house] ++ fields)

    ~s(theme "house": #{kind |> Atom.to_string() |> String.trim_trailing("s")} "#{name}" breaks its contract: #{message})
  end

  describe "the built-in themes" do
    @tag verifies: "themes-palette-entries"
    test "every one defines every name of the palette and holds every contract" do
      for theme <- @themes do
        assert Theme.check(theme) == :ok, inspect(theme.name)
        assert Theme.violations(theme) == [], inspect(theme.name)
        assert theme.styles |> Map.keys() |> Enum.sort() == Enum.sort(Theme.style_names(theme))
      end
    end

    @tag verifies: "themes-palette-entries"
    test "the names are ten style series, then the roles, the states, the furniture and the modifiers" do
      for theme <- @themes do
        series = Enum.map(1..10, &"style_#{&1}")

        assert Theme.style_names(theme) ==
                 series ++ @roles ++ @states ++ @furniture ++ @modifiers
      end
    end

    @tag verifies: "themes-palette-entries"
    test "the four furniture styles axis, grid, label and title are the same on every theme" do
      label = %{fill: solid(:text), font: %{family: :font_family, size: :label_size}}

      for theme <- @themes do
        assert styled(theme, :axis) ==
                 %{
                   stroke: solid(:axis),
                   fill: solid(:text),
                   font: %{family: :font_family, size: :font_size}
                 }

        assert styled(theme, :grid) == %{stroke: solid(:grid)}
        assert styled(theme, :label) == label

        assert styled(theme, :title) ==
                 %{label | font: %{family: :font_family, size: :title_size, weight: :bold}}
      end
    end

    @tag verifies: "themes-palette-entries"
    test "the default :muted is the board's dim and :selected is heavier only" do
      for theme <- [Theme.default(), Theme.dark(), Theme.color_safe(), Theme.print()] do
        assert styled(theme, :muted) == %{opacity: 0.25}
        # No color and no outline of its own, so a stroked mark keeps its paint.
        assert styled(theme, :selected) == %{stroke: %{width: 2}}
      end
    end

    @tag verifies: "themes-palette-entries"
    test "no two of the ten style series share both marker and dash" do
      theme = Theme.default()

      looks =
        for k <- 1..10,
            s = styled(theme, {:style, k}),
            do: {s.marker.shape, s.stroke[:dash]}

      assert length(Enum.uniq(looks)) == 10
    end

    @tag verifies: "themes-palette-entries"
    test "each modifier changes one thing" do
      theme = Theme.default()

      assert styled(theme, :bold) == %{font: %{weight: :bold}}
      assert styled(theme, :italic) == %{font: %{style: :italic}}
      assert styled(theme, :thin) == %{stroke: %{width: 1}}
      assert styled(theme, :thick) == %{stroke: %{width: 3}}
      assert styled(theme, :dashed) == %{stroke: %{dash: "6 3"}}
      assert styled(theme, :dotted) == %{stroke: %{dash: "1 3", cap: :round}}
      assert styled(theme, :outline) == %{fill: %{type: :none}}

      for name <- @modifiers, do: assert(map_size(styled(theme, name)) == 1)
    end
  end

  describe "style/2" do
    @tag verifies: "themes-palette-entries"
    test "a role's :cue is its dash and glyph, and a solid dash is no key" do
      for theme <- @themes, role <- @roles do
        entry = styled(theme, role)
        cue = cue_of(role)
        # The print theme hatches four role fills, in the role's color.
        hatched? = theme.name == "print" and role != "neutral"
        fill = if hatched?, do: Map.take(entry.fill, [:type, :color]), else: entry.fill
        expected = if hatched?, do: %{type: :hatch, color: {:color, role}}, else: solid(role)
        assert fill == expected and entry.stroke.color == {:color, role}
        assert entry.marker.shape == cue.glyph
        assert Map.get(entry.stroke, :dash) == cue.dash
      end

      refute Map.has_key?(styled(Theme.default(), :good).stroke, :dash)
    end

    @tag verifies: "themes-palette-entries"
    test "{:style, i} cycles over the style series as {:series, i} cycles over the colors" do
      theme = Theme.default()
      assert styled(theme, {:style, 1}) == styled(theme, :style_1)
      assert styled(theme, {:style, 11}) == styled(theme, :style_1)
      assert styled(theme, {:style, 23}) == styled(theme, :style_3)
    end

    @tag verifies: "themes-palette-entries"
    test "a theme's own style series is its length, and {:style, i} cycles over it" do
      a = %{fill: solid({:series, 1}), marker: %{shape: :circle}}
      b = %{fill: solid({:series, 2}), marker: %{shape: :square}}
      theme = %{Theme.default() | styles: %{"style_1" => a, "style_2" => b}}

      assert Enum.take(Theme.style_names(theme), 3) == ["style_1", "style_2", "good"]
      assert styled(theme, {:style, 3}) == a
      assert Theme.check(theme) == :ok

      assert Theme.style(theme, :style_3) == {:error, [{[], {:unknown_style, "style_3"}}]}
    end

    @tag verifies: "themes-palette-entries"
    test "an unknown name, or a style index that is not a positive integer, is a fault" do
      assert Theme.style(Theme.default(), :sparkle) ==
               {:error, [{[], {:unknown_style, "sparkle"}}]}

      for bad <- [{:style, 0}, {:style, "1"}, 3, nil],
          do: assert(Theme.style(Theme.default(), bad) == {:error, [{[], {:type, :style_name}}]})

      assert Theme.format({[], {:unknown_style, "sparkle"}}) =~ "style_names/1"
    end
  end

  describe "fallback" do
    @tag verifies: "themes-palette-entries"
    test "a theme lacking a name takes the default theme's entry, whole" do
      theme = %{Theme.dark() | styles: %{"muted" => %{opacity: 0.5}}}

      assert styled(theme, :muted) == %{opacity: 0.5}
      assert styled(theme, :selected) == styled(Theme.default(), :selected)
      assert styled(theme, :style_4) == styled(Theme.default(), :style_4)
      assert Theme.style_names(theme) == Theme.style_names(Theme.default())
    end

    @tag verifies: "themes-palette-entries"
    test "a theme with no styles at all falls back for every name" do
      theme = %{Theme.default() | styles: nil}

      for name <- Theme.style_names(Theme.default()) do
        assert styled(theme, name) == styled(Theme.default(), name)
      end
    end

    @tag verifies: "themes-palette-entries"
    test "new/1 and merge/2 merge styles key by key, as ramps and roles" do
      theme = Theme.merge!(Theme.dark(), styles: %{selected: %{stroke: %{width: 4}}})
      assert styled(theme, :selected) == %{stroke: %{width: 4}}
      assert styled(theme, :hover) == styled(Theme.dark(), :hover)
      assert styled(Theme.new!(styles: [muted: %{opacity: 0.1}]), :muted) == %{opacity: 0.1}
    end
  end

  describe "contracts refuse a breaking entry, naming the theme, the entry and the term" do
    @tag verifies: "themes-palette-contracts"
    test "a role style may paint in any color: a theme restyles a meaning" do
      vermilion =
        Theme.new!(
          colors: %{vermilion: ~RGB"#d55e00"},
          styles: %{bad: %{fill: solid(:vermilion)}}
        )

      # A name is its string, the theme's own as the library's.
      assert vermilion.styles["bad"] == %{fill: solid("vermilion")}

      assert Theme.new!(
               styles: %{info: %{stroke: %{type: :solid, color: ~RGB"#3b6fa8", width: 2}}}
             ).styles["info"] ==
               %{stroke: %{type: :solid, color: ~RGB"#3b6fa8", width: 2}}

      assert Theme.new!(styles: %{neutral: %{stroke: %{width: 2}}}).styles["neutral"] == %{
               stroke: %{width: 2}
             }
    end

    @tag verifies: "themes-palette-contracts"
    test "a role style's paint reaches 3:1 against the background, its text 4.5:1 (WCAG)" do
      assert refusal(colors: %{warning: ~RGB"#f5c242"}) ==
               "theme \"house\": style \"warning\" breaks its contract: fill {:color, \"warning\"} is " <>
                 "1.65:1 against #ffffff; a role style's paint must reach 3:1 (WCAG 1.4.11, " <>
                 "non-text contrast)"

      assert refusal(
               colors: %{bad: ~RGB"#e0484e"},
               styles: %{bad: %{fill: solid(:bad), font: %{size: 12}}}
             ) =~
               "fill {:color, \"bad\"} is 4.03:1 against #ffffff; a role style's text must reach " <>
                 "4.5:1 (WCAG 1.4.3, text contrast)"

      # Measured against the theme's own background: the dark theme's roles read on it.
      assert Theme.check(Theme.dark()) == :ok

      assert refusal(background: ~RGB"#1b1e24", colors: %{neutral: ~RGB"#3a3f48"}) =~
               ~r/style "neutral" breaks its contract: fill \{:color, "neutral"\} is 1\.\d\d:1 against #1b1e24/
    end

    @tag verifies: "themes-palette-contracts"
    test "the role styles' colors are distinct from each other" do
      assert refusal(styles: %{bad: %{fill: solid(:good)}}) ==
               "theme \"house\": style \"bad\" breaks its contract: the role styles' colors must be " <>
                 "distinct, but \"good\" paints {:color, \"good\"} and \"bad\" {:color, \"good\"}, 0.0 ΔEOK " <>
                 "apart, under the just-noticeable 0.02"

      assert refusal(styles: %{warning: %{fill: solid({:ramp, :status, 1})}}) =~
               ~r/style "bad" breaks its contract: the role styles' colors must be distinct, but "warning" paints \{:ramp, "status", 1\} and "bad"/
    end

    @tag verifies: "themes-palette-contracts"
    test "the role styles differ from each other without hue" do
      look = fn role ->
        %{fill: solid(role), stroke: %{color: role}, marker: %{shape: :circle}}
      end

      assert refusal(styles: %{good: look.(:good), warning: look.(:warning)}) ==
               "theme \"house\": style \"warning\" breaks its contract: role styles must differ in " <>
                 "something besides the colors of fill and stroke (a dash, a marker, a weight), " <>
                 "but \"good\" and \"warning\" differ only in hue"
    end

    @tag verifies: "themes-palette-contracts"
    test "every color name a palette entry paints with resolves" do
      assert refusal(styles: %{hover: %{stroke: %{color: {:color, :nope}, width: 2}}}) ==
               ~s(theme "house": style "hover" breaks its contract: names "nope", not a color of the ) <>
                 "theme's color table"
    end

    @tag verifies: "themes-palette-contracts"
    test "a state style changes a non-hue key, never only a color" do
      message = refusal(styles: %{hover: %{stroke: solid(:bad)}})
      assert message =~ "theme \"house\": style \"hover\" breaks its contract"
      assert message =~ "a state style must read without hue"
      assert message =~ "got %{stroke: %{type: :solid, color: {:color, \"bad\"}}}"

      # A value that leaves the object as it is changes nothing.
      for neutral <- [
            %{opacity: 1},
            %{stroke: %{placement: :center}},
            %{effect: %{type: :none}},
            %{stroke: %{dash: ""}}
          ] do
        assert refusal(styles: %{selected: neutral}) =~ ~s(style "selected" breaks its contract)
      end

      for change <- [
            %{stroke: %{width: 2}},
            %{stroke: %{placement: :outside}},
            %{opacity: 0.5},
            %{fill: %{opacity: 0.2}},
            %{stroke: %{dash: "2 2"}}
          ] do
        assert Theme.new!(styles: %{active: change}).styles["active"] == change
      end

      # A word outside the library's vocabulary is kept as given: the vocabulary is the
      # JSON reader's (spec/04 §2.1, §5), never new/1's.
      assert Theme.new!(styles: %{active: %{effect: %{type: :shadow}}}).styles["active"] ==
               %{effect: %{type: :shadow}}
    end

    @tag verifies: "themes-palette-contracts"
    test "neighboring style series differ in something besides hue, the wrap included" do
      a = %{fill: solid({:series, 1}), stroke: solid({:series, 1}), marker: %{shape: :circle}}
      b = %{fill: solid({:series, 2}), stroke: solid({:series, 2}), marker: %{shape: :square}}

      same_as_a = %{
        fill: solid({:series, 3}),
        stroke: solid({:series, 3}),
        marker: %{shape: :circle}
      }

      assert refusal(styles: %{style_1: a, style_2: %{b | marker: %{shape: :circle}}}) =~
               ~s(style "style_2" breaks its contract: neighboring style series must differ in ) <>
                 "something besides the colors of fill and stroke (a dash, a marker, a weight), " <>
                 ~s(but "style_1" and "style_2" differ only in hue)

      # A theme of exactly three entries is a struct, so the wrap is "style_3" beside "style_1".
      theme = %{
        Theme.default()
        | styles: %{"style_1" => a, "style_2" => b, "style_3" => same_as_a}
      }

      assert {:error, {:style, "style_1"}, message} = Theme.check(theme)
      assert message =~ ~s("style_3" and "style_1" differ only in hue)
    end

    @tag verifies: "themes-palette-contracts"
    test "a style series of one entry is its own neighbor" do
      entry = %{fill: solid({:series, 1}), marker: %{shape: :circle}}
      theme = %{Theme.default() | styles: %{"style_1" => entry}}
      assert {:error, {:style, "style_1"}, message} = Theme.check(theme)
      assert message =~ "has itself for a neighbor"
    end

    @tag verifies: "themes-palette-contracts"
    test "a text furniture entry resolves a font family and a size" do
      assert refusal(styles: %{caption: %{fill: solid(:text), font: %{size: :font_size}}}) ==
               "theme \"house\": style \"caption\" breaks its contract: a text style must resolve a " <>
                 "font family, a string or :font_family; got font.family: nil"

      assert refusal(styles: %{value: %{font: %{family: "Inter", size: 0}}}) =~
               ~r/style "value" .*must resolve a size, .*got font.size: 0/

      assert refusal(styles: %{axis: %{font: %{family: :font_family, size: :grid}}}) =~
               ~r/style "axis" .*got font.size: :grid/

      assert Theme.new!(styles: %{title: %{font: %{family: "Inter", size: 20}}}).styles["title"] ==
               %{font: %{family: "Inter", size: 20}}
    end

    @tag verifies: "themes-palette-contracts"
    test ":grid resolves a stroke" do
      assert refusal(styles: %{grid: %{stroke: %{width: 1}}}) ==
               "theme \"house\": style \"grid\" breaks its contract: the grid must resolve a stroke, " <>
                 "a color other than :none; got stroke.color: nil"

      assert refusal(styles: %{grid: %{stroke: %{type: :none}}}) =~ "got stroke.color: :none"

      assert Theme.new!(styles: %{grid: %{stroke: %{type: :solid, color: :axis, width: 0.5}}}).styles[
               "grid"
             ].stroke ==
               %{type: :solid, color: {:color, "axis"}, width: 0.5}
    end

    @tag verifies: "themes-palette-contracts"
    test "an entry is flat: no extends" do
      assert refusal(styles: %{emphasis: %{extends: :selected, stroke: %{width: 3}}}) ==
               "theme \"house\": style \"emphasis\" breaks its contract: a palette entry is flat and " <>
                 "may not use extends, got extends: :selected"
    end

    @tag verifies: "themes-palette-contracts"
    test "an entry is a style node" do
      assert refusal(styles: %{muted: 0.25}) =~
               "style \"muted\" breaks its contract: an entry is a style node, a map of style keys, got 0.25"
    end

    @tag verifies: "themes-palette-contracts"
    test ":cue only on a role's dash or symbol" do
      assert refusal(styles: %{hover: %{stroke: %{width: 2, dash: :cue}}}) =~
               ~r/style "hover" .*"hover" is not a role; got stroke.dash: :cue/

      assert refusal(styles: %{bad: %{fill: solid(:bad), stroke: %{type: :solid, color: :cue}}}) =~
               ~r/style "bad" .*only on stroke.dash or marker.shape; got stroke.color: :cue/
    end

    @tag verifies: "themes-palette-contracts"
    test "no unknown names, and no gap in the style series" do
      assert refusal(styles: %{sparkle: %{opacity: 0.5}}) =~
               ~r/^theme "house": style "sparkle" breaks its contract: is not a name of the palette; a theme cannot add one/

      assert refusal(styles: %{style_12: %{marker: %{shape: :star}}}) =~
               ~s(style "style_12" breaks its contract: the style series runs "style_1" to "style_n" ) <>
                 ~s(with no gap, and "style_11" is missing below "style_12")
    end

    @tag verifies: "themes-palette-contracts"
    test "violations/1 names every breaking entry, after the ramps and roles" do
      theme = %{
        Theme.default()
        | colors: Map.put(Theme.default().colors, "neutral", ~RGB"#ff0000"),
          styles: %{"bad" => %{fill: :good}, "hover" => %{stroke: :bad}, "sparkle" => %{}}
      }

      # The palette's own, then the role styles as a set once the table reads.
      assert theme |> Theme.violations() |> Enum.map(&elem(&1, 0)) ==
               [{:color, "neutral"}, {:style, "hover"}, {:style, "sparkle"}]

      assert {:error, {:color, "neutral"}, _} = Theme.check(theme)
    end
  end

  # The value of a theme query that answers {:ok, value} (#36).
  defp cue_of(role) do
    {:ok, cue} = Theme.cue(role)
    cue
  end

  defp styled(theme, name) do
    {:ok, style} = Theme.style(theme, name)
    style
  end
end
