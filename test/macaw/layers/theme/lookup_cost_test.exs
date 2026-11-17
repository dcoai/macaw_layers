defmodule Macaw.Layers.Theme.LookupCostTest do
  @moduledoc """
  The cost of a theme lookup (spec/04 §2.7, #44, #52): `style/2` reads only what its
  answer needs, so a palette of 8 style series and one of 64 answer at the same cost,
  counted in reductions; an extension's names are normalized once per list, not per call;
  and the answers are those the palette's names give.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  import Macaw.Layers.Color, only: [sigil_RGB: 2]

  alias Macaw.Layers.{Color, Theme}

  # A colorless extension, as visualize's data style is, and one adding a style and a color.
  defmodule Bare do
    @behaviour Macaw.Layers.Theme.Extension
    def name, do: "bare"
    def styles, do: %{provisional: {:state, %{opacity: 0.6}}}
    def colors, do: %{}
  end

  defmodule Lanes do
    @behaviour Macaw.Layers.Theme.Extension
    def name, do: "lanes"
    def styles, do: %{lane: {:furniture, %{stroke: %{type: :solid, color: {:color, :lane}}}}}
    def colors, do: %{lane: Color.parse!("#8a8f99")}
  end

  # The reductions `fun` costs, counted as the library's other cost tests count them, on
  # its second call so that a first call's one-time work (a module load, a normalization
  # kept) is not counted.
  defp reductions(fun) do
    fun.()
    {:reductions, before} = Process.info(self(), :reductions)
    fun.()
    {:reductions, later} = Process.info(self(), :reductions)
    later - before
  end

  # The least of a few counts: the call's own cost, without a count's incidental noise.
  defp cost(fun), do: 1..5 |> Enum.map(fn _ -> reductions(fun) end) |> Enum.min()

  # The `n` style series entries a theme gives in place of the default's ten, each
  # differing from its neighbors in its width, so the palette holds its contracts.
  defp series(n) do
    Map.new(1..n//1, fn k ->
      {"style_#{k}",
       %{stroke: %{type: :solid, color: {:series, k}, width: k}, marker: %{shape: :circle}}}
    end)
  end

  defp builtin_series, do: Enum.map(1..10, &"style_#{&1}")

  # A theme whose own style series are `own`, the default's ten dropped.
  defp with_series(theme, own),
    do: %{theme | styles: theme.styles |> Map.drop(builtin_series()) |> Map.merge(own)}

  # The series names a palette's `{:style, i}` cycles over, worked out here without the
  # library: `"style_1"` up to the first gap, at most 64, else the default's ten.
  defp oracle_series(styles) do
    case Enum.take_while(Enum.map(1..64, &"style_#{&1}"), &Map.has_key?(styles, &1)) do
      [] -> builtin_series()
      own -> own
    end
  end

  describe "the cost of style/2" do
    @tag verifies: "themes-style-cost"
    test "is the same on a palette of 8 style series and of 64, under a pinned bound" do
      for extensions <- [[], [Bare], [Lanes]] do
        {:ok, theme} = Theme.new(extensions: extensions)
        eight = with_series(theme, series(8))
        sixty_four = with_series(theme, series(64))

        assert Theme.check(sixty_four) == :ok

        names =
          [:focused, "title", :warning, "axis", "style_3", {:style, 3}, {:style, 8}, :nope] ++
            Enum.map(extensions, &(&1.styles() |> Map.keys() |> hd()))

        for name <- names do
          small = cost(fn -> Theme.style(eight, name) end)
          large = cost(fn -> Theme.style(sixty_four, name) end)

          assert small == large,
                 "style(#{inspect(name)}) with #{inspect(extensions)}: #{small} reductions " <>
                   "at 8 series, #{large} at 64"

          # About 40 on the default theme; it was about 3,150 (#51).
          assert large < 150,
                 "style(#{inspect(name)}) with #{inspect(extensions)}: #{large} reductions"
        end
      end
    end

    @tag verifies: "themes-style-cost"
    test "on the default theme is a few dozen reductions, where it was thousands" do
      theme = Theme.default()

      for name <- ["focused", :title, "muted", {:style, 1}] do
        work = cost(fn -> Theme.style(theme, name) end)
        assert work < 100, "style(default, #{inspect(name)}): #{work} reductions"
      end
    end

    @tag verifies: "themes-style-cost"
    test "resolving names on a theme with a colorless extension costs what it does without" do
      {:ok, plain} = Theme.new([])
      {:ok, bare} = Theme.new(extensions: [Bare])
      names = [:red, :bad, :axis, :steelblue, :info]

      resolve = fn theme ->
        fn -> for name <- names, do: Color.resolve({:color, name}, theme, :literal) end
      end

      without = cost(resolve.(plain))
      with_bare = cost(resolve.(bare))

      assert resolve.(plain).() == resolve.(bare).()

      # It cost about 1,500 reductions more with the extension, normalized every lookup
      # (#44); now its names are normalized once, kept for the list.
      assert with_bare <= without + 25,
             "#{with_bare} reductions with a colorless extension, #{without} without"
    end
  end

  @tag verifies: "themes-style-answers"
  test "a theme whose extensions were replaced by hand reads the new list's names, not the kept ones" do
    {:ok, bare} = Theme.new(extensions: [Bare])
    assert {:ok, %{opacity: 0.6}} = Theme.style(bare, "provisional")

    swapped = %{bare | extensions: [Lanes]}

    assert Theme.style(swapped, "provisional") ==
             {:error, [{[], {:unknown_style, "provisional"}}]}

    assert {:ok, %{stroke: %{color: {:color, "lane"}}}} = Theme.style(swapped, "lane")
    assert {:ok, ~RGB"#8a8f99"} = Color.resolve({:color, "lane"}, swapped, :literal)

    # Built through merge/2, the new list's names are kept.
    {:ok, merged} = Theme.merge(bare, extensions: [Lanes])
    assert Theme.style(merged, "lane") == Theme.style(swapped, "lane")
  end

  # A palette: the default's, or own series of any length up to 64 (none falls back to
  # the default's), with a gap sometimes, as a struct written by hand may hold.
  defp palette do
    gen all(
          n <- member_of([0, 1, 2, 3, 8, 10, 11, 33, 63, 64]),
          gap <- one_of([constant(nil), integer(1..66)])
        ) do
      own = series(n)
      if gap, do: Map.delete(own, "style_#{gap}"), else: own
    end
  end

  defp name do
    one_of([
      member_of(~w(good warning bad info neutral hover focused selected active disabled)),
      member_of(~w(muted emphasis breakpoint axis grid label title caption value annotation)),
      member_of(~w(bold italic thin thick dashed dotted outline provisional lane)),
      member_of([:focused, :lane, :provisional, :style_2, :nope, nil, true, 3, "", "Focused"]),
      map(integer(0..70), &"style_#{&1}"),
      member_of(["style_01", "style_+1", "style_", "style_1 ", "series_1", "nope"]),
      map(integer(-2..200), &{:style, &1}),
      constant({:style, :one})
    ])
  end

  @tag verifies: "themes-style-answers"
  property "style/2 answers a name iff style_names/1 lists it, and {:style, i} cycles over the series" do
    check all(
            own <- palette(),
            extensions <- member_of([[], [Bare], [Lanes], [Bare, Lanes]]),
            names <- list_of(name(), min_length: 1, max_length: 8),
            max_runs: 150
          ) do
      {:ok, base} = Theme.new(extensions: extensions)
      theme = with_series(base, own)
      listed = Theme.style_names(theme)
      cycle = oracle_series(theme.styles)

      for name <- names do
        result = Theme.style(theme, name)

        case name do
          {:style, i} when is_integer(i) and i >= 1 ->
            target = Enum.at(cycle, rem(i - 1, length(cycle)))
            assert result == Theme.style(theme, target)
            assert {:ok, %{}} = result

          {:style, _other} ->
            assert result == {:error, [{[], {:type, :style_name}}]}

          name when is_binary(name) ->
            if name in listed,
              do: assert({:ok, %{}} = result),
              else: assert(result == {:error, [{[], {:unknown_style, name}}]})

          name when is_atom(name) and name not in [nil, true, false] ->
            assert result == Theme.style(theme, Atom.to_string(name))

          _other ->
            assert result == {:error, [{[], {:type, :style_name}}]}
        end
      end

      # The series style_names/1 lists is the one {:style, i} cycles over.
      assert Enum.take(listed, length(cycle)) == cycle
    end
  end
end
