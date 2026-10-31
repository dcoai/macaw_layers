defmodule Macaw.Layers.Untrusted do
  @moduledoc """
  The checks for untrusted text (spec/01 §8): a string a document holds that is written
  into CSS, SVG or a page holds only what its context can carry. Each document type says
  which of its strings these are, and judges them with these checks, so every type refuses
  the same strings as `{:unsafe, kind}` at their path.

      iex> Macaw.Layers.Untrusted.font_family?("Inter, 'Segoe UI', sans-serif")
      true
      iex> Macaw.Layers.Untrusted.font_family?("x; } body { color: red")
      false
      iex> Macaw.Layers.Untrusted.class?("critical wide")
      true
      iex> Macaw.Layers.Untrusted.identifier?("6x")
      false

  Ported from visualize's validator (its spec/14 §10.3).
  """

  @identifier "-?[_a-zA-Z][_a-zA-Z0-9-]*"

  @doc """
  Whether a string is a font family list: no `<`, `>`, `/`, `;`, `{`, `}`, `\\` or control
  character, and every quote closed. Commas, spaces and quotes stay, since a family list
  is `Inter, 'Segoe UI', sans-serif`; an unclosed quote would run past its declaration.
  """
  @spec font_family?(term()) :: boolean()
  def font_family?(family) when is_binary(family) do
    String.valid?(family) and not Regex.match?(~r/[<>\/;{}\\\x00-\x1f\x7f-\x9f]/u, family) and
      closed?(family, nil)
  end

  def font_family?(_other), do: false

  defp closed?(<<>>, open), do: open == nil
  defp closed?(<<q, rest::binary>>, nil) when q in [?', ?"], do: closed?(rest, q)
  defp closed?(<<q, rest::binary>>, q), do: closed?(rest, nil)
  defp closed?(<<_char, rest::binary>>, open), do: closed?(rest, open)

  @doc """
  Whether a string is one or more CSS class names separated by spaces, each
  `-?[_a-zA-Z][_a-zA-Z0-9-]*`.
  """
  @spec class?(term()) :: boolean()
  def class?(class) when is_binary(class),
    do: Regex.match?(~r/\A#{@identifier}( +#{@identifier})*\z/, class)

  def class?(_other), do: false

  @doc "Whether a string is one CSS identifier, `-?[_a-zA-Z][_a-zA-Z0-9-]*`."
  @spec identifier?(term()) :: boolean()
  def identifier?(name) when is_binary(name), do: Regex.match?(~r/\A#{@identifier}\z/, name)
  def identifier?(_other), do: false

  @doc """
  The fault for a string at `path` that the check of `kind` refuses, or none:
  `[{path, {:unsafe, kind}}]` or `[]`. `kind` is `:font_family`, `:class` or `:identifier`.

      iex> Macaw.Layers.Untrusted.check(:class, "a\\" onload=\\"x", [:styles, "s", :class])
      [{[:styles, "s", :class], {:unsafe, :class}}]
  """
  @spec check(:font_family | :class | :identifier, term(), Macaw.Layers.Fault.path()) ::
          [Macaw.Layers.Fault.t()]
  def check(kind, value, path) do
    safe? =
      case kind do
        :font_family -> font_family?(value)
        :class -> class?(value)
        :identifier -> identifier?(value)
      end

    if safe?, do: [], else: [{path, {:unsafe, kind}}]
  end
end
