defmodule Macaw.Layers.Color.Interpolate do
  @moduledoc false
  # `Macaw.Layers.Color.interpolate/4` (spec/04 §1.2): two literal colors blended in one of
  # the spaces `Macaw.Layers.Color` constructs, ported from visualize's `Visualize.Interpolate`
  # (rgb, hsl, hsl_long, as macaw_frame's `Macaw.Draw.Interpolate` copied them) and from
  # d3-interpolate 3 (`interpolateRgb.gamma`, `interpolateLab`, `interpolateHcl`), with OKLab
  # and OKLCH as CSS Color 4 §12 interpolates them. Each result is built by the space's own
  # constructor, so it is within that constructor's gamut mapping.

  alias Macaw.Base.Fault
  alias Macaw.Layers.Color

  @spaces [:rgb, :hsl, :hsl_long, :lab, :hcl, :hcl_long, :oklab, :oklch]

  # The options each space takes.
  @options %{rgb: [:gamma]}

  # An OKLCH chroma below this is a gray, whose hue is powerless (CSS Color 4 §12.4): a gray
  # of sRGB has a chroma near 4e-8, the least colorful 8-bit color near 2e-3.
  @achromatic 4.0e-6

  @doc false
  @spec spaces() :: [atom(), ...]
  def spaces, do: @spaces

  @doc false
  @spec interpolate(term(), term(), term(), term()) ::
          {:ok, (number() -> Color.t())} | {:error, [Fault.t(), ...]}
  def interpolate(a, b, space, opts) do
    case color(a, :a) ++ color(b, :b) ++ space(space) ++ options(opts, space) do
      [] -> {:ok, ends(a, b, blend(a, b, space, opts))}
      faults -> {:error, Fault.sort(faults)}
    end
  end

  # -- judging the arguments -------------------------------------------------------------

  defp color(c, at), do: if(Color.literal?(c), do: [], else: [{[at], {:type, :color}}])

  defp space(space) when space in @spaces, do: []
  defp space(_space), do: [{[:space], {:enum, @spaces}}]

  defp options(opts, space) when is_list(opts) do
    if Keyword.keyword?(opts),
      do: Enum.flat_map(opts, &option(&1, space)),
      else: [{[:opts], {:type, :keyword}}]
  end

  defp options(_opts, _space), do: [{[:opts], {:type, :keyword}}]

  defp option({:gamma, y}, space) do
    taken(:gamma, space) ++
      if(is_number(y) and y > 0, do: [], else: [{[:gamma], {:type, :positive}}])
  end

  defp option({key, _value}, _space), do: [{[key], :unknown_key}]

  # An option a valid space does not take is no key of its call; with no valid space, only
  # the option's own value is judged.
  defp taken(key, space) when space in @spaces,
    do: if(key in Map.get(@options, space, []), do: [], else: [{[key], :unknown_key}])

  defp taken(_key, _space), do: []

  # -- the ends are the colors given -----------------------------------------------------

  defp ends(a, b, blend) do
    fn
      t when t == 0 -> a
      t when t == 1 -> b
      t when is_number(t) -> blend.(t)
    end
  end

  # -- the spaces ------------------------------------------------------------------------

  # Each channel linear, as `interpolate_rgb/3`, or with d3's gamma: `(a^y + t (b^y − a^y))^(1/y)`,
  # here over channels in 0..1, its base clamped there so a `t` past either end is the
  # clamped channel `rgb/4` would give.
  defp blend(a, b, :rgb, opts) do
    case Keyword.get(opts, :gamma, 1) do
      y when y == 1 ->
        fn t ->
          Color.rgb(
            a.r + (b.r - a.r) * t,
            a.g + (b.g - a.g) * t,
            a.b + (b.b - a.b) * t,
            a.opacity + (b.opacity - a.opacity) * t
          )
        end

      y ->
        r = gamma(a.r, b.r, y)
        g = gamma(a.g, b.g, y)
        bb = gamma(a.b, b.b, y)
        fn t -> Color.rgb(r.(t), g.(t), bb.(t), a.opacity + (b.opacity - a.opacity) * t) end
    end
  end

  # visualize's HSL, as macaw_frame's `Macaw.Draw.Interpolate` has it: a gray's hue and
  # saturation are 0, the hue steps the shorter or the longer arc and wraps into [0, 360).
  defp blend(a, b, space, _opts) when space in [:hsl, :hsl_long] do
    %{h: h0, s: s0, l: l0} = Color.to_hsl(a)
    %{h: h1, s: s1, l: l1} = Color.to_hsl(b)
    dh = hue_step(h1 - h0, arc(space))

    fn t ->
      h = h0 + dh * t

      h =
        cond do
          h < 0 -> h + 360
          h >= 360 -> h - 360
          true -> h
        end

      Color.hsl(h, s0 + (s1 - s0) * t, l0 + (l1 - l0) * t, opacity(a, b, t))
    end
  end

  defp blend(a, b, :lab, _opts) do
    %{l: l0, a: a0, b: b0} = Color.to_lab(a)
    %{l: l1, a: a1, b: b1} = Color.to_lab(b)

    fn t ->
      Color.lab(l0 + (l1 - l0) * t, a0 + (a1 - a0) * t, b0 + (b1 - b0) * t, opacity(a, b, t))
    end
  end

  # d3's HCL: a gray's hue is missing, and so is the chroma of black and white, and a
  # missing component takes the other color's; a color with either missing is a gray.
  defp blend(a, b, space, _opts) when space in [:hcl, :hcl_long] do
    {h0, c0, l0} = hcl(a)
    {h1, c1, l1} = hcl(b)
    h = hue(h0, h1, arc(space))
    c = missing(c0, c1)

    fn t ->
      l = l0 + (l1 - l0) * t

      case {h.(t), c.(t)} do
        {nil, _c} -> Color.lab(l, 0, 0, opacity(a, b, t))
        {_h, nil} -> Color.lab(l, 0, 0, opacity(a, b, t))
        {h, c} -> Color.hcl(h, c, l, opacity(a, b, t))
      end
    end
  end

  defp blend(a, b, :oklab, _opts) do
    %{l: l0, a: a0, b: b0} = Color.to_oklab(a)
    %{l: l1, a: a1, b: b1} = Color.to_oklab(b)

    fn t ->
      Color.oklab(l0 + (l1 - l0) * t, a0 + (a1 - a0) * t, b0 + (b1 - b0) * t, opacity(a, b, t))
    end
  end

  # CSS Color 4's OKLCH: a gray's hue is powerless, so missing, and takes the other's.
  defp blend(a, b, :oklch, _opts) do
    {l0, c0, h0} = oklch(a)
    {l1, c1, h1} = oklch(b)
    h = hue(h0, h1, :short)

    fn t ->
      Color.oklch(l0 + (l1 - l0) * t, c0 + (c1 - c0) * t, h.(t) || 0.0, opacity(a, b, t))
    end
  end

  # -- components ------------------------------------------------------------------------

  defp opacity(a, b, t), do: a.opacity + (b.opacity - a.opacity) * t

  defp gamma(a, b, _y) when a == b, do: fn _t -> a end

  defp gamma(a, b, y) do
    from = :math.pow(a / 255, y)
    span = :math.pow(b / 255, y) - from
    inverse = 1 / y
    fn t -> 255 * :math.pow((from + span * t) |> max(0.0) |> min(1.0), inverse) end
  end

  defp arc(space) when space in [:hsl_long, :hcl_long], do: :long
  defp arc(_space), do: :short

  defp hue_step(dh, :short) when dh > 180, do: dh - 360
  defp hue_step(dh, :short) when dh < -180, do: dh + 360
  defp hue_step(dh, :short), do: dh
  defp hue_step(dh, :long) when dh > 0 and dh < 180, do: dh - 360
  defp hue_step(dh, :long) when dh < 0 and dh > -180, do: dh + 360
  defp hue_step(dh, :long), do: dh

  # A hue, either of which may be missing (`nil`): a missing one takes the other's.
  defp hue(nil, h1, _arc), do: fn _t -> h1 end
  defp hue(h0, nil, _arc), do: fn _t -> h0 end

  defp hue(h0, h1, arc) do
    dh = hue_step(h1 - h0, arc)
    fn t -> h0 + dh * t end
  end

  defp missing(nil, v1), do: fn _t -> v1 end
  defp missing(v0, nil), do: fn _t -> v0 end
  defp missing(v0, v1), do: fn t -> v0 + (v1 - v0) * t end

  # `{h, c, l}` as d3-color's `hcl()` reads a color.
  defp hcl(color) do
    %{l: l, a: a, b: b} = Color.to_lab(color)

    if a == 0 and b == 0 do
      {nil, if(l > 0 and l < 100, do: 0.0, else: nil), l}
    else
      {degrees(b, a), :math.sqrt(a * a + b * b), l}
    end
  end

  defp oklch(color) do
    %{l: l, a: a, b: b} = Color.to_oklab(color)
    c = :math.sqrt(a * a + b * b)
    {l, c, if(c < @achromatic, do: nil, else: degrees(b, a))}
  end

  defp degrees(y, x) do
    h = :math.atan2(y, x) * 180 / :math.pi()
    if h < 0, do: h + 360, else: h
  end
end
