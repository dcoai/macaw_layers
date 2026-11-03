defmodule Macaw.Layers.Theme.ThemeValuesTest do
  # A theme's construction answers values (#31, #34): over generated fields, the theme's
  # own keys with junk and near-misses at every depth, `new/1` and `merge/2` answer
  # `{:ok, theme}` or every fault worded by `Theme.format/1`, and their `!` twins raise
  # exactly where they err.
  use ExUnit.Case, async: true
  use ExUnitProperties

  import Macaw.Layers.Color, only: [sigil_RGB: 2]

  alias Macaw.Layers.Theme

  @keys [:name, :series, :axis, :text, :background, :ramps, :colors, :styles, :defaults] ++
          [:font_family, :font_size, :dark, :extensions, :roles, :nope]

  defp junk do
    leaf =
      one_of([
        constant(nil),
        integer(-1..1100),
        member_of(["#555", "", "house", "dark", "x;}", "a>b", "status", "info"]),
        member_of([:dark, :good, :red, :status, :solid, :cue, :circle, String]),
        constant(~RGB"#3b6fa8"),
        constant(~RGB"#c23238"),
        constant({:color, "red"}),
        constant({:ok, {:color, "info"}})
      ])

    tree(leaf, fn child ->
      one_of([
        list_of(child, max_length: 3),
        map_of(one_of([child, member_of([:fill, :stroke, :color, :opacity, 500])]), child,
          max_length: 3
        ),
        tuple({child, child})
      ])
    end)
  end

  defp fields do
    one_of([
      list_of(tuple({member_of(@keys), junk()}), max_length: 4),
      map_of(member_of(@keys), junk(), max_length: 3),
      junk()
    ])
  end

  defp value?({:ok, %Theme{}}), do: true

  defp value?({:error, [_ | _] = faults}),
    do: Enum.all?(faults, &is_binary(Theme.format(&1)))

  defp value?(_other), do: false

  @tag verifies: "themes-new-merge"
  property "new/1 and merge/2 answer a value over any fields, and their twins raise exactly there" do
    check all(fields <- fields(), max_runs: 200) do
      for {result, twin} <- [
            {Theme.new(fields), fn -> Theme.new!(fields) end},
            {Theme.merge(Theme.dark(), fields), fn -> Theme.merge!(Theme.dark(), fields) end}
          ] do
        assert value?(result), inspect(result)

        case result do
          {:ok, theme} -> assert twin.() == theme
          {:error, _faults} -> assert_raise ArgumentError, twin
        end
      end
    end
  end
end
