defmodule Macaw.Layers.Test.FrameInterpolate do
  @moduledoc """
  macaw_frame's color interpolators, `Macaw.Draw.Interpolate.rgb/2`, `hsl/2` and
  `hsl_long/2` (macaw_frame spec/07 §17), copied verbatim from
  `lib/macaw/draw/interpolate.ex` at macaw_frame a342f34 (the file as of 1dcb89a,
  2026-11-16) so `Macaw.Layers.Color.interpolate/4` can be held to their results
  without a dependency on macaw_frame (spec/04 §1.2). Only the module name and this
  note are changed; the frame's `Check` refusals, which these never reach for two
  literal colors, are left out.
  """

  alias Macaw.Layers.Color

  def rgb(a, b) do
    with :ok <- colors(a, b) do
      {r0, g0, b0} = Color.to_rgb(a)
      {r1, g1, b1} = Color.to_rgb(b)

      {:ok,
       fn t ->
         Color.rgb(
           channel(r0 + (r1 - r0) * t),
           channel(g0 + (g1 - g0) * t),
           channel(b0 + (b1 - b0) * t)
         )
       end}
    end
  end

  def hsl(a, b), do: hsl_arc(a, b, :short)

  def hsl_long(a, b), do: hsl_arc(a, b, :long)

  defp hsl_arc(a, b, arc) do
    with :ok <- colors(a, b) do
      # The endpoints as their 8-bit channels, as visualize read them.
      %{h: h0, s: s0, l: l0} = a |> opaque() |> Color.to_hsl()
      %{h: h1, s: s1, l: l1} = b |> opaque() |> Color.to_hsl()
      dh = hue_step(h1 - h0, arc)

      {:ok,
       fn t ->
         h = h0 + dh * t

         h =
           cond do
             h < 0 -> h + 360
             h >= 360 -> h - 360
             true -> h
           end

         {r, g, b} = Color.to_rgb(Color.hsl(h, s0 + (s1 - s0) * t, l0 + (l1 - l0) * t))
         Color.rgb(r, g, b)
       end}
    end
  end

  defp hue_step(dh, :short) when dh > 180, do: dh - 360
  defp hue_step(dh, :short) when dh < -180, do: dh + 360
  defp hue_step(dh, :short), do: dh
  defp hue_step(dh, :long) when dh > 0 and dh < 180, do: dh - 360
  defp hue_step(dh, :long) when dh < 0 and dh > -180, do: dh + 360
  defp hue_step(dh, :long), do: dh

  defp opaque(color) do
    {r, g, b} = Color.to_rgb(color)
    Color.rgb(r, g, b)
  end

  defp channel(v), do: v |> Kernel.round() |> max(0) |> min(255)

  defp colors(a, b) do
    case for({c, i} <- [{a, 0}, {b, 1}], not Color.literal?(c), do: {[i], {:type, :color}}) do
      [] -> :ok
      faults -> {:error, faults}
    end
  end
end
