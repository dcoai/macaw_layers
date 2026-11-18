defmodule Macaw.Layers.TextTest.Recorder do
  # A measurer that reports every call to the test process, and measures 1 px a byte.
  @behaviour Macaw.Layers.Text.Metrics

  @impl true
  def width(text, font, size) do
    send(self(), {:width, text, font, size})
    byte_size(text)
  end

  @impl true
  def lines(text, font, size, max_width) do
    send(self(), {:lines, text, font, size, max_width})
    [text <> "|" <> font]
  end
end

defmodule Macaw.Layers.TextTest.Liar do
  # A measurer answering no width and no lines.
  @behaviour Macaw.Layers.Text.Metrics

  @impl true
  def width(_text, _font, _size), do: "wide"

  @impl true
  def lines(_text, _font, _size, _max_width), do: ["one", :two]
end

defmodule Macaw.Layers.TextTest do
  # Measuring through the seam (#59, #42, spec/05 §3): the measurer is passed in, never
  # configured, the estimate by default; a theme names the font measured; every input
  # answers a value.
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Macaw.Layers.{Text, Theme}
  alias Macaw.Layers.Text.Estimate
  alias Macaw.Layers.TextTest.{Liar, Recorder}

  doctest Text

  describe "the seam" do
    @tag verifies: "text-seam-measurer"
    test "a measurer implements exactly width/3 and lines/4" do
      {:docs_v1, _, _, _, _, _, docs} = Code.fetch_docs(Macaw.Layers.Text.Metrics)

      callbacks =
        for {{:callback, name, arity}, _, _, _, meta} <- docs,
            do: {name, arity, Map.has_key?(meta, :optional)}

      assert Enum.sort(callbacks) == [{:lines, 4, false}, {:width, 3, false}]
    end
  end

  describe "the measurer passed in" do
    @tag verifies: ["text-measure-passed-in", "text-seam-measurer"]
    test "metrics: is the measurer width/4 and wrap/5 ask, with the arguments as given" do
      assert Text.width("Wednesday", "Georgia, serif", 11, metrics: Recorder) == {:ok, 9}
      assert_received {:width, "Wednesday", "Georgia, serif", 11}

      assert Text.wrap("one two", "serif", 12, 40.5, metrics: Recorder) ==
               {:ok, ["one two|serif"]}

      assert_received {:lines, "one two", "serif", 12, 40.5}
    end

    @tag verifies: "text-measure-passed-in"
    test "without metrics: the answers are the estimate's" do
      assert Text.default_metrics() == Estimate

      for {text, size} <- [{"Wednesday", 11}, {"", 3}, {"日本語", 13.5}] do
        assert Text.width(text, "serif", size) == {:ok, Estimate.width(text, "serif", size)}
        assert Text.width(text, "serif", size, []) == Text.width(text, "serif", size)
      end

      assert Text.wrap("one two three", "serif", 10, 50) ==
               {:ok, Estimate.lines("one two three", "serif", 10, 50)}

      assert Text.width("Wednesday", "serif", 11, metrics: Estimate) == {:ok, 59.4}
      refute_received {:width, _, _, _}
    end

    @tag verifies: "text-measure-passed-in"
    test "a theme's font slots name the font and size the measurer is given" do
      {:ok, theme} = Theme.new(font_family: "Inter, sans-serif", label_size: 13, title_size: 20)

      assert Text.font(theme, :label_size) == {:ok, {"Inter, sans-serif", 13}}
      assert Text.font(theme, "title_size") == {:ok, {"Inter, sans-serif", 20}}
      assert Text.font(theme, :font_size) == {:ok, {"Inter, sans-serif", 10}}

      {:ok, {font, size}} = Text.font(theme, :title_size)
      assert Text.width("Title", font, size, metrics: Recorder) == {:ok, 5}
      assert_received {:width, "Title", "Inter, sans-serif", 20}
    end

    @tag verifies: "text-measure-passed-in"
    test "a measurer answering no width or no lines is a fault at [:metrics]" do
      assert Text.width("a", "serif", 10, metrics: Liar) ==
               {:error, [{[:metrics], {:bad_answer, :width}}]}

      assert Text.wrap("a", "serif", 10, 10, metrics: Liar) ==
               {:error, [{[:metrics], {:bad_answer, :lines}}]}

      assert Text.format({[:metrics], {:bad_answer, :width}}) ==
               "metrics: the measurer's width/3 answered no number"
    end
  end

  describe "every input answers" do
    @tag verifies: ["text-measure-values", "text-seam-measurer"]
    test "a wrong-typed argument is a type fault at its name, every one at once" do
      assert Text.width(:a, nil, "10") ==
               {:error,
                [
                  {[:text], {:type, :string}},
                  {[:font], {:type, :string}},
                  {[:size], {:type, :number}}
                ]}

      assert Text.wrap("a", "serif", 10, nil, :metrics) ==
               {:error, [{[:max_width], {:type, :number}}, {[:opts], {:type, :keyword}}]}

      assert Text.width("a", "serif", 10, metrics: String, wide: true) ==
               {:error, [{[:wide], :unknown_key}, {[:metrics], {:type, :metrics}}]}

      assert Text.width("a", "serif", 10, metrics: :no_such_module) ==
               {:error, [{[:metrics], {:type, :metrics}}]}

      assert Text.width("a", "serif", 10, metrics: "Estimate") ==
               {:error, [{[:metrics], {:type, :metrics}}]}

      assert Text.font(%{}, 1) ==
               {:error,
                [
                  {[:theme], {:type, :theme}},
                  {[:slot], {:enum, ["font_size", "label_size", "title_size"]}}
                ]}

      {:ok, theme} = Theme.new([])

      assert Text.font(theme, :axis) ==
               {:error, [{[:slot], {:enum, ["font_size", "label_size", "title_size"]}}]}
    end

    @tag verifies: "text-measure-values"
    property "over generated arguments, options and themes, a value or worded faults" do
      {:ok, theme} = Theme.new([])

      term =
        one_of([
          string(:printable, max_length: 12),
          integer(),
          float(),
          atom(:alphanumeric),
          constant(nil),
          constant(theme),
          constant(%{}),
          list_of(integer(), max_length: 2),
          member_of([:label_size, "title_size", :font_family, "axis", Recorder, Estimate])
        ])

      opts =
        one_of([
          constant([]),
          term,
          list_of(
            one_of([
              tuple({constant(:metrics), one_of([term, member_of([Recorder, Liar, Estimate])])}),
              tuple({atom(:alphanumeric), term})
            ]),
            max_length: 3
          )
        ])

      check all(
              text <- term,
              font <- term,
              size <- term,
              max_width <- term,
              opts <- opts,
              slot <- term
            ) do
        for answer <- [
              Text.width(text, font, size, opts),
              Text.wrap(text, font, size, max_width, opts),
              Text.font(theme, slot),
              Text.font(text, slot),
              Estimate.width(text, font, size),
              Estimate.lines(text, font, size, max_width)
            ] do
          case answer do
            {:ok, _value} ->
              :ok

            {:error, [_ | _] = faults} ->
              Enum.each(faults, &assert(is_binary(Text.format(&1))))

            number when is_number(number) ->
              :ok

            lines when is_list(lines) ->
              assert Enum.all?(lines, &is_binary/1)
          end
        end
      end
    end
  end
end
