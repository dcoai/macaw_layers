defmodule Macaw.Layers.Theme.ThemeTest do
  @moduledoc "`Macaw.Layers.Theme` (spec/04 §2.1, §3.1, §3.2): slots, both modes, both themes' contrast."
  use ExUnit.Case, async: true

  import Macaw.Layers.Color, only: [sigil_RGB: 2]

  alias Macaw.Layers.{Color, Theme}

  doctest Theme

  @fixed ~w(axis grid text background surface good warning bad info neutral font_family font_size
             label_size title_size)

  describe "slots" do
    @tag verifies: "themes-slots-order"
    test "series first, then the fixed slots, for both themes" do
      series = Enum.map(1..10, &"series_#{&1}")
      assert Theme.slots(Theme.default()) == series ++ @fixed
      assert Theme.slots(Theme.dark()) == series ++ @fixed
      assert Theme.slots(Theme.new!(series: [~RGB"#000"])) == ["series_1" | @fixed]
    end

    @tag verifies: "themes-slots-order"
    test "{:series, i} cycles over the palette" do
      theme = Theme.new!(series: [~RGB"#111", ~RGB"#222", ~RGB"#333"])
      assert slot_of(theme, 1) == "series_1"
      assert slot_of(theme, 3) == "series_3"
      assert slot_of(theme, 4) == "series_1"
      assert theme_resolved(theme, {:series, 5}, :literal) === ~RGB"#222"
      assert theme_resolved(theme, {:series, 5}, :css) == "var(--mw-series-2, #222222)"
      assert Theme.series_slot(theme, 0) == {:error, [{[:i], {:type, :pos_integer}}]}
      assert Theme.resolve(theme, {:series, 0}, :css) == {:error, [{[:i], {:type, :pos_integer}}]}
    end

    @tag verifies: "themes-slots-order"
    test "an unknown slot, or a series slot beyond the palette, is a fault" do
      theme = Theme.new!(series: [~RGB"#111", ~RGB"#222"])

      for {slot, mode} <- [series_3: :literal, series_0: :css, accent: :css] do
        assert Theme.resolve(theme, slot, mode) ==
                 {:error, [{[], {:unknown_slot, Atom.to_string(slot)}}]}
      end

      assert Theme.resolve(theme, 3, :css) == {:error, [{[], {:type, :slot}}]}
      assert Theme.resolve(theme, :axis, :svg) == {:error, [{[:mode], {:enum, [:literal, :css]}}]}
      assert Theme.format({[], {:unknown_slot, "accent"}}) =~ ~s("accent" is not a slot)

      # css_name/1 maps any name of lower-case words (spec/04 §2.2, §3.1), a host's own
      # names included, so it refuses only a name that is not one.
      assert Theme.css_name("Accent") == {:error, [{[], {:type, :word}}]}
      assert Theme.css_name(3) == {:error, [{[], {:type, :word}}]}
    end
  end

  describe "resolve/3" do
    @tag verifies: "themes-resolve-modes"
    test ":literal is the stored value, a literal color, a number for a size" do
      theme = Theme.default()
      assert theme_resolved(theme, :series_1, :literal) === ~RGB"#3b6fa8"
      assert theme_resolved(theme, :axis, :literal) === ~RGB"#666666"
      assert theme_resolved(theme, :font_family, :literal) == "sans-serif"
      assert theme_resolved(theme, :font_size, :literal) == 10
      assert theme_resolved(theme, :label_size, :literal) == 12
      assert theme_resolved(theme, :title_size, :literal) == 16
    end

    @tag verifies: "themes-resolve-modes"
    test ":css is a var() reference carrying the literal, sizes in px" do
      theme = Theme.dark()
      assert theme_resolved(theme, :series_10, :css) == "var(--mw-series-10, #b7bcc6)"
      assert theme_resolved(theme, :background, :css) == "var(--mw-background, #1b1e24)"
      assert theme_resolved(theme, :font_family, :css) == "var(--mw-font-family, sans-serif)"
      assert theme_resolved(theme, :font_size, :css) == "var(--mw-font-size, 10px)"
    end

    @tag verifies: "themes-resolve-modes"
    test "css_name hyphenates the slot" do
      assert css_name(:series_1) == "--mw-series-1"
      assert css_name(:font_family) == "--mw-font-family"
    end
  end

  describe ":surface" do
    @builtin [Theme.default(), Theme.dark()]

    @tag verifies: "themes-builtins-values"
    test "every built-in theme answers it, and lists it among its slots and color slots" do
      for theme <- @builtin do
        assert Color.literal?(theme_resolved(theme, :surface, :literal))
        assert "surface" in Theme.slots(theme)
        assert "surface" in Theme.color_slots(theme)
      end

      assert Theme.default().surface === ~RGB"#eef2f6"
      assert Theme.dark().surface === ~RGB"#23272f"
    end

    @tag verifies: "themes-floors-builtins"
    test "differs from :grid in both palettes, so the grid drawn over it stays visible" do
      for theme <- @builtin do
        refute Color.to_hex(theme.surface) == Color.to_hex(theme.grid),
               "#{theme.name}: :surface swallows the :grid drawn over it"
      end
    end

    @tag verifies: "themes-builtins-values"
    test "a host theme from new/1 that names none takes the light one, as any field" do
      assert Theme.new!(background: ~RGB"#000000").surface == Theme.default().surface
      assert Theme.new!(surface: ~RGB"#101010").surface === ~RGB"#101010"
    end
  end

  describe "new/1 and merge/2" do
    @tag verifies: "themes-builtins-values"
    test "replace fields over the default or any theme" do
      theme = Theme.new!(font_family: "Inter, sans-serif", axis: ~RGB"#123456")
      assert theme.name == "default"
      assert theme.font_family == "Inter, sans-serif"
      assert theme.series == Theme.default().series
      assert Theme.merge!(Theme.dark(), name: :night).name == "night"
      assert Theme.merge!(Theme.dark(), name: :night).background === ~RGB"#1b1e24"
    end

    @tag verifies: "themes-builtins-values"
    test "an unknown field and an empty series are faults, every one at once, and new!/1 raises there" do
      assert Theme.new(accent: ~RGB"#fff") == {:error, [{[:accent], :unknown_key}]}
      assert Theme.new(series: []) == {:error, [{[:series], {:type, :colors}}]}

      assert Theme.new(accent: ~RGB"#fff", series: [], font_size: 0) ==
               {:error,
                [
                  {[:accent], :unknown_key},
                  {[:font_size], {:type, :pos_number}},
                  {[:series], {:type, :colors}}
                ]}

      assert Theme.new("dark") == {:error, [{[], {:type, :keyword}}]}
      assert Theme.merge(Theme.dark(), [:x]) == {:error, [{[], {:type, :keyword}}]}

      assert_raise ArgumentError, ~r/the theme can't be built:\n  accent: is not a key/, fn ->
        Theme.new!(accent: ~RGB"#fff")
      end

      assert_raise ArgumentError, ~r/the theme "house" can't be built:\n  series: must be/, fn ->
        Theme.merge!(Theme.default(), name: :house, series: [])
      end
    end

    @tag verifies: "themes-colors-terms"
    test "text that spells no color is told so, and offered no ~RGB of itself" do
      assert {:error, [{[:colors, "brand"], {:contract, message}}]} =
               Theme.new(colors: %{brand: "nope"})

      assert message =~ ~s("nope" is text, and a string is never a color, nor does it spell one)
      refute message =~ ~s(~RGB"nope")

      # Text that does spell a color is still pointed at the two edges that read it.
      assert {:error, [{[:colors, "brand"], {:contract, spelled}}]} =
               Theme.new(colors: %{brand: "steelblue"})

      assert spelled =~ ~s(read it with Macaw.Layers.Color.parse!/1, or write ~RGB"steelblue")
    end

    @tag verifies: "themes-colors-terms"
    test "a string is never a color: text in a color field is a fault, naming parse/1 and ~RGB" do
      assert Theme.new(axis: "#555") == {:error, [{[:axis], {:type, :color}}]}

      assert Theme.format({[:axis], {:type, :color}}) ==
               ~s|axis: must be a literal color, and text never is one: read it with | <>
                 ~s|Macaw.Layers.Color.parse/1, or write ~RGB"..."|

      for {fields, path} <- [
            {[series: [~RGB"#111", "#222"]], [:series, 1]},
            {[text: "currentColor"], [:text]},
            {[background: "white"], [:background]}
          ],
          do: assert(Theme.new(fields) == {:error, [{path, {:type, :color}}]})

      # Text in an entry, a pinned step, a ramp anchor or a paint is its contract's fault,
      # naming the edges that read text.
      for {fields, path} <- [
            {[colors: %{brand: "#123456"}], [:colors, "brand"]},
            {[colors: %{brand: %{500 => "#d62728"}}], [:colors, "brand"]},
            {[ramps: %{thermal: ["#0e68ad", ~RGB"#e8e8e8", ~RGB"#c02e31"]}], [:ramps, "thermal"]},
            {[styles: %{grid: %{stroke: %{type: :solid, color: "#d0d0d0"}}}], [:styles, "grid"]}
          ] do
        assert {:error, [{^path, {:contract, message}}]} = Theme.new(fields)
        assert message =~ ~r/is text, and a string is never a color.*parse!\/1.*~RGB/
      end

      # A struct of the shape but not canonical is no literal either.
      assert Theme.new(axis: %Color{r: 85, g: 85, b: 85, opacity: 1}) ==
               {:error, [{[:axis], {:type, :color}}]}
    end
  end

  describe "ink/2: the contrast ink (spec/04 §3.2)" do
    defp ratio(a, b), do: Color.contrast(a, b)

    @tag verifies: "themes-ink-aa"
    test "dark ink on a light fill and light ink on a dark fill, on both themes" do
      for theme <- [Theme.default(), Theme.dark()] do
        {dark, light} =
          if theme.name == "dark",
            do: {theme.background, theme.text},
            else: {theme.text, theme.background}

        assert inked(theme, ~RGB"#fff2b0") === dark
        assert inked(theme, ~RGB"#1a2a5a") === light
      end
    end

    @tag verifies: "themes-ink-aa"
    test "nothing under the text is the theme's background, whose ink is its text" do
      assert inked(Theme.default(), nil) === ~RGB"#333333"
      assert inked(Theme.dark(), nil) === ~RGB"#e6e6e6"
      assert inked(Theme.default(), Color.parse("#000000")) === ~RGB"#ffffff"
    end

    @tag verifies: "themes-ink-aa"
    test "text under the ink is no color: it is a fault naming the edges that read it" do
      for under <- ["not a color", "#000000"],
          do: assert(Theme.ink(Theme.default(), under) == {:error, [{[:under], :color_text}]})

      assert Theme.ink(Theme.default(), %Color{r: 1, g: 2, b: 3, opacity: 1}) ==
               {:error, [{[:under], {:type, :color}}]}

      assert Theme.format({[:under], :color_text}) =~ "parse/1"
    end

    @tag verifies: "themes-ink-aa"
    test "black or white when neither slot reaches 4.5:1, and the ink always does" do
      # A mid gray fails both #333333 and white; black holds 4.6:1 against it.
      assert inked(Theme.default(), ~RGB"#777777") === ~RGB"#000000"

      for r <- 0..255//15, g <- 0..255//15, b <- 0..255//15 do
        under = Color.rgb(r, g, b)

        for theme <- [Theme.default(), Theme.dark()] do
          ink = inked(theme, under)

          assert ratio(ink, under) >= 4.5,
                 "#{Color.to_css(ink)} on #{Color.to_css(under)}: #{ratio(ink, under)}"
        end
      end
    end

    @tag verifies: "themes-ink-aa"
    test "text wins a tie, and a slot that holds no literal color is skipped" do
      same = Theme.new!(text: ~RGB"#ffffff", background: ~RGB"#ffffff")
      assert inked(same, ~RGB"#000000") === ~RGB"#ffffff"

      # A struct written by hand, the escape hatch, may hold text; new/1 refuses it.
      odd = %{Theme.default() | text: "currentColor"}
      assert inked(odd, ~RGB"#1a2a5a") === ~RGB"#ffffff"
    end
  end

  # The value of a theme query that answers {:ok, value} (#36).
  defp css_name(name) do
    {:ok, property} = Theme.css_name(name)
    property
  end

  defp inked(theme, under) do
    {:ok, ink} = Theme.ink(theme, under)
    ink
  end

  defp slot_of(theme, i) do
    {:ok, slot} = Theme.series_slot(theme, i)
    slot
  end

  defp theme_resolved(theme, slot, mode) do
    {:ok, resolved} = Theme.resolve(theme, slot, mode)
    resolved
  end
end
