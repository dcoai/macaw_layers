defmodule Macaw.Layers.Text.MeasurerTest.Recorder do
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

defmodule Macaw.Layers.Text.MeasurerTest.Liar do
  # A measurer answering no width and no lines.
  @behaviour Macaw.Layers.Text.Metrics

  @impl true
  def width(_text, _font, _size), do: "wide"

  @impl true
  def lines(_text, _font, _size, _max_width), do: ["one", :two]
end

defmodule Macaw.Layers.Text.MeasurerTest do
  # A resolved measurer (#62, spec/05 §4): options and the font judged once, so a width on
  # it costs the measurer's own work and a constant; every path gives the same answer;
  # every fault of the options comes at resolve time; every input answers a value.
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Macaw.Layers.Text
  alias Macaw.Layers.Text.{Estimate, Measurer}
  alias Macaw.Layers.Text.MeasurerTest.{Liar, Recorder}

  doctest Measurer

  # The reductions `fun` costs, counted as the library's other cost tests count them, on
  # its second call so that a first call's one-time work (a module load) is not counted.
  defp reductions(fun) do
    fun.()
    {:reductions, before} = Process.info(self(), :reductions)
    fun.()
    {:reductions, later} = Process.info(self(), :reductions)
    later - before
  end

  # The least of a few counts: the call's own cost, without a count's incidental noise.
  defp cost(fun), do: 1..5 |> Enum.map(fn _ -> reductions(fun) end) |> Enum.min()

  defp text, do: string(:printable, max_length: 40)
  defp font, do: member_of(["sans-serif", "Georgia, serif", "", "Inter"])
  defp size, do: one_of([integer(-5..60), float(min: -5.0, max: 60.0)])

  describe "every path" do
    @tag verifies: "text-resolve-paths"
    property "gives equal widths and equal lines" do
      check all(
              text <- text(),
              font <- font(),
              size <- size(),
              max_width <- one_of([integer(0..300), float(min: 0.0, max: 300.0)]),
              metrics <- member_of([Estimate, Recorder])
            ) do
        opts = if metrics == Estimate, do: [], else: [metrics: metrics]
        {:ok, measurer} = Text.measurer([font: font] ++ opts)
        own = metrics.width(text, font, size)

        widths = [
          Text.width(text, font, size, opts),
          Text.width(measurer, text, size),
          {:ok, own}
        ]

        widths = if opts == [], do: [Text.width(text, font, size) | widths], else: widths
        assert Enum.uniq(widths) == [{:ok, own}]

        assert Enum.uniq([
                 Text.wrap(text, font, size, max_width, opts),
                 Text.lines(measurer, text, size, max_width),
                 {:ok, metrics.lines(text, font, size, max_width)}
               ]) == [{:ok, metrics.lines(text, font, size, max_width)}]
      end
    end

    @tag verifies: "text-resolve-paths"
    test "a resolved measurer asks its measurer in its font, with the arguments as given" do
      {:ok, measurer} = Text.measurer(font: "Georgia, serif", metrics: Recorder)

      assert Text.width(measurer, "Wednesday", 11) == {:ok, 9}
      assert_received {:width, "Wednesday", "Georgia, serif", 11}

      assert Text.lines(measurer, "one two", 12, 40.5) == {:ok, ["one two|Georgia, serif"]}
      assert_received {:lines, "one two", "Georgia, serif", 12, 40.5}
    end

    @tag verifies: "text-resolve-paths"
    test "the faults of width/4 and wrap/5 are the same through the resolved path" do
      assert Text.width(:a, nil, "10", metrics: String, wide: 1) ==
               {:error,
                [
                  {[:text], {:type, :string}},
                  {[:font], {:type, :string}},
                  {[:size], {:type, :number}},
                  {[:wide], :unknown_key},
                  {[:metrics], {:type, :metrics}}
                ]}

      assert Text.wrap("a", "serif", 10, 10, metrics: Liar) ==
               {:error, [{[:metrics], {:bad_answer, :lines}}]}
    end
  end

  describe "faults" do
    @tag verifies: "text-resolve-faults"
    test "come at resolve time, every one at once" do
      assert Text.measurer([]) == {:error, [{[:font], :required}]}
      assert Text.measurer(font: :serif) == {:error, [{[:font], {:type, :string}}]}
      assert Text.measurer(:serif) == {:error, [{[:opts], {:type, :keyword}}]}
      assert Text.measurer(%{font: "serif"}) == {:error, [{[:opts], {:type, :keyword}}]}

      assert Text.measurer(font: 1, metrics: :no_such_module, wide: true) ==
               {:error,
                [
                  {[:font], {:type, :string}},
                  {[:wide], :unknown_key},
                  {[:metrics], {:type, :metrics}}
                ]}

      assert {:ok, %Measurer{metrics: Estimate, font: "serif"}} = Text.measurer(font: "serif")

      assert Text.format({[:font], :required}) == "font: is required"

      assert Text.format({[:measurer], {:type, :measurer}}) ==
               "measurer: must be a resolved measurer, from Macaw.Layers.Text.measurer/1"
    end

    @tag verifies: "text-resolve-faults"
    test "a call on a resolved measurer is at fault only in its own arguments or the answer" do
      {:ok, measurer} = Text.measurer(font: "serif")

      assert Text.width(measurer, :a, "1") ==
               {:error, [{[:text], {:type, :string}}, {[:size], {:type, :number}}]}

      assert Text.lines(measurer, "a", 1, nil) == {:error, [{[:max_width], {:type, :number}}]}

      assert Text.lines("serif", "a", 1, 2) ==
               {:error, [{[:measurer], {:type, :measurer}}]}

      {:ok, liar} = Text.measurer(font: "serif", metrics: Liar)
      assert Text.width(liar, "a", 1) == {:error, [{[:metrics], {:bad_answer, :width}}]}
      assert Text.lines(liar, "a", 1, 2) == {:error, [{[:metrics], {:bad_answer, :lines}}]}
    end

    @tag verifies: "text-resolve-faults"
    property "the options' faults are width/4's, and a resolved measurer answers a value" do
      option =
        one_of([
          tuple({constant(:metrics), member_of([Estimate, Recorder, Liar, String, :nope, 1])}),
          tuple({member_of([:wide, :size, :fonts]), integer()})
        ])

      check all(
              opts <- list_of(option, max_length: 3),
              font <- one_of([font(), integer(), constant(nil)]),
              text <- text(),
              size <- size()
            ) do
        resolved = Text.measurer([{:font, font} | opts])

        case Text.width(text, "serif", size, opts) do
          {:error, faults} when resolved == {:error, faults} ->
            assert is_binary(font)

          {:error, [{[:metrics], {:bad_answer, :width}}]} ->
            if is_binary(font),
              do: assert({:ok, _measurer} = resolved),
              else: assert(resolved == {:error, [{[:font], {:type, :string}}]})

          {:error, faults} ->
            font_faults = if is_binary(font), do: [], else: [{[:font], {:type, :string}}]
            assert resolved == {:error, font_faults ++ faults}

          {:ok, _width} ->
            if is_binary(font),
              do: assert({:ok, _measurer} = resolved),
              else: assert(resolved == {:error, [{[:font], {:type, :string}}]})
        end

        with {:ok, measurer} <- resolved do
          liar? = Keyword.get(opts, :metrics) == Liar

          for answer <- [
                Text.width(measurer, text, size),
                Text.lines(measurer, text, size, 100)
              ] do
            if liar?,
              do: assert({:error, [{[:metrics], {:bad_answer, _kind}}]} = answer),
              else: assert({:ok, _value} = answer)
          end
        end
      end
    end
  end

  describe "the cost" do
    # Measured 2026-11-18 (#62): width/4 cost 93 reductions to the estimate's 28 for
    # "Wednesday", about 0.94 µs to 0.59 µs, its options judged on every call; on a
    # resolved measurer the width costs the estimate's and 3, at every text length.
    @tag verifies: "text-resolve-cost"
    test "of a resolved width is the estimate's own and a small constant" do
      {:ok, measurer} = Text.measurer(font: "sans-serif")

      for n <- [0, 1, 9, 80, 2_000] do
        text = String.duplicate("W", n)
        estimate = cost(fn -> Estimate.width(text, "sans-serif", 11) end)
        resolved = cost(fn -> Text.width(measurer, text, 11) end)

        assert resolved <= estimate + 8,
               "#{n} graphemes: #{resolved} reductions resolved, #{estimate} the estimate's"
      end

      # The convenience judges its options per call: it stays dearer, and is not the path.
      text = "Wednesday"
      estimate = cost(fn -> Estimate.width(text, "sans-serif", 11) end)
      convenience = cost(fn -> Text.width(text, "sans-serif", 11, metrics: Estimate) end)
      resolved = cost(fn -> Text.width(measurer, text, 11) end)
      assert resolved < convenience, "#{resolved} resolved, #{convenience} through width/4"
      assert resolved <= estimate + 8
    end

    # Measured 2026-11-18: 8 reductions over the estimate's lines/4 for 2 lines, 166 for
    # 160, the check of each line answered.
    @tag verifies: "text-resolve-cost"
    test "of resolved lines is the estimate's own and a constant per line" do
      {:ok, measurer} = Text.measurer(font: "serif")

      for n <- [0, 1, 5, 20, 80] do
        text = Enum.map_join(1..n//1, " ", fn _ -> "wordy words" end)
        lines = length(Estimate.lines(text, "serif", 10, 50))
        estimate = cost(fn -> Estimate.lines(text, "serif", 10, 50) end)
        resolved = cost(fn -> Text.lines(measurer, text, 10, 50) end)

        assert resolved <= estimate + 10 + 2 * lines,
               "#{lines} lines: #{resolved} reductions resolved, #{estimate} the estimate's"
      end
    end
  end

  describe "every input answers" do
    @tag verifies: "text-resolve-values"
    property "a value or worded faults, never a raise" do
      {:ok, resolved} = Text.measurer(font: "serif")
      {:ok, liar} = Text.measurer(font: "serif", metrics: Liar)

      term =
        one_of([
          string(:printable, max_length: 12),
          integer(),
          float(),
          atom(:alphanumeric),
          constant(nil),
          constant(%{}),
          constant(resolved),
          constant(liar),
          list_of(integer(), max_length: 2),
          member_of([Recorder, Estimate, Liar])
        ])

      opts =
        one_of([
          term,
          list_of(
            one_of([
              tuple({constant(:font), term}),
              tuple({constant(:metrics), one_of([term, member_of([Recorder, Liar, Estimate])])}),
              tuple({atom(:alphanumeric), term})
            ]),
            max_length: 3
          )
        ])

      check all(
              first <- term,
              text <- term,
              size <- term,
              max_width <- term,
              opts <- opts
            ) do
        for answer <- [
              Text.measurer(opts),
              Text.width(first, text, size),
              Text.width(resolved, text, size),
              Text.lines(first, text, size, max_width),
              Text.lines(liar, text, size, max_width)
            ] do
          case answer do
            {:ok, _value} -> :ok
            {:error, [_ | _] = faults} -> Enum.each(faults, &assert(is_binary(Text.format(&1))))
          end
        end
      end
    end
  end
end
