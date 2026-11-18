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

  **A theme names the font measured.** `font/2` is a theme's `font_family` with one of its
  size slots (`font_size`, `label_size`, `title_size`, spec/04 §2.1), the font and size a
  text of that kind is set in, which `width/4` and `wrap/5` take as they are.

  **Errors are values** (spec/00 §3): every function answers `{:ok, value}` or
  `{:error, faults}`, every fault at once by path, and `format/1` words them. An argument
  of the wrong type is `{:type, type}` at its name (`[:text]`, `[:font]`, `[:size]`,
  `[:max_width]`, `[:theme]`); options that are no keyword list `{:type, :keyword}` at
  `[:opts]`, an option of no such name `:unknown_key` at it, and a `metrics:` that is no
  measurer `{:type, :metrics}` at `[:metrics]`. A measurer that answers no width (a
  number) or no lines (a list of strings) is `{:bad_answer, :width | :lines}` at
  `[:metrics]`.
  """

  alias Macaw.Layers.{Callback, Fault, Theme}
  alias Macaw.Layers.Text.Estimate

  @size_slots ["font_size", "label_size", "title_size"]

  @typedoc "A refusal: every fault with its path."
  @type error :: {:error, [Fault.t(), ...]}

  @typedoc "`metrics:`, the measurer: a module implementing `Macaw.Layers.Text.Metrics`."
  @type option :: {:metrics, module()}

  @doc "`Macaw.Layers.Text.Estimate`, the measurer used without `metrics:`."
  @spec default_metrics() :: module()
  def default_metrics, do: Estimate

  @doc """
  The width of `text` set in `font` at `size` pixels, by the measurer: `{:ok, width}`.

      iex> Macaw.Layers.Text.width("", "serif", 12)
      {:ok, 0.0}
      iex> Macaw.Layers.Text.width(:label, "serif", "12")
      {:error, [{[:text], {:type, :string}}, {[:size], {:type, :number}}]}
  """
  @spec width(String.t(), String.t(), number(), [option()]) :: {:ok, number()} | error()
  def width(text, font, size, opts \\ []) do
    faults = types(text: {text, :string}, font: {font, :string}, size: {size, :number})

    with {:ok, metrics} <- metrics(opts, faults) do
      answer(metrics.width(text, font, size), :width)
    end
  end

  @doc """
  The lines `text` wraps to set in `font` at `size` pixels within `max_width` pixels,
  broken at word boundaries by the measurer: `{:ok, lines}`.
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

    with {:ok, metrics} <- metrics(opts, faults) do
      answer(metrics.lines(text, font, size, max_width), :lines)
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
  A fault of this module as `path: words`, the kernel's reasons worded as everywhere
  (`Macaw.Layers.Fault.format/2`).

      iex> Macaw.Layers.Text.format({[:metrics], {:type, :metrics}})
      "metrics: must be a text measurer: a module implementing Macaw.Layers.Text.Metrics"
  """
  @spec format(Fault.t()) :: String.t()
  def format(fault), do: Fault.format(fault, root: "text", words: &words/1)

  defp words({:type, :metrics}),
    do: "must be a text measurer: a module implementing Macaw.Layers.Text.Metrics"

  defp words({:type, :theme}), do: "must be a theme, a Macaw.Layers.Theme"
  defp words({:bad_answer, :width}), do: "the measurer's width/3 answered no number"
  defp words({:bad_answer, :lines}), do: "the measurer's lines/4 answered no list of strings"
  defp words(reason), do: inspect(reason)

  # The measurer the options name, judged with the arguments' faults: every fault at once.
  defp metrics(opts, faults) do
    {metrics, option_faults} = options(opts)

    case faults ++ option_faults do
      [] -> {:ok, metrics}
      all -> {:error, all}
    end
  end

  defp options(opts) do
    if Keyword.keyword?(opts) do
      unknown = for {key, _} <- opts, key != :metrics, do: {[key], :unknown_key}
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
