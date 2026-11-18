defmodule Macaw.Layers.Text.EstimateTest do
  # The estimating measurer (#59, #42, spec/05 §2): visualize's widths, float for float, as
  # macaw_frame's `Macaw.Draw.Text.width/2` gives them, and lines broken at word boundaries.
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Macaw.Layers.Text.Estimate

  doctest Estimate

  @corpus "test/fixtures/text/draw_text_widths.terms" |> Code.eval_file() |> elem(0)

  describe "width/3" do
    @tag verifies: "text-estimate-widths"
    test "on the corpus, every width is the float Macaw.Draw.Text.width/2 gives, identically" do
      assert length(@corpus) == 260

      for {text, size, width} <- @corpus do
        assert Estimate.width(text, "sans-serif", size) === width,
               "#{inspect(text)} at #{inspect(size)}"
      end
    end

    @tag verifies: "text-estimate-widths"
    property "is 0.6 × size × the grapheme count, whatever the font" do
      assert Estimate.em() === 0.6

      check all(
              text <- string(:printable, max_length: 40),
              size <- one_of([integer(-50..200), float(min: -50.0, max: 200.0)]),
              font <- member_of(["sans-serif", "serif", "Georgia, serif", ""])
            ) do
        assert Estimate.width(text, font, size) === 0.6 * size * String.length(text)
      end
    end
  end

  describe "lines/4" do
    @tag verifies: "text-estimate-lines"
    test "breaks at word boundaries, as many words to a line as fit" do
      # Each grapheme is 6 px at size 10: "one two" is 42, "one two three" 78.
      assert Estimate.lines("one two three", "serif", 10, 50) == ["one two", "three"]
      assert Estimate.lines("one two three", "serif", 10, 78) == ["one two three"]
      assert Estimate.lines("one two three", "serif", 10, 77.9) == ["one two", "three"]
      assert Estimate.lines("a b c d", "serif", 10, 18) == ["a b", "c d"]
    end

    @tag verifies: "text-estimate-lines"
    test "collapses whitespace, breaks at every newline, and keeps an empty line" do
      assert Estimate.lines("  one \t two  ", "serif", 10, 1000) == ["one two"]
      assert Estimate.lines("one\ntwo\r\nthree", "serif", 10, 1000) == ["one", "two", "three"]
      assert Estimate.lines("one\n\ntwo", "serif", 10, 1000) == ["one", "", "two"]
      assert Estimate.lines("", "serif", 10, 100) == [""]
      assert Estimate.lines("   ", "serif", 10, 100) == [""]
    end

    @tag verifies: "text-estimate-lines"
    test "a word wider than max_width stands alone, never cut" do
      assert Estimate.lines("a extraordinarily b", "serif", 10, 30) ==
               ["a", "extraordinarily", "b"]

      assert Estimate.lines("one two", "serif", 10, 0) == ["one", "two"]
      assert Estimate.lines("one two", "serif", 10, -5) == ["one", "two"]
    end

    @tag verifies: "text-estimate-lines"
    property "every line of two or more words fits, and the words are the text's in order" do
      word = string(Enum.concat([?a..?z, [?é, ?日]]), min_length: 1, max_length: 9)
      gap = member_of([" ", "  ", "\t", "\n", " \n "])

      check all(
              words <- list_of(word, max_length: 20),
              gaps <- list_of(gap, length: length(words)),
              size <- integer(1..30),
              max_width <- integer(0..400)
            ) do
        text = words |> Enum.zip(gaps) |> Enum.map_join(fn {w, g} -> w <> g end)
        lines = Estimate.lines(text, "serif", size, max_width)

        assert Enum.flat_map(lines, &String.split/1) == words

        for line <- lines, String.contains?(line, " ") do
          assert Estimate.width(line, "serif", size) <= max_width
          refute String.contains?(line, "  ")
        end
      end
    end
  end

  describe "the arguments" do
    @tag verifies: "text-measure-values"
    test "a wrong-typed argument is a type fault at its name, every one at once" do
      assert Estimate.width(:a, "serif", 10) == {:error, [{[:text], {:type, :string}}]}

      assert Estimate.width("a", nil, "10") ==
               {:error, [{[:font], {:type, :string}}, {[:size], {:type, :number}}]}

      assert Estimate.lines(1, 2, 3, :wide) ==
               {:error,
                [
                  {[:text], {:type, :string}},
                  {[:font], {:type, :string}},
                  {[:max_width], {:type, :number}}
                ]}
    end
  end
end
