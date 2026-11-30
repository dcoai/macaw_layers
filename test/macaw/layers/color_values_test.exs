defmodule Macaw.Layers.ColorValuesTest do
  # The color builders, `Color.resolve/3` and `Vision` answer values, never raise (#31,
  # #33): over generated operands, builders' answers among them, each answers `{:ok, _}`
  # or `{:error, faults}` worded by the kernel, and an `{:ok, value}` holds a color value.
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Macaw.Base.Fault
  alias Macaw.Layers.{Color, Theme}
  alias Macaw.Layers.Color.Vision

  defp operand do
    leaf =
      one_of([
        constant(Color.parse!("#3b6fa8")),
        constant({:color, "red"}),
        constant({:series, 2}),
        member_of([nil, true, :red, :thermal, "", "#fff", "red", 3, -1, 0.5, 1.5, 1001]),
        constant(%Color{r: 1, g: 2, b: 3, opacity: 1})
      ])

    tree(leaf, fn child ->
      one_of([
        tuple({member_of([:ok, :error]), child}),
        tuple({member_of([:alpha, :intensity, :lighten, :shade]), child, child}),
        tuple({constant(:blend), list_of(child, max_length: 3)}),
        list_of(child, max_length: 3)
      ])
    end)
  end

  defp value?({:ok, value}), do: Color.value?(value)
  defp value?({:error, [_ | _] = faults}), do: Enum.all?(faults, &is_binary(Fault.format(&1)))
  defp value?(_other), do: false

  @tag verifies: "color-typed-transforms"
  property "every builder answers a value over any operands, and pipes through their faults" do
    check all(c <- operand(), t <- operand(), list <- list_of(operand(), max_length: 3)) do
      for result <- [
            Color.color(t),
            Color.ramp(c, t),
            Color.intensity(c, t),
            Color.alpha(c, t),
            Color.lighten(c, t),
            Color.darken(c, t),
            Color.shade(c, t),
            Color.contrast(c),
            Color.blend(list),
            Color.blend(c),
            c |> Color.alpha(t) |> Color.contrast()
          ],
          do: assert(value?(result), inspect(result))
    end
  end

  @tag verifies: "color-typed-transforms"
  property "resolve/3 and Vision answer a value over any operand" do
    check all(c <- operand(), mode <- member_of([:literal, :css, :svg]), d <- operand()) do
      for theme <- [Theme.default(), Theme.dark()] do
        result = Color.resolve(c, theme, mode)

        assert match?({:ok, _}, result) or
                 (match?({:error, [_ | _]}, result) and value?(result)),
               inspect(result)
      end

      deficiency = if is_atom(d), do: d, else: :protanopia

      for result <- [
            Vision.matrix(deficiency),
            Vision.simulate(Color.parse!("#3b6fa8"), deficiency),
            Vision.recolor(~s|fill="#ff0000"|, deficiency)
          ],
          do: assert(match?({:ok, _}, result) or match?({:error, [_ | _]}, result))
    end
  end
end
