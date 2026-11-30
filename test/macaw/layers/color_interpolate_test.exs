defmodule Macaw.Layers.ColorInterpolateTest do
  # Color.interpolate/4 (spec/04 §1.2): every space Color constructs, held to d3-interpolate,
  # to macaw_frame's Macaw.Draw.Interpolate and to CSS Color 4's OKLab mix.
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Macaw.Base.Fault
  alias Macaw.Layers.Color
  alias Macaw.Layers.Test.{CssColor, FrameInterpolate}

  @spaces [:rgb, :hsl, :hsl_long, :lab, :hcl, :hcl_long, :oklab, :oklch]

  defp c(text), do: Color.parse!(text)

  defp fun(a, b, space, opts \\ []) do
    {:ok, fun} = Color.interpolate(a, b, space, opts)
    fun
  end

  defp opaque(color) do
    {r, g, b} = Color.to_rgb(color)
    Color.rgb(r, g, b)
  end

  defp byte_color do
    gen(all(r <- integer(0..255), g <- integer(0..255), b <- integer(0..255)),
      do: Color.rgb(r, g, b)
    )
  end

  defp literal_color do
    gen(
      all(
        r <- float(min: 0.0, max: 255.0),
        g <- float(min: 0.0, max: 255.0),
        b <- float(min: 0.0, max: 255.0),
        o <- float(min: 0.0, max: 1.0)
      ),
      do: Color.rgb(r, g, b, o)
    )
  end

  # d3-interpolate 3.0.2 over d3-color 3.1.1, at t = 0.2, 0.5 and 0.8: each color as d3
  # writes it, `rgb(r, g, b)`, its channels rounded to whole numbers there. The values at
  # steelblue to #f00 are those of d3-interpolate's own tests (rgb, gamma 3, hsl, hslLong,
  # lab, hcl at 0.2); the rest were computed by a line-for-line transcription of the two
  # libraries' bundles that reproduces them.
  @d3 [
    {"steelblue", "#f00", :rgb, [], [{107, 104, 144}, {163, 65, 90}, {218, 26, 36}]},
    {"steelblue", "#f00", :rgb, [gamma: 2.2], [{135, 117, 163}, {191, 95, 131}, {232, 63, 87}]},
    {"steelblue", "#f00", :rgb, [gamma: 3], [{153, 121, 167}, {204, 103, 143}, {237, 76, 105}]},
    {"steelblue", "#f00", :hsl, [], [{56, 61, 195}, {168, 35, 217}, {240, 14, 129}]},
    {"steelblue", "#f00", :hsl_long, [], [{56, 195, 162}, {85, 217, 35}, {240, 170, 14}]},
    {"steelblue", "#f00", :lab, [], [{134, 120, 146}, {189, 100, 97}, {230, 66, 47}]},
    {"steelblue", "#f00", :hcl, [], [{106, 121, 206}, {199, 76, 192}, {255, 0, 103}]},
    {"steelblue", "#f00", :hcl_long, [], [{0, 144, 169}, {0, 150, 56}, {164, 121, 0}]},
    {"steelblue", "brown", :rgb, [], [{89, 112, 152}, {118, 86, 111}, {146, 60, 70}]},
    {"steelblue", "brown", :rgb, [gamma: 3], [{105, 121, 167}, {134, 104, 143}, {154, 79, 107}]},
    {"steelblue", "brown", :hsl, [], [{64, 68, 178}, {141, 55, 173}, {169, 47, 109}]},
    {"steelblue", "brown", :hsl_long, [], [{64, 178, 151}, {87, 173, 55}, {169, 131, 47}]},
    {"steelblue", "brown", :lab, [], [{109, 116, 151}, {139, 93, 108}, {157, 66, 68}]},
    {"steelblue", "brown", :hcl, [], [{101, 114, 182}, {150, 81, 154}, {173, 45, 92}]},
    {"steelblue", "brown", :hcl_long, [], [{0, 133, 150}, {35, 122, 57}, {128, 88, 0}]},
    {"yellow", "navy", :rgb, [gamma: 2.2], [{230, 230, 62}, {186, 186, 93}, {123, 123, 116}]},
    {"yellow", "navy", :hsl, [], [{92, 230, 0}, {0, 192, 96}, {0, 92, 153}]},
    {"yellow", "navy", :lab, [], [{217, 200, 77}, {157, 122, 108}, {89, 49, 123}]},
    {"yellow", "navy", :hcl, [], [{255, 172, 0}, {253, 5, 85}, {145, 0, 127}]},
    {"yellow", "navy", :hcl_long, [], [{18, 230, 75}, {0, 161, 181}, {0, 79, 197}]},
    # A gray's missing hue, and white's and black's missing chroma, take the other's.
    {"white", "steelblue", :rgb, [], [{218, 230, 240}, {163, 193, 218}, {107, 155, 195}]},
    {"white", "steelblue", :lab, [], [{219, 229, 240}, {166, 191, 217}, {111, 154, 195}]},
    {"white", "steelblue", :hcl, [], [{178, 234, 255}, {138, 194, 248}, {97, 155, 207}]},
    {"white", "steelblue", :hcl_long, [], [{178, 234, 255}, {138, 194, 248}, {97, 155, 207}]},
    {"black", "red", :rgb, [gamma: 2.2], [{123, 0, 0}, {186, 0, 0}, {230, 0, 0}]},
    {"black", "red", :lab, [], [{52, 19, 6}, {122, 27, 11}, {200, 23, 7}]},
    {"black", "red", :hcl, [], [{117, 0, 0}, {166, 0, 0}, {219, 0, 0}]},
    {"gray", "purple", :lab, [], [{131, 110, 129}, {132, 80, 129}, {130, 45, 129}]},
    {"gray", "purple", :hcl, [], [{131, 110, 129}, {132, 80, 129}, {130, 45, 129}]}
  ]

  describe "interpolate/4 against d3-interpolate (spec/04 §1.2)" do
    @tag verifies: "color-interpolate-d3"
    test "rgb with and without gamma, hsl, hsl_long, lab, hcl and hcl_long give d3's colors" do
      for {from, to, space, opts, want} <- @d3 do
        fun = fun(c(from), c(to), space, opts)
        got = for t <- [0.2, 0.5, 0.8], do: Color.to_rgb(fun.(t))
        assert got == want, "#{from} → #{to} in #{space} #{inspect(opts)}"
      end
    end

    @tag verifies: "color-interpolate-d3"
    test "opacity is linear in every space, as d3's is" do
      a = Color.rgb(70, 130, 180, 1)
      b = Color.rgb(255, 0, 0, 0.2)

      for space <- @spaces, {t, o} <- [{0.2, 0.84}, {0.5, 0.6}, {0.8, 0.36}] do
        assert_in_delta fun(a, b, space).(t).opacity, o, 1.0e-12
      end

      # d3's rgba(70, 130, 180, 1) to rgba(255, 0, 0, 0.2) at 0.2, the channels as without
      # opacity.
      for {space, rgb} <- [rgb: {107, 104, 144}, lab: {134, 120, 146}, hcl: {106, 121, 206}],
          do: assert(Color.to_rgb(fun(a, b, space).(0.2)) == rgb)
    end
  end

  describe "interpolate/4 against macaw_frame (spec/04 §1.2)" do
    @tag verifies: "color-interpolate-frame"
    property "on opaque 8-bit endpoints, rgb, hsl and hsl_long are Macaw.Draw.Interpolate's" do
      check all(
              a <- byte_color(),
              b <- byte_color(),
              t <- one_of([member_of([0, 1, 0.0, 1.0, 0.5]), float(min: -0.5, max: 1.5)])
            ) do
        {:ok, frame_rgb} = FrameInterpolate.rgb(a, b)
        {:ok, frame_hsl} = FrameInterpolate.hsl(a, b)
        {:ok, frame_long} = FrameInterpolate.hsl_long(a, b)

        # The frame rounds its RGB to 8 bits; the rest it builds through hsl/4, as here.
        assert frame_rgb.(t) === opaque(fun(a, b, :rgb).(t))
        assert frame_hsl.(t) === fun(a, b, :hsl).(t)
        assert frame_long.(t) === fun(a, b, :hsl_long).(t)
      end
    end

    @tag verifies: "color-interpolate-frame"
    test "hsl_long takes the longer arc, where d3's hslLong steps the hue as numbers" do
      # Red (0°) to yellow (60°): the longer arc runs back through 330°, 270°, …, so its
      # middle is 210° (d3's hslLong would pass 30°).
      mid = fun(c("red"), c("yellow"), :hsl_long).(0.5)
      assert_in_delta Color.to_hsl(mid).h, 210, 1.0
      assert_in_delta Color.to_hsl(fun(c("red"), c("yellow"), :hsl).(0.5)).h, 30, 1.0

      # HCL alike: the longer arc from red's hue to yellow's is the shorter one less 360°.
      %{h: h0, c: c0, l: l0} = Color.to_hcl(c("red"))
      %{h: h1, c: c1, l: l1} = Color.to_hcl(c("yellow"))
      t = 0.5
      at = fn dh -> Color.hcl(h0 + dh * t, c0 + (c1 - c0) * t, l0 + (l1 - l0) * t) end
      assert fun(c("red"), c("yellow"), :hcl).(t) === at.(h1 - h0)
      assert fun(c("red"), c("yellow"), :hcl_long).(t) === at.(h1 - h0 - 360)
    end
  end

  describe "interpolate/4: the ends, the gamut and the other spaces (spec/04 §1.2)" do
    @tag verifies: "color-interpolate-ends"
    property "the ends are the colors given, exactly, and every result a literal color" do
      check all(
              a <- literal_color(),
              b <- literal_color(),
              space <- member_of(@spaces),
              gamma <- float(min: 0.1, max: 5.0),
              t <- float(min: -1.0, max: 2.0)
            ) do
        opts = if space == :rgb, do: [gamma: gamma], else: []
        fun = fun(a, b, space, opts)

        assert fun.(0) === a and fun.(0.0) === a
        assert fun.(1) === b and fun.(1.0) === b
        assert Color.literal?(fun.(t))
      end
    end

    @tag verifies: "color-interpolate-ends"
    property "each result is its space's constructor of the blended components" do
      check all(a <- literal_color(), b <- literal_color(), t <- float(min: 0.01, max: 0.99)) do
        lerp = fn x, y -> x + (y - x) * t end
        o = lerp.(a.opacity, b.opacity)

        assert fun(a, b, :rgb).(t) === Color.interpolate_rgb(a, b, t)

        %{l: l0, a: a0, b: b0} = Color.to_lab(a)
        %{l: l1, a: a1, b: b1} = Color.to_lab(b)
        assert fun(a, b, :lab).(t) === Color.lab(lerp.(l0, l1), lerp.(a0, a1), lerp.(b0, b1), o)

        %{l: l0, a: a0, b: b0} = Color.to_oklab(a)
        %{l: l1, a: a1, b: b1} = Color.to_oklab(b)

        assert fun(a, b, :oklab).(t) ===
                 Color.oklab(lerp.(l0, l1), lerp.(a0, a1), lerp.(b0, b1), o)
      end
    end

    @tag verifies: "color-interpolate-ends"
    test "OKLab is CSS's color-mix in oklab, and OKLCH takes the shorter hue, a gray's from the other" do
      for {from, to} <- [{"#4682b4", "#ff0000"}, {"#ffff00", "#000080"}, {"#3b6fa8", "#d9730d"}],
          p <- [20, 50, 80] do
        {r, g, b, _a} = CssColor.eval("color-mix(in oklab, #{from} #{100 - p}%, #{to} #{p}%)")
        got = fun(c(from), c(to), :oklab).(p / 100)
        assert_in_delta got.r, r, 0.5
        assert_in_delta got.g, g, 0.5
        assert_in_delta got.b, b, 0.5
      end

      # Red (29°) to blue (264°): the shorter arc is through magenta, near 326.6°.
      %{h: h0} = Color.to_oklch(c("red"))
      %{h: h1} = Color.to_oklch(c("blue"))
      mid = fun(c("red"), c("blue"), :oklch).(0.5)
      assert_in_delta Color.to_oklch(mid).h, (h0 + h1) / 2 + 180, 2.0

      # White has no hue: steelblue's holds the whole way.
      %{h: h} = Color.to_oklch(c("steelblue"))

      for t <- [0.2, 0.5, 0.8],
          do:
            assert_in_delta(Color.to_oklch(fun(c("white"), c("steelblue"), :oklch).(t)).h, h, 1.0)

      # Green (142°) to magenta (328°) the shorter way, through orange, gamut-mapped as
      # oklch/4 maps it.
      %{l: l0, c: c0, h: h0} = Color.to_oklch(c("#00ff00"))
      %{l: l1, c: c1, h: h1} = Color.to_oklch(c("#ff00ff"))
      t = 0.5

      assert fun(c("#00ff00"), c("#ff00ff"), :oklch).(t) ===
               Color.oklch(l0 + (l1 - l0) * t, c0 + (c1 - c0) * t, h0 + (h1 - h0 - 360) * t)
    end
  end

  describe "interpolate/4 answers every argument (spec/04 §1.2)" do
    @tag verifies: "color-interpolate-values"
    test "an argument it can't use is a fault by path" do
      red = c("red")
      blue = c("blue")
      spaces = {:enum, @spaces}

      assert Color.interpolate("red", blue, :lab) == {:error, [{[:a], {:type, :color}}]}

      assert Color.interpolate(red, %Color{r: 1, g: 2, b: 3}, :lab) ==
               {:error, [{[:b], {:type, :color}}]}

      assert Color.interpolate(red, blue, :cubehelix) == {:error, [{[:space], spaces}]}
      assert Color.interpolate(red, blue, "lab") == {:error, [{[:space], spaces}]}
      assert Color.interpolate(red, blue, :rgb, %{}) == {:error, [{[:opts], {:type, :keyword}}]}
      assert Color.interpolate(red, blue, :rgb, [1]) == {:error, [{[:opts], {:type, :keyword}}]}

      for bad <- [0, -1, "2", nil],
          do:
            assert(
              Color.interpolate(red, blue, :rgb, gamma: bad) ==
                {:error, [{[:gamma], {:type, :positive}}]}
            )

      assert Color.interpolate(red, blue, :lab, gamma: 2) == {:error, [{[:gamma], :unknown_key}]}
      assert Color.interpolate(red, blue, :rgb, hue: :long) == {:error, [{[:hue], :unknown_key}]}

      assert Color.interpolate(nil, 3, :x, :y) ==
               {:error,
                [
                  {[:a], {:type, :color}},
                  {[:b], {:type, :color}},
                  {[:opts], {:type, :keyword}},
                  {[:space], spaces}
                ]}
    end

    @tag verifies: "color-interpolate-values"
    property "over any terms it answers {:ok, fun} or faults Fault.format words, never a raise" do
      check all(
              a <- one_of([literal_color(), term()]),
              b <- one_of([literal_color(), term()]),
              space <- one_of([member_of(@spaces), term()]),
              opts <-
                one_of([
                  constant([]),
                  list_of(tuple({member_of([:gamma, :hue]), one_of([float(), term()])})),
                  term()
                ])
            ) do
        case Color.interpolate(a, b, space, opts) do
          {:ok, fun} ->
            assert is_function(fun, 1)
            assert Color.literal?(fun.(0.5))

          {:error, [_ | _] = faults} ->
            for fault <- faults, do: assert(is_binary(Fault.format(fault)))
        end
      end
    end
  end
end
