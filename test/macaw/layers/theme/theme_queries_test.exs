defmodule Macaw.Layers.Theme.ThemeQueriesTest do
  # A theme's queries answer values (#31, #36): over generated slots, names, positions,
  # modes and profiles, `resolve/3`, `style/2`, `ramp/3`, `cue/1`, `series_slot/2`,
  # `css_name/1`, `ink/2`, `check_color/2` and the sheet answer `{:ok, _}` (or `:ok`) or
  # every fault worded by `Theme.format/1`, never a raise, on the built-ins and on a theme
  # written by hand.
  use ExUnit.Case, async: true
  use ExUnitProperties

  import Macaw.Layers.Color, only: [sigil_RGB: 2]

  alias Macaw.Layers.Theme
  alias Macaw.Layers.Theme.Sheet

  defp argument do
    leaf =
      one_of([
        constant(nil),
        integer(-2..70),
        float(min: -1.0, max: 2.0),
        member_of(["axis", "series_3", "series_99", "good", "warning", "Accent", "", "a b"]),
        member_of([:axis, :text, :font_size, :series_1, :good, :info, :thermal, :status, :heat]),
        member_of([:literal, :css, :svg, :roles, :open, :muted, :hover, :sparkle]),
        constant(~RGB"#3b6fa8"),
        constant({:color, "red"})
      ])

    tree(leaf, fn child ->
      one_of([
        tuple({member_of([:series, :style, :ok]), child}),
        tuple({constant(:ramp), child, child}),
        list_of(child, max_length: 2)
      ])
    end)
  end

  # A theme written by hand, the escape hatch: a cycle, text and a ramp with no literal.
  @odd %{
    Theme.default()
    | colors: Map.merge(Theme.default().colors, %{"a" => {:color, "b"}, "b" => {:color, "a"}}),
      text: "currentColor",
      ramps: %{"thermal" => ["#fff", ~RGB"#000000"]}
  }

  defp answered?(:ok), do: true
  defp answered?({:ok, _value}), do: true

  defp answered?({:error, [_ | _] = faults}),
    do: Enum.all?(faults, &is_binary(Theme.format(&1)))

  defp answered?(_other), do: false

  @tag verifies: "themes-queries-values"
  property "every query answers a value over any argument, on any theme" do
    check all(a <- argument(), b <- argument(), c <- argument()) do
      for theme <- [Theme.default(), Theme.dark(), @odd] do
        for result <- [
              Theme.resolve(theme, a, b),
              Theme.style(theme, a),
              Theme.ramp(theme, a, b),
              Theme.series_slot(theme, a),
              Theme.ink(theme, a),
              Sheet.rule(%{theme | name: a})
            ],
            do: assert(answered?(result), inspect({result, a, b}))
      end

      for result <- [Theme.cue(a), Theme.css_name(a), Theme.check_color(a, c)],
          do: assert(answered?(result), inspect({result, a, c}))
    end
  end
end
