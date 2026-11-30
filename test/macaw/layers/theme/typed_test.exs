defmodule Macaw.Layers.Theme.TypedTest do
  @moduledoc """
  The typed colors of spec/04 §1.3: the values the helpers build, OKLab and OKLCH
  against published references, and every transform against values this test computes on
  its own — through CSS Color 4's XYZ route, not the library's direct LMS matrices — so a
  shared mistake cannot hide in both.
  """
  use ExUnit.Case, async: true

  import Macaw.Layers.Color,
    only: [
      sigil_RGB: 2,
      color: 1,
      ramp: 2,
      intensity: 2,
      blend: 1,
      alpha: 2,
      lighten: 2,
      darken: 2,
      saturate: 2,
      contrast: 1,
      shade: 2
    ]

  alias Macaw.Layers.{Color, Theme}

  # -- an independent OKLab, by CSS Color 4's sample code -------------------------------

  @rgb_xyz [
    [0.41239079926595934, 0.357584339383878, 0.1804807884018343],
    [0.21263900587151027, 0.715168678767756, 0.07219231536073371],
    [0.01933081871559182, 0.11919477979462598, 0.9505321522496607]
  ]
  @xyz_lms [
    [0.8190224379967030, 0.3619062600528904, -0.1288737815209879],
    [0.0329836539323885, 0.9292868615863434, 0.0361446663506424],
    [0.0481771893596242, 0.2642395317527308, 0.6335478284694309]
  ]
  @lms_oklab [
    [0.2104542683093140, 0.7936177747023054, -0.0040720430116193],
    [1.9779985324311684, -2.4285922420485799, 0.4505937096174110],
    [0.0259040424655478, 0.7827717124575296, -0.8086757549230774]
  ]
  @oklab_lms [
    [1.0, 0.3963377773761749, 0.2158037573099136],
    [1.0, -0.1055613458156586, -0.0638541728258133],
    [1.0, -0.0894841775298119, -1.2914855480194092]
  ]
  @lms_xyz [
    [1.2268798758459243, -0.5578149944602171, 0.2813910456659647],
    [-0.0405757452148008, 1.1122868032803170, -0.0717110580655164],
    [-0.0763729366746601, -0.4214933324022432, 1.5869240198367816]
  ]
  @xyz_rgb [
    [3.2409699419045226, -1.537383177570094, -0.4986107602930034],
    [-0.9692436362808796, 1.8759675015077202, 0.04155505740717559],
    [0.05563007969699366, -0.20397695888897652, 1.0569715142428786]
  ]

  defp mul(m, v),
    do:
      Enum.map(m, fn row ->
        row |> Enum.zip(v) |> Enum.map(fn {a, b} -> a * b end) |> Enum.sum()
      end)

  defp lin(c) when c <= 0.04045, do: c / 12.92
  defp lin(c), do: :math.pow((c + 0.055) / 1.055, 2.4)
  defp enc(c) when c <= 0.0031308, do: 12.92 * c
  defp enc(c), do: 1.055 * :math.pow(c, 1 / 2.4) - 0.055

  defp ref_oklab(%Color{r: r, g: g, b: b}) do
    [r, g, b]
    |> Enum.map(&lin(&1 / 255))
    |> then(&mul(@rgb_xyz, &1))
    |> then(&mul(@xyz_lms, &1))
    |> Enum.map(&:math.pow(&1, 1 / 3))
    |> then(&mul(@lms_oklab, &1))
  end

  # OKLab to sRGB channels in 0..255, asserting the color is in the gamut: a reference
  # value is only compared where no gamut mapping stands between the two.
  defp ref_rgb(lab) do
    rgb =
      @oklab_lms
      |> mul(lab)
      |> Enum.map(&(&1 * &1 * &1))
      |> then(&mul(@lms_xyz, &1))
      |> then(&mul(@xyz_rgb, &1))

    assert Enum.all?(rgb, &(&1 >= -1.0e-4 and &1 <= 1.0001)),
           "the reference color #{inspect(rgb)} is outside sRGB; choose another"

    Enum.map(rgb, &(enc(max(&1, 0.0)) * 255))
  end

  defp to_lch([l, a, b]) do
    h = :math.atan2(b, a) * 180 / :math.pi()
    [l, :math.sqrt(a * a + b * b), if(h < 0, do: h + 360, else: h)]
  end

  defp from_lch([l, c, h]) do
    rad = h * :math.pi() / 180
    [l, c * :math.cos(rad), c * :math.sin(rad)]
  end

  # A literal as `{r, g, b, alpha}`, each channel 0..255.
  defp channels(%Color{r: r, g: g, b: b, opacity: a}), do: {r, g, b, a}

  defp assert_rgb(literal, expected, alpha \\ 1.0) do
    {r, g, b, a} = channels(literal)
    css = Color.to_css(literal)

    for {got, want} <- Enum.zip([r, g, b], expected) do
      assert abs(got - want) <= 1,
             "#{css}: channel #{got}, expected #{Float.round(want * 1.0, 2)}"
    end

    assert abs(a - alpha) <= 1 / 255 + 1.0e-9, "#{css}: alpha #{a}, expected #{alpha}"
  end

  defp literal(value) do
    {:ok, literal} = Color.resolve(value, Theme.default(), :literal)
    literal
  end

  # -- the values ------------------------------------------------------------------------

  describe "the helpers build data" do
    @tag verifies: "color-typed-transforms"
    test "every helper takes the color first and pipes" do
      assert color(:blue) |> intensity(0.65) == {:ok, {:intensity, {:color, "blue"}, 0.65}}
      assert ramp(:status, 1) == {:ok, {:ramp, "status", 1}}

      assert [color(:blue) |> intensity(0.65), color(:red)] |> blend() |> alpha(0.5) ==
               {:ok,
                {:alpha, {:blend, [{:intensity, {:color, "blue"}, 0.65}, {:color, "red"}]}, 0.5}}

      assert ~RGB"#ff0000" |> lighten(0.1) |> darken(0.2) |> saturate(0.3) |> contrast() ==
               {:ok,
                {:contrast, {:saturate, {:darken, {:lighten, ~RGB"#ff0000", 0.1}, 0.2}, 0.3}}}
    end

    @tag verifies: "color-typed-transforms"
    test "a bare atom is refused as an operand, with the spelling to use, as a value" do
      assert intensity(:red, 0.5) == {:error, [{[:color], :style_atom}]}
      assert blend([color(:red), :bad]) == {:error, [{[1], :style_atom}]}
      assert contrast(:text) == {:error, [{[:color], :style_atom}]}

      assert Macaw.Base.Fault.format({[:color], :style_atom}, words: &Macaw.Layers.Words.words/1) =~
               "write color(name)"
    end

    @tag verifies: "color-typed-transforms"
    test "every number is in 0..1, and a name is an atom or a string, each a fault at its argument" do
      for bad <- [-0.1, 1.5, :half, nil] do
        assert alpha(color(:red), bad) == {:error, [{[:t], {:type, :unit}}]}
      end

      assert color(nil) == {:error, [{[:name], {:type, :color_name}}]}
      assert color(3) == {:error, [{[:name], {:type, :color_name}}]}
      assert ramp(:thermal, 2) == {:error, [{[:t], {:type, :unit}}]}
      assert ramp("", 2) == {:error, [{[:name], {:type, :color_name}}, {[:t], {:type, :unit}}]}
      assert blend([]) == {:error, [{[], {:type, :colors}}]}
      assert shade(color(:red), 1001) == {:error, [{[:n], {:type, :step}}]}

      # An operand's faults come back under its argument's path, through every pipe.
      assert color(3) |> alpha(2) ==
               {:error, [{[:color, :name], {:type, :color_name}}, {[:t], {:type, :unit}}]}

      assert [color(:red), color(3) |> lighten(0.1)] |> blend() |> contrast() ==
               {:error, [{[:color, 1, :color, :name], {:type, :color_name}}]}

      for reason <- [
            {:type, :unit},
            {:type, :color_name},
            {:type, :colors},
            {:type, :step},
            {:type, :color_value}
          ],
          do:
            refute(
              Macaw.Base.Fault.format({[:t], reason}, words: &Macaw.Layers.Words.words/1) =~
                "{:type"
            )
    end

    @tag verifies: "color-typed-transforms"
    test "saturate/2 keeps its released meaning on a %Macaw.Layers.Color{}" do
      c = Color.rgb(200, 100, 100)
      %{h: h, s: s, l: l} = Color.to_hsl(c)
      assert Color.saturate(c, 1.2) == Color.hsl(h, s * 1.2, l)
      assert Color.saturate(c) == Color.hsl(h, s * 1.2, l)
      assert Color.desaturate(c) == Color.hsl(h, s * 0.8, l)
    end

    @tag verifies: "color-typed-transforms"
    test "value?/1 reads every operand" do
      {:ok, blended} = blend([intensity(~RGB"#000", 0.2), ramp(:thermal, 0.5)])
      assert Color.value?(blended)
      assert Color.value?({:series, 3})
      refute Color.value?({:alpha, :red, 0.5})
      refute Color.value?({:blend, []})
      refute Color.value?({:lighten, color(:red), 2})
      refute Color.value?(:none)
    end

    @tag verifies: "color-typed-transforms"
    test "a string is never a color: value?/1 refuses one, and so does every helper" do
      for text <- ["good", "#fff", "#3b6fa8", "steelblue", ""] do
        refute Color.value?(text)
        refute Color.value?({:alpha, text, 0.5})
        refute Color.value?({:blend, [color(:red), text]})

        assert alpha(text, 0.5) == {:error, [{[:color], :color_text}]}
      end

      # A literal is the canonical struct: one written by hand with integer fields is not.
      assert Color.value?(~RGB"#3b6fa8")
      refute Color.value?(%Color{r: 59, g: 111, b: 168, opacity: 1})
      refute Color.value?({:contrast, %Color{r: 59, g: 111, b: 168, opacity: 1}})
    end
  end

  # -- OKLab and OKLCH --------------------------------------------------------------------

  describe "OKLab and OKLCH" do
    # Published values for the sRGB primaries (CSS Color 4, Ottosson 2020).
    @primaries [
      {~RGB"#ff0000", {0.62796, 0.22486, 0.12585}, {0.25768, 29.2339}},
      {~RGB"#00ff00", {0.86644, -0.23389, 0.1795}, {0.29483, 142.4953}},
      {~RGB"#0000ff", {0.45201, -0.03246, -0.31153}, {0.31321, 264.052}}
    ]

    @tag verifies: "color-typed-transforms"
    test "the primaries convert to their published values" do
      for {primary, {l, a, b}, {c, h}} <- @primaries do
        lab = Color.to_oklab(primary)
        lch = Color.to_oklch(primary)
        assert_in_delta lab.l, l, 1.0e-4
        assert_in_delta lab.a, a, 1.0e-4
        assert_in_delta lab.b, b, 1.0e-4
        assert_in_delta lch.c, c, 1.0e-4
        assert_in_delta lch.h, h, 1.0e-2
      end
    end

    @tag verifies: "color-typed-transforms"
    test "white is L 1 and a gray has no chroma" do
      assert_in_delta Color.to_oklab(~RGB"#ffffff").l, 1.0, 1.0e-6
      assert_in_delta Color.to_oklch(~RGB"#808080").c, 0.0, 1.0e-6
    end

    @tag verifies: "color-typed-transforms"
    test "the library's matrices agree with CSS Color 4's XYZ route" do
      for hex <- [
            ~RGB"#3b6fa8",
            ~RGB"#d9730d",
            ~RGB"#c8373b",
            ~RGB"#2f8f86",
            ~RGB"#e9f2fc",
            ~RGB"#1b1e24",
            ~RGB"#bd7407"
          ] do
        %{l: l, a: a, b: b} = Color.to_oklab(hex)
        [rl, ra, rb] = ref_oklab(hex)
        assert_in_delta l, rl, 1.0e-6
        assert_in_delta a, ra, 1.0e-6
        assert_in_delta b, rb, 1.0e-6
      end
    end

    @tag verifies: "color-typed-transforms"
    test "oklab/4 and oklch/4 are the inverses, within a channel's rounding" do
      for hex <- [~RGB"#3b6fa8", ~RGB"#d9730d", ~RGB"#c8373b", ~RGB"#000000", ~RGB"#ffffff"] do
        %{l: l, a: a, b: b} = Color.to_oklab(hex)
        assert Color.to_hex(Color.oklab(l, a, b)) == Color.to_hex(hex)
        %{l: l, c: c, h: h} = Color.to_oklch(hex)
        assert Color.to_hex(Color.oklch(l, c, h)) == Color.to_hex(hex)
      end
    end
  end

  # -- the transforms ---------------------------------------------------------------------

  describe "intensity and blend, by CSS color-mix's rules" do
    @tag verifies: "color-typed-transforms"
    test "intensity on its own is the color at that fraction of its alpha" do
      assert literal(intensity(~RGB"#ff0000", 0.5)) === ~RGB"#ff000080"
      assert literal(intensity(alpha(~RGB"#3b6fa8", 0.5), 0.5)) === ~RGB"#3b6fa840"
      assert literal(intensity(~RGB"#3b6fa8", 1)) === ~RGB"#3b6fa8"
    end

    @tag verifies: "color-typed-transforms"
    test "two colors at full weight mix evenly in OKLab" do
      expected = ref_mix([{~RGB"#3b6fa8", 0.5}, {~RGB"#d9730d", 0.5}])
      assert_rgb(literal(blend([~RGB"#3b6fa8", ~RGB"#d9730d"])), expected)
    end

    @tag verifies: "color-typed-transforms"
    test "intensities are the weights, and a sum below 1 leaves the rest transparent" do
      value = blend([intensity(~RGB"#3b6fa8", 0.3), intensity(~RGB"#d9730d", 0.2)])
      expected = ref_mix([{~RGB"#3b6fa8", 0.6}, {~RGB"#d9730d", 0.4}])
      assert_rgb(literal(value), expected, 0.5)
    end

    @tag verifies: "color-typed-transforms"
    test "weights summing above 1 are scaled to sum to 1, and stay opaque" do
      value = blend([intensity(~RGB"#3b6fa8", 0.9), intensity(~RGB"#d9730d", 0.6)])
      expected = ref_mix([{~RGB"#3b6fa8", 0.6}, {~RGB"#d9730d", 0.4}])
      assert_rgb(literal(value), expected)
    end

    @tag verifies: "color-typed-transforms"
    test "a color without intensity counts as 1" do
      value = blend([~RGB"#3b6fa8", intensity(~RGB"#d9730d", 0.5), intensity(~RGB"#2f8f86", 0.5)])
      expected = ref_mix([{~RGB"#3b6fa8", 0.5}, {~RGB"#d9730d", 0.25}, {~RGB"#2f8f86", 0.25}])
      assert_rgb(literal(value), expected)
    end

    @tag verifies: "color-typed-transforms"
    test "alpha is premultiplied: a transparent color adds weight but no hue" do
      assert_rgb(literal(blend([alpha(~RGB"#ff0000", 0), ~RGB"#0000ff"])), [0, 0, 255], 0.5)
    end

    @tag verifies: "color-typed-transforms"
    test "a blend of nothing is transparent, and of one color is that color" do
      assert channels(literal(blend([intensity(~RGB"#ff0000", 0)]))) |> elem(3) == 0.0
      assert literal(blend([~RGB"#3b6fa8"])) === ~RGB"#3b6fa8"
    end

    @tag verifies: "color-typed-transforms"
    test "names resolve through the theme before they mix" do
      theme = Theme.dark()
      by_name = Color.resolve(blend([color(:text), color(:background)]), theme, :literal)
      by_literal = Color.resolve(blend([theme.text, theme.background]), theme, :literal)
      assert by_name == by_literal
    end
  end

  describe "alpha, lighten, darken and saturate in OKLCH" do
    @tag verifies: "color-typed-transforms"
    test "alpha sets the opacity, whatever it was" do
      assert literal(alpha(~RGB"#3b6fa8", 0.25)) === ~RGB"#3b6fa840"
      assert literal(alpha(intensity(~RGB"#3b6fa8", 0.5), 0.8)) === ~RGB"#3b6fa8cc"
      assert literal(alpha(alpha(~RGB"#3b6fa8", 0.1), 1)) === ~RGB"#3b6fa8"
    end

    @tag verifies: "color-typed-transforms"
    test "lighten moves L toward 1 and darken toward 0, hue and chroma kept" do
      [l, c, h] = to_lch(ref_oklab(~RGB"#3b6fa8"))

      assert_rgb(
        literal(lighten(~RGB"#3b6fa8", 0.2)),
        ref_rgb(from_lch([l + (1 - l) * 0.2, c, h]))
      )

      assert_rgb(literal(darken(~RGB"#3b6fa8", 0.3)), ref_rgb(from_lch([l * 0.7, c, h])))
    end

    @tag verifies: "color-typed-transforms"
    test "saturate moves chroma toward 0.4, CSS's 100%" do
      [l, c, h] = to_lch(ref_oklab(~RGB"#8a6a4f"))

      assert_rgb(
        # saturate/2 of a literal keeps its §1.2 meaning; the transform is the tuple.
        literal({:saturate, ~RGB"#8a6a4f", 0.1}),
        ref_rgb(from_lch([l, c + (0.4 - c) * 0.1, h]))
      )
    end

    @tag verifies: "color-typed-transforms"
    test "the ends: lighten and darken by 1 are white and black" do
      assert literal(lighten(~RGB"#3b6fa8", 1)) === ~RGB"#ffffff"
      assert literal(darken(~RGB"#3b6fa8", 1)) === ~RGB"#000000"
    end

    @tag verifies: "color-typed-transforms"
    test "a result outside sRGB is gamut-mapped by chroma, keeping lightness and hue" do
      mapped = literal({:saturate, ~RGB"#3b6fa8", 1})
      before = Color.to_oklch(~RGB"#3b6fa8")
      after_ = Color.to_oklch(mapped)
      assert_in_delta after_.l, before.l, 0.02
      # Clipping the last step moves hue a little; within a few degrees it is the same hue.
      assert_in_delta after_.h, before.h, 6
      assert after_.c > before.c
    end
  end

  describe "contrast" do
    @tag verifies: "color-typed-transforms"
    test "the theme's ink over the color, as Macaw.Layers.Theme.ink/2 chooses it" do
      theme = Theme.default()
      assert literal(contrast(~RGB"#3b6fa8")) == inked(theme, ~RGB"#3b6fa8")
      assert literal(contrast(color(:axis))) == inked(theme, ~RGB"#666666")
      assert literal(contrast(~RGB"#ffd098")) === ~RGB"#333333"
    end

    @tag verifies: "color-typed-transforms"
    test "a translucent color is read over the background" do
      assert literal(contrast(~RGB"#000000")) === ~RGB"#ffffff"
      assert literal(contrast(intensity(~RGB"#000000", 0.05))) === ~RGB"#333333"
    end

    @tag verifies: "color-typed-transforms"
    test "it is a literal in both modes" do
      assert Color.resolve(contrast(~RGB"#000000"), Theme.default(), :css) == {:ok, "#ffffff"}
    end
  end

  describe "resolution of names" do
    @tag verifies: "color-css-agrees"
    test "a name resolves exactly as the theme's slot does, in both modes" do
      for theme <- [Theme.default(), Theme.dark()],
          slot <- Theme.color_slots(theme),
          mode <- [:css, :literal] do
        assert Color.resolve(color(slot), theme, mode) == {:ok, theme_resolved(theme, slot, mode)}
      end
    end

    @tag verifies: "color-css-agrees"
    test "a series and a ramp position resolve as the theme's, a literal as itself" do
      theme = Theme.default()

      assert Color.resolve({:series, 12}, theme, :css) ==
               {:ok, theme_resolved(theme, {:series, 12}, :css)}

      assert Color.resolve(ramp(:status, 1), theme, :css) == {:ok, "var(--mw-bad, #c23238)"}
      assert {:ok, same} = Color.resolve(~RGB"#3b6fa8", theme, :literal)
      assert same === ~RGB"#3b6fa8"
      assert Color.resolve(~RGB"#3b6fa880", theme, :css) == {:ok, "#3b6fa880"}

      assert Color.resolve(Color.rgb(59.5, 111, 168), theme, :css) ==
               {:ok, "rgb(59.5 111.0 168.0 / 1.0)"}

      # Text is no color value, in either mode, and neither is a mode that isn't one.
      for mode <- [:css, :literal] do
        assert Color.resolve("currentColor", theme, mode) == {:error, [{[], :color_text}]}

        assert Color.resolve({:alpha, 3, 0.5}, theme, mode) ==
                 {:error, [{[], {:type, :color_value}}]}
      end

      assert Color.resolve(~RGB"#3b6fa8", theme, :svg) ==
               {:error, [{[:mode], {:enum, [:literal, :css]}}]}
    end

    @tag verifies: "color-typed-transforms"
    test "an operand that is no color a transform can compute is a fault, never a raise" do
      assert alpha("currentColor", 0.5) == {:error, [{[:color], :color_text}]}

      # A theme written by hand, the escape hatch, may hold text where a color belongs.
      odd = %{Theme.default() | text: "currentColor"}

      assert Color.resolve(alpha(color(:text), 0.5), odd, :literal) ==
               {:error, [{[], {:unresolved_color, "text"}}]}
    end
  end

  # The mix of CSS color-mix for opaque colors at normalized weights, in sRGB 0..255.
  defp ref_mix(weighted) do
    weighted
    |> Enum.map(fn {hex, w} -> Enum.map(ref_oklab(hex), &(&1 * w)) end)
    |> Enum.zip_with(&Enum.sum/1)
    |> ref_rgb()
  end

  # The value of a theme query that answers {:ok, value} (#36).
  defp inked(theme, under) do
    {:ok, ink} = Theme.ink(theme, under)
    ink
  end

  defp theme_resolved(theme, slot, mode) do
    {:ok, resolved} = Theme.resolve(theme, slot, mode)
    resolved
  end
end
