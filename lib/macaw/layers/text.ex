defmodule Macaw.Layers.Text do
  @moduledoc """
  Text measured through the seam (spec/05): its width, the lines it wraps to, and the
  font a theme names for it.

      iex> Macaw.Layers.Text.width("Wednesday", "sans-serif", 11)
      {:ok, 59.4}
      iex> Macaw.Layers.Text.wrap("one two three", "sans-serif", 10, 50)
      {:ok, ["one two", "three"]}
      iex> {:ok, theme} = Macaw.Layers.Theme.new([])
      iex> Macaw.Layers.Text.font(theme, :label_size)
      {:ok, {"sans-serif", 12}}

  **The measurer is passed in**, as `metrics:`, a module implementing
  `Macaw.Layers.Text.Metrics`; without one it is `Macaw.Layers.Text.Estimate`. Nothing is
  configured: a library reads no application environment (macaw_compose spec/00 §4.4,
  rule 3), so the caller that lays a text out says what measures it.

  **Resolve once, then measure.** `measurer/1` judges the options and the font once and
  answers a `Macaw.Layers.Text.Measurer`; `width/3` and `lines/4` on it cost the
  measurer's own work and a constant, so a caller measuring many texts resolves first.
  `width/4` and `wrap/5` are the conveniences, defined through it, with the same answers.

      iex> {:ok, measurer} = Macaw.Layers.Text.measurer(font: "sans-serif")
      iex> Macaw.Layers.Text.width(measurer, "Wednesday", 11)
      {:ok, 59.4}

  **A theme names the font measured.** `font/2` is a theme's `font_family` with one of its
  size slots (`font_size`, `label_size`, `title_size`, spec/04 §2.1), the font and size a
  text of that kind is set in, which `width/4` and `wrap/5` take as they are.

  **Errors are values** (spec/00 §3): every function answers `{:ok, value}` or
  `{:error, faults}`, every fault at once by path, and `format/1` words them. An argument
  of the wrong type is `{:type, type}` at its name (`[:text]`, `[:font]`, `[:size]`,
  `[:max_width]`, `[:theme]`), a first argument of `lines/4` that is no resolved
  measurer `{:type, :measurer}` at `[:measurer]`, and a missing `font:` of `measurer/1`
  `:required` at `[:font]`; options that are no keyword list `{:type, :keyword}` at
  `[:opts]`, an option of no such name `:unknown_key` at it, and a `metrics:` that is no
  measurer `{:type, :metrics}` at `[:metrics]`. A measurer that answers no width (a
  number) or no lines (a list of strings) is `{:bad_answer, :width | :lines}` at
  `[:metrics]`.
  """

  alias Macaw.Base.{Callback, Fault}
  alias Macaw.Layers.Theme
  alias Macaw.Layers.Text.{Estimate, Measurer}

  @size_slots ["font_size", "label_size", "title_size"]

  @typedoc "A refusal: every fault with its path."
  @type error :: {:error, [Fault.t(), ...]}

  @typedoc "`metrics:`, the measurer: a module implementing `Macaw.Layers.Text.Metrics`."
  @type option :: {:metrics, module()}

  @doc "`Macaw.Layers.Text.Estimate`, the measurer used without `metrics:`."
  @spec default_metrics() :: module()
  def default_metrics, do: Estimate

  @doc """
  A resolved measurer: the measurer and the font its texts are set in, judged once, so
  that `width/3` and `lines/4` on it cost the measurer's own work and a constant.
  `{:ok, measurer}` or every fault at once.

  `font:` is required, a CSS font-family string (a theme's, `font/2`); `metrics:` is the
  measurer, `default_metrics/0` without it. Every fault comes here, never at a later call:
  a missing font is `:required` at `[:font]`, one that is no string `{:type, :string}`
  there, and the options' faults are `width/4`'s.

      iex> {:ok, measurer} = Macaw.Layers.Text.measurer(font: "sans-serif")
      iex> Macaw.Layers.Text.lines(measurer, "one two three", 10, 50)
      {:ok, ["one two", "three"]}
      iex> Macaw.Layers.Text.measurer(metrics: :nope)
      {:error, [{[:font], :required}, {[:metrics], {:type, :metrics}}]}
  """
  @spec measurer([{:font, String.t()} | option()]) :: {:ok, Measurer.t()} | error()
  def measurer(opts) do
    {metrics, option_faults} = options(opts, [:font, :metrics])

    {font, font_faults} =
      case Keyword.keyword?(opts) and Keyword.fetch(opts, :font) do
        {:ok, font} when is_binary(font) -> {font, []}
        {:ok, _other} -> {nil, [{[:font], {:type, :string}}]}
        :error -> {nil, [{[:font], :required}]}
        false -> {nil, []}
      end

    resolved(font_faults ++ option_faults, metrics, font)
  end

  @doc """
  The width of `text` at `size` pixels: `{:ok, width}`, by the measurer's `width/3`.

  On a resolved measurer (`measurer/1`), `width(measurer, text, size)` is in the
  measurer's font, and costs the measurer's own work and a constant. Otherwise
  `width(text, font, size, opts \\\\ [])` is the convenience, set in `font`, judging its
  options on each call and then measuring through the measurer they resolve to, with the
  same answer.

      iex> Macaw.Layers.Text.width("", "serif", 12)
      {:ok, 0.0}
      iex> Macaw.Layers.Text.width(:label, "serif", "12")
      {:error, [{[:text], {:type, :string}}, {[:size], {:type, :number}}]}
  """
  @spec width(Measurer.t(), String.t(), number()) :: {:ok, number()} | error()
  @spec width(String.t(), String.t(), number()) :: {:ok, number()} | error()
  def width(%Measurer{metrics: metrics, font: font}, text, size)
      when is_binary(text) and is_number(size),
      do: answer(metrics.width(text, font, size), :width)

  def width(%Measurer{}, text, size),
    do: {:error, types(text: {text, :string}, size: {size, :number})}

  def width(text, font, size), do: width(text, font, size, [])

  @spec width(String.t(), String.t(), number(), [option()]) :: {:ok, number()} | error()
  def width(text, font, size, opts) do
    faults = types(text: {text, :string}, font: {font, :string}, size: {size, :number})
    {metrics, option_faults} = options(opts, [:metrics])

    with {:ok, measurer} <- resolved(faults ++ option_faults, metrics, font) do
      width(measurer, text, size)
    end
  end

  @doc """
  The lines `text` wraps to at `size` pixels within `max_width` pixels on a resolved
  measurer (`measurer/1`), in its font, broken at word boundaries by its `lines/4`:
  `{:ok, lines}`. It costs the measurer's own work, and a check of each line it answers.
  A first argument that is no resolved measurer is `{:type, :measurer}` at `[:measurer]`.
  """
  @spec lines(Measurer.t(), String.t(), number(), number()) :: {:ok, [String.t()]} | error()
  def lines(%Measurer{metrics: metrics, font: font}, text, size, max_width)
      when is_binary(text) and is_number(size) and is_number(max_width),
      do: answer(metrics.lines(text, font, size, max_width), :lines)

  def lines(measurer, text, size, max_width) do
    faults =
      if is_struct(measurer, Measurer), do: [], else: [{[:measurer], {:type, :measurer}}]

    {:error,
     faults ++
       types(text: {text, :string}, size: {size, :number}, max_width: {max_width, :number})}
  end

  @doc """
  The lines `text` wraps to set in `font` at `size` pixels within `max_width` pixels,
  broken at word boundaries by the measurer: `{:ok, lines}`. The convenience of `lines/4`,
  judging its options on each call and then wrapping through the measurer they resolve
  to, with the same answer.
  """
  @spec wrap(String.t(), String.t(), number(), number(), [option()]) ::
          {:ok, [String.t()]} | error()
  def wrap(text, font, size, max_width, opts \\ []) do
    faults =
      types(
        text: {text, :string},
        font: {font, :string},
        size: {size, :number},
        max_width: {max_width, :number}
      )

    {metrics, option_faults} = options(opts, [:metrics])

    with {:ok, measurer} <- resolved(faults ++ option_faults, metrics, font) do
      lines(measurer, text, size, max_width)
    end
  end

  @doc """
  The font a theme sets a text of one size slot in: `{:ok, {font_family, size}}`. The slot
  is `font_size`, `label_size` or `title_size`, its atom or its string; any other is
  `{:enum, slots}` at `[:slot]`, and a theme that is none `{:type, :theme}` at `[:theme]`.
  """
  @spec font(Theme.t(), atom() | String.t()) :: {:ok, {String.t(), number()}} | error()
  def font(%Theme{} = theme, slot) when is_atom(slot) or is_binary(slot) do
    name = to_string(slot)

    # Read through the theme's one door (spec/04 §3.1), as every reader of a theme does.
    with true <- name in @size_slots,
         {:ok, family} <- Theme.resolve(theme, "font_family", :literal),
         {:ok, size} <- Theme.resolve(theme, name, :literal) do
      {:ok, {family, size}}
    else
      false -> {:error, [{[:slot], {:enum, @size_slots}}]}
      {:error, _faults} = error -> error
    end
  end

  def font(theme, slot) do
    theme_faults = if is_struct(theme, Theme), do: [], else: [{[:theme], {:type, :theme}}]

    slot_faults =
      if is_atom(slot) or is_binary(slot), do: [], else: [{[:slot], {:enum, @size_slots}}]

    {:error, theme_faults ++ slot_faults}
  end

  @doc """
  A fault of this module as `path: words`: its own reasons, then layers'
  (`Macaw.Layers.Words`), then the general ones as everywhere (`Macaw.Base.Fault.format/2`).

      iex> Macaw.Layers.Text.format({[:metrics], {:type, :metrics}})
      "metrics: must be a text measurer: a module implementing Macaw.Layers.Text.Metrics"
  """
  @spec format(Fault.t()) :: String.t()
  def format(fault),
    do: Fault.format(fault, root: "text", words: [&words/1, &Macaw.Layers.Words.words/1])

  defp words({:type, :metrics}),
    do: "must be a text measurer: a module implementing Macaw.Layers.Text.Metrics"

  defp words({:type, :theme}), do: "must be a theme, a Macaw.Layers.Theme"

  defp words({:type, :measurer}),
    do: "must be a resolved measurer, from Macaw.Layers.Text.measurer/1"

  defp words({:bad_answer, :width}), do: "the measurer's width/3 answered no number"
  defp words({:bad_answer, :lines}), do: "the measurer's lines/4 answered no list of strings"
  defp words(_reason), do: nil

  # The measurer resolved when nothing is at fault: every fault at once otherwise.
  defp resolved([], metrics, font), do: {:ok, %Measurer{metrics: metrics, font: font}}
  defp resolved(faults, _metrics, _font), do: {:error, faults}

  # The measurer the options name, with the options' faults: an option not `allowed` is
  # of no such name.
  defp options(opts, allowed) do
    if Keyword.keyword?(opts) do
      unknown = for {key, _} <- opts, key not in allowed, do: {[key], :unknown_key}
      metrics = Keyword.get(opts, :metrics, Estimate)

      if measurer?(metrics),
        do: {metrics, unknown},
        else: {nil, unknown ++ [{[:metrics], {:type, :metrics}}]}
    else
      {nil, [{[:opts], {:type, :keyword}}]}
    end
  end

  defp measurer?(module),
    do:
      is_atom(module) and Code.ensure_loaded?(module) and
        Callback.exported?(module, :width, 3) and Callback.exported?(module, :lines, 4)

  defp answer(width, :width) when is_number(width), do: {:ok, width}

  defp answer(lines, :lines) when is_list(lines) do
    if Enum.all?(lines, &is_binary/1), do: {:ok, lines}, else: bad(:lines)
  end

  defp answer(_other, kind), do: bad(kind)

  defp bad(kind), do: {:error, [{[:metrics], {:bad_answer, kind}}]}

  defp types(args),
    do: for({name, {value, type}} <- args, not type?(value, type), do: {[name], {:type, type}})

  defp type?(value, :string), do: is_binary(value)
  defp type?(value, :number), do: is_number(value)
end
