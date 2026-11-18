defmodule Macaw.Layers.Text.Estimate do
  @moduledoc """
  The estimating measurer (spec/05 §2): 0.6 em per grapheme, whatever the font, from
  visualize's `Visualize.Chart.Text.width/2`.

      iex> Macaw.Layers.Text.Estimate.width("Wednesday", "sans-serif", 11)
      59.4
      iex> Macaw.Layers.Text.Estimate.lines("one two three", "sans-serif", 10, 50)
      ["one two", "three"]

  `width(text, font, size) = 0.6 × size × String.length(text)`, the number visualize's
  estimate and macaw_frame's `Macaw.Draw.Text.width/2` give for the text at that size, so
  a layout moving onto the seam keeps its numbers. No font is read: a wide glyph runs over
  the estimate. It is `Macaw.Layers.Text`'s default measurer.

  `lines/4` breaks at word boundaries: each line of the text (a newline always breaks) is
  its words, separated by whitespace, set greedily, one space apart, as many to a line as
  fit `max_width` by `width/3`. A word wider than `max_width` stands alone on its line,
  never cut, and a line holding no word is `""`.

  Both answer a value on any input: an argument of the wrong type is `{:type, type}` at
  its name (`[:text]`, `[:font]`, `[:size]`, `[:max_width]`), every one at once.
  """

  @behaviour Macaw.Layers.Text.Metrics

  @em 0.6

  @typedoc "A refusal: every fault with its path."
  @type error :: {:error, [Macaw.Layers.Fault.t(), ...]}

  @doc "`0.6`, the advance per grapheme in ems."
  @spec em() :: float()
  def em, do: @em

  @doc "The estimated width of `text` at `size` pixels: `0.6 × size × String.length(text)`."
  @impl true
  @spec width(String.t(), String.t(), number()) :: float() | error()
  def width(text, font, size) when is_binary(text) and is_binary(font) and is_number(size),
    do: @em * size * String.length(text)

  def width(text, font, size),
    do: types(text: {text, :string}, font: {font, :string}, size: {size, :number})

  @doc """
  The lines `text` wraps to at `size` pixels within `max_width` pixels, broken at word
  boundaries by `width/3`.
  """
  @impl true
  @spec lines(String.t(), String.t(), number(), number()) :: [String.t()] | error()
  def lines(text, font, size, max_width)
      when is_binary(text) and is_binary(font) and is_number(size) and is_number(max_width) do
    text
    |> String.split(["\r\n", "\n"])
    |> Enum.flat_map(&fill(String.split(&1), font, size, max_width))
  end

  def lines(text, font, size, max_width),
    do:
      types(
        text: {text, :string},
        font: {font, :string},
        size: {size, :number},
        max_width: {max_width, :number}
      )

  # A line's words set greedily: a word joins the open line while the line still fits.
  defp fill([], _font, _size, _max_width), do: [""]

  defp fill([first | words], font, size, max_width) do
    {open, done} =
      Enum.reduce(words, {first, []}, fn word, {open, done} ->
        joined = open <> " " <> word

        if width(joined, font, size) <= max_width,
          do: {joined, done},
          else: {word, [open | done]}
      end)

    Enum.reverse([open | done])
  end

  defp types(args) do
    {:error,
     for({name, {value, type}} <- args, not type?(value, type), do: {[name], {:type, type}})}
  end

  defp type?(value, :string), do: is_binary(value)
  defp type?(value, :number), do: is_number(value)
end
