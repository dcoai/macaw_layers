defmodule Macaw.Layers.Theme.RulesTest do
  # What visualize's themes did not have: extensions (spec/04 §3.4), the color profile and
  # data colors (§4), the contrast floors as faults (§2.6), and precedence (§3.3).
  use ExUnit.Case, async: true

  import Macaw.Layers.Color,
    only: [sigil_RGB: 2, color: 1, intensity: 2, blend: 1, alpha: 2, lighten: 2]

  alias Macaw.Layers.{Color, Fragment, Theme, Use}
  alias Macaw.Layers.Test.Design
  alias Macaw.Layers.Theme.Document

  defmodule Marks do
    @moduledoc false
    @behaviour Macaw.Layers.Theme.Extension
    def name, do: "marks"

    def styles,
      do: %{
        lane: {:furniture, %{stroke: %{type: :solid, color: {:color, :lane}}}},
        flash: {:state, %{opacity: 0.6}},
        wide: {:modifier, %{stroke: %{width: 4}}}
      }

    def colors, do: %{lane: ~RGB"#8a8f99"}
  end

  defmodule Dup do
    @moduledoc false
    @behaviour Macaw.Layers.Theme.Extension
    def name, do: "dup"
    def styles, do: %{lane: {:modifier, %{opacity: 0.5}}}
    def colors, do: %{}
  end

  defmodule Library do
    @moduledoc false
    @behaviour Macaw.Layers.Theme.Extension
    def name, do: "library"
    def styles, do: %{hover: {:state, %{opacity: 0.5}}}
    def colors, do: %{}
  end

  defmodule Hued do
    @moduledoc false
    @behaviour Macaw.Layers.Theme.Extension
    def name, do: "hued"
    def styles, do: %{glow: {:state, %{stroke: %{type: :solid, color: {:color, :text}}}}}
    def colors, do: %{}
  end

  defmodule Lump do
    @moduledoc false
    @behaviour Macaw.Layers.Theme.Extension
    def name, do: "lump"
    def styles, do: %{heavy: {:modifier, %{stroke: %{width: 4}, opacity: 0.5}}}
    def colors, do: %{}
  end

  defmodule Texted do
    @moduledoc false
    @behaviour Macaw.Layers.Theme.Extension
    def name, do: "texted"
    def styles, do: %{}
    def colors, do: %{lane: "#8a8f99"}
  end

  defmodule Strayed do
    @moduledoc false
    @behaviour Macaw.Layers.Theme.Extension
    def name, do: "strayed"
    def styles, do: %{lost: {:mark, %{opacity: 0.5}}}
    def colors, do: %{}
  end

  describe "extensions (spec/04 §3.4)" do
    @tag verifies: "themes-extensions-registered"
    test "a registered extension's names join the palette and the table, after the library's, with their defaults" do
      theme = Theme.new!(extensions: [Marks])

      # An extension's names are strings in the theme, as the library's are (spec/04 §2.1).
      assert Enum.take(Theme.style_names(theme), -3) == ["flash", "lane", "wide"]
      assert styled(theme, :lane) == %{stroke: %{type: :solid, color: {:color, "lane"}}}
      assert styled(theme, "flash") == %{opacity: 0.6}
      assert Theme.color_name?(theme, :lane) and Theme.color_name?(theme, "lane")
      assert "lane" in Theme.color_names(theme)
      assert theme_resolved(theme, :lane, :css) == "var(--mw-lane, #8a8f99)"
      assert resolved(color(:lane), theme, :literal) === ~RGB"#8a8f99"

      refute Theme.color_name?(Theme.default(), :lane)

      assert Theme.style(Theme.default(), :lane) == {:error, [{[], {:unknown_style, "lane"}}]}
    end

    @tag verifies: "themes-extensions-registered"
    test "a theme's own entry and color beat an extension's defaults, and travel through the document" do
      theme =
        Theme.new!(
          name: :house,
          extensions: [Marks],
          styles: %{lane: %{stroke: %{type: :solid, color: {:color, :axis}, width: 2}}},
          colors: %{lane: ~RGB"#111111"}
        )

      assert styled(theme, :lane) == %{
               stroke: %{type: :solid, color: {:color, "axis"}, width: 2}
             }

      assert theme_resolved(theme, :lane, :literal) === ~RGB"#111111"

      assert Document.from_map(Document.to_map(theme), extensions: [Marks]) == {:ok, theme}
      {:ok, json} = Document.to_json(theme)
      assert Document.from_json(json, extensions: [Marks]) == {:ok, theme}

      # Without the extension registered, its name is no palette name.
      assert {:error, [{[:theme, :styles, "lane"], {:contract, message}}]} =
               Document.from_map(Document.to_map(theme))

      assert message =~ "is not a name of the palette"
    end

    @tag verifies: "themes-extensions-registered"
    test "an unregistered name is a fault naming it: a palette name, and a color an entry paints with" do
      assert contract([styles: %{lane: %{opacity: 0.5}}], [:styles, "lane"]) =~
               "is not a name of the palette"

      assert contract(
               [styles: %{hover: %{stroke: %{type: :solid, color: {:color, :lane}, width: 2}}}],
               [:styles, "hover"]
             ) =~ ~s(names "lane", not a color of the theme's color table)
    end

    @tag verifies: "themes-extensions-registered"
    test "an extension's color is a color term: text is a fault at the extension's color" do
      assert Theme.new(extensions: [Texted]) ==
               {:error, [{[:extensions, 0, :colors, "lane"], :color_text}]}

      assert Theme.format({[:extensions, 0, :colors, "lane"], :color_text}) =~
               "extensions[0].colors.lane: is text, and a string is never a color"
    end

    @tag verifies: "themes-extensions-registered"
    test "an extension's names are held to their group's contracts, its defaults included" do
      assert contract([extensions: [Hued]], [:styles, "glow"]) =~
               "a state style must read without hue"

      assert contract([extensions: [Lump]], [:styles, "heavy"]) =~ "a modifier changes one thing"

      assert contract(
               [extensions: [Marks], styles: %{lane: %{stroke: %{type: :none}}}],
               [:styles, "lane"]
             ) =~ "the grid must resolve a stroke"
    end

    @tag verifies: "themes-extensions-registered"
    test "two extensions adding one name, an extension adding a library name, or another group are faults naming them" do
      assert Theme.new(extensions: [Marks, Dup]) ==
               {:error, [{[:extensions, 1, :styles, "lane"], {:added_by, "marks"}}]}

      assert Theme.new(extensions: [Library]) ==
               {:error, [{[:extensions, 0, :styles, "hover"], :library_name}]}

      assert Theme.new(extensions: [Strayed]) ==
               {:error,
                [{[:extensions, 0, :styles, "lost"], {:enum, [:state, :furniture, :modifier]}}]}

      # A module that is no extension, and extensions that are no list.
      assert Theme.new(extensions: [String, Marks]) ==
               {:error, [{[:extensions, 0], :not_an_extension}]}

      assert Theme.new(extensions: Marks) == {:error, [{[:extensions], {:type, :list}}]}

      for reason <- [{:added_by, "marks"}, :library_name, :not_an_extension],
          do: refute(Theme.format({[:extensions, 0], reason}) =~ "{")
    end
  end

  describe "the profile and data colors (spec/04 §4)" do
    @tag verifies: "themes-profile-colors"
    test "under roles a literal anywhere in a color value is refused, and every typed value passes" do
      for value <- [
            color(:bad),
            color(:bad) |> lighten(0.2),
            {:series, 3},
            {:ramp, :thermal, 0.4},
            blend([color(:red), color(:blue)]),
            {:contrast, :under}
          ],
          do: assert(Theme.check_color(value, :roles) == :ok)

      for value <- [
            ~RGB"#ff0000",
            alpha(~RGB"#3b6fa8", 0.5),
            blend([color(:red), intensity(~RGB"#00ff00", 0.5)]),
            {:contrast, ~RGB"#000000"}
          ],
          # A builder's answer is checked as its value, and refused naming the value.
          do:
            assert(
              Theme.check_color(value, :roles) ==
                {:error, [{[], {:literal_color, with({:ok, v} <- value, do: v)}}]}
            )

      for value <- [
            ~RGB"#ff0000",
            color(:bad),
            blend([color(:red), intensity(~RGB"#00ff00", 0.5)])
          ],
          do: assert(Theme.check_color(value, :open) == :ok)

      assert Theme.check_color(~RGB"#fff", :loose) ==
               {:error, [{[:profile], {:enum, [:roles, :open]}}]}

      # A string is never a color, under either profile: each a fault, never a raise.
      for profile <- [:roles, :open] do
        assert Theme.check_color("#ff0000", profile) == {:error, [{[], :color_text}]}

        assert Theme.check_color({:alpha, "#ff0000", 0.5}, profile) ==
                 {:error, [{[], {:type, :color_value}}]}
      end
    end

    @tag verifies: "themes-profile-colors"
    test "a data color reaching 3:1 against the background is its literal, one under is refused with its ratio" do
      theme = Theme.default()

      assert Theme.data_color(theme, ~RGB"#3b6fa8") == {:ok, ~RGB"#3b6fa8"}
      assert Theme.data_color(theme, color(:bad)) == {:ok, ~RGB"#c23238"}
      assert Theme.data_color(theme, ~RGB"#ffff00") == {:error, {:contrast, 1.07}}
      assert {:error, {:contrast, ratio}} = Theme.data_color(theme, alpha(~RGB"#3b6fa8", 0.2))
      assert ratio < 3

      # On the dark background the yellow reads.
      assert Theme.data_color(Theme.dark(), ~RGB"#ffff00") == {:ok, ~RGB"#ffff00"}
    end

    @tag verifies: "themes-profile-colors"
    test "a data color that does not resolve is unreadable, never raised" do
      for value <- [
            color(:nope),
            "not a color",
            "#12345z",
            "#3b6fa8",
            "steelblue",
            %Color{r: 59, g: 111, b: 168, opacity: 1},
            :bad,
            7,
            {:ramp, :nope, 0.5},
            {:alpha, "nope", 0.5},
            {:alpha, "#3b6fa8", 0.5}
          ],
          do:
            assert(
              Theme.data_color(Theme.default(), value) == {:error, :unreadable},
              inspect(value)
            )
    end
  end

  describe "the floors (spec/04 §2.6)" do
    defp floor(color, background),
      do: Float.floor(Color.contrast(color, background), 2)

    @tag verifies: "themes-floors-builtins"
    test "floors refuses text under 4.5:1, an axis or series color under 3:1, a grid under 1.2:1 and a surface equal to the grid" do
      for theme <- [Theme.default(), Theme.dark(), Theme.color_safe(), Theme.print()],
          do: assert(Theme.floors(theme) == :ok)

      faint =
        Theme.new!(
          text: ~RGB"#999999",
          axis: ~RGB"#bbbbbb",
          series: [~RGB"#3b6fa8", ~RGB"#ffdd88"],
          grid: ~RGB"#f8f8f8",
          surface: ~RGB"#f8f8f8"
        )

      assert Theme.floors(faint) ==
               {:error,
                [
                  {"text", {:contrast, floor(~RGB"#999999", ~RGB"#ffffff"), 4.5}},
                  {"axis", {:contrast, floor(~RGB"#bbbbbb", ~RGB"#ffffff"), 3.0}},
                  {"series_2", {:contrast, floor(~RGB"#ffdd88", ~RGB"#ffffff"), 3.0}},
                  {"grid", {:contrast, floor(~RGB"#f8f8f8", ~RGB"#ffffff"), 1.2}},
                  {"surface", {:equal, "grid"}}
                ]}
    end
  end

  describe "the vocabularies (spec/04 §1.3, §2.3)" do
    @tag verifies: "themes-ramps-contracts"
    test "the four ramps and the five roles are the library's, in order" do
      assert Theme.ramp_names() == ["status", "thermal", "diverging", "sequential"]
      assert Theme.role_names() == ["good", "warning", "bad", "info", "neutral"]
    end

    @tag verifies: "color-typed-transforms"
    test "contrast with no color is the ink over what is under, resolved against the theme's background" do
      assert Color.contrast() == {:ok, {:contrast, :under}}
      assert resolved(Color.contrast(), Theme.default(), :css) == "#333333"
      assert resolved(Color.contrast(), Theme.dark(), :literal) === ~RGB"#e6e6e6"
    end
  end

  describe "the series cap (spec/04 §2.1, §5)" do
    @tag verifies: "themes-slots-order"
    test "a theme holds at most 64 series colors, each slot the library's name" do
      colors =
        for k <- 1..64,
            do: Color.parse!("#" <> String.pad_leading(Integer.to_string(k * 3, 16), 6, "0"))

      theme = Theme.build(Theme.default(), series: colors)
      assert length(Theme.slots(theme)) == 64 + 14

      assert slot_of(theme, 64) == "series_64" and
               slot_of(theme, 65) == "series_1"

      assert Theme.color_slots(theme) ==
               Enum.take(Theme.slots(theme), 64) ++
                 ~w(axis grid text background surface) ++ Theme.role_names()

      assert Theme.new(series: colors ++ [~RGB"#000000"]) ==
               {:error, [{[:series], {:limit, :series, 64, 65}}]}

      assert Theme.format({[:series], {:limit, :series, 64, 65}}) ==
               "series: holds 65 colors; a theme holds at most 64"
    end

    @tag verifies: "themes-document-forms"
    test "a document's series longer than 64 is refused at its path" do
      series = List.duplicate(~RGB"#3b6fa8", 65)

      assert Document.from_map(%{theme: %{series: series}}) ==
               {:error, [{[:theme, :series], {:limit, :series, 64, 65}}]}
    end
  end

  describe "precedence (spec/04 §3.3)" do
    @tag verifies: "themes-precedence-layers"
    test "a theme's entry or color beats the default's, the default's the CSS name's" do
      assert styled(Theme.new!(styles: %{muted: %{opacity: 0.4}}), :muted) == %{opacity: 0.4}
      assert styled(%{Theme.default() | styles: %{}}, :muted) == %{opacity: 0.25}

      assert theme_resolved(Theme.new!(colors: %{red: ~RGB"#aa0000"}), :red, :literal) ===
               ~RGB"#aa0000"

      assert theme_resolved(Theme.default(), :red, :literal) === ~RGB"#c23238"
      # gray is both the default theme's own and a CSS name: the default's wins.
      assert theme_resolved(Theme.default(), :gray, :literal) === ~RGB"#6f7480"
      assert theme_resolved(Theme.default(), :tomato, :literal) === ~RGB"#ff6347"
    end

    @tag verifies: "themes-precedence-layers"
    test "a document's own palette entry beats the theme's, and a page masks a component's theme" do
      theme = Theme.default()
      from_theme = %{styles: %{"muted" => styled(theme, :muted)}}
      document = %{styles: %{"muted" => %{opacity: 0.6}}}

      assert Fragment.stack(Design, from_theme, document) == %{
               styles: %{"muted" => %{opacity: 0.6}}
             }

      component = %{theme: :dark, marks: [%{id: "m"}]}
      page = %{theme: :print}

      assert Fragment.stack(Design, [page, Use.mask(component, [:theme])]) == %{
               theme: :print,
               marks: [%{id: "m"}]
             }

      assert Fragment.stack(Design, [page, component]) == %{theme: :dark, marks: [%{id: "m"}]}
    end

    @tag verifies: "themes-precedence-layers"
    test "a theme document stacked over a built-in is the merged theme" do
      lower = Document.to_map(Theme.default())

      upper = %{
        theme: %{
          name: "house",
          axis: ~RGB"#555555",
          colors: %{"brand" => ~RGB"#123456"},
          styles: %{"muted" => %{opacity: 0.4}}
        }
      }

      expected =
        Theme.merge!(Theme.default(),
          name: :house,
          axis: ~RGB"#555555",
          colors: %{brand: ~RGB"#123456"},
          styles: %{muted: %{opacity: 0.4}}
        )

      assert Document.from_map(Fragment.stack(Document, lower, upper)) == {:ok, expected}
      assert Fragment.kind(Document, Document.fragment(expected)) == :theme
    end
  end

  # A color resolved against a theme, the value of `Color.resolve/3`'s `{:ok, resolved}`.
  defp resolved(value, theme, mode) do
    {:ok, resolved} = Macaw.Layers.Color.resolve(value, theme, mode)
    resolved
  end

  # The contract message new/1 gives at `path`: every contract broken is a fault there.
  defp contract(fields, path) do
    assert {:error, faults} = Theme.new(fields)

    assert [message | _] = for({^path, {:contract, message}} <- faults, do: message),
           inspect(faults)

    message
  end

  # The value of a theme query that answers {:ok, value} (#36).
  defp slot_of(theme, i) do
    {:ok, slot} = Theme.series_slot(theme, i)
    slot
  end

  defp styled(theme, name) do
    {:ok, style} = Theme.style(theme, name)
    style
  end

  defp theme_resolved(theme, slot, mode) do
    {:ok, resolved} = Theme.resolve(theme, slot, mode)
    resolved
  end
end
