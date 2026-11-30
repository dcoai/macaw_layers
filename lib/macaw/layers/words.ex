defmodule Macaw.Layers.Words do
  @moduledoc """
  The words for macaw_layers' own fault reasons (spec/01 §3): limits, URLs, unsafe text,
  colors, tags and stores, and its own leaf types inside `{:type, type}`.

  `Macaw.Base.Fault` words the general reasons every package shares and takes a package's
  words as `words:`, tried first. This is layers' function for that option:

      iex> Macaw.Base.Fault.format({[:bytes], {:limit, :bytes, 10, 12}}, words: &Macaw.Layers.Words.words/1)
      "bytes: is 12 bytes; the limit bytes is 10"
      iex> Macaw.Base.Fault.format({[:fill], {:type, {:list, :color_value}}}, words: &Macaw.Layers.Words.words/1)
      "fill: must be a list of a color value: color(name), ramp(name, t), {:series, i}, a literal %Macaw.Layers.Color{} or a transform of them"

  `words/1` answers `nil` for a reason that isn't layers' own, a general one included, so
  base words it.
  """

  alias Macaw.Base.Fault

  @doc "A layers reason's words, or `nil` for a reason that isn't layers' own."
  @spec words(term()) :: String.t() | nil
  def words({:type, type}) do
    if Fault.type_words(type) do
      # Base's own type, worded by base.
      nil
    else
      case Fault.type_words(type, &leaf/1) do
        nil -> nil
        words -> "must be " <> words
      end
    end
  end

  def words({:limit, :bytes, max, given}), do: "is #{given} bytes; the limit bytes is #{max}"

  def words({:limit, :depth, max, given}),
    do: "is nested #{given} deep; the limit depth is #{max}"

  def words({:limit, :items, max, given}),
    do: "holds at least #{given} items; the limit items is #{max}"

  def words({:limit_value, default}),
    do: "must be a positive integer up to the default #{default}, or {:raise, max} above it"

  def words({:limit_loosened, default}),
    do: "is above the default #{default}; a host raises a limit only by saying so, {:raise, max}"

  def words({:limit_not_raised, default}),
    do: "raises the limit to no more than its default #{default}; tighten it with a plain value"

  def words(:needs_data_scheme), do: "allows data: types only with \"data\" among the schemes"

  def words(:needs_data_types),
    do: "allows \"data\" only with the types it allows, as data: [...]"

  def words(:style_atom),
    do: "is a bare atom, a style and not a color; write color(name) for a color"

  def words(:color_text),
    do:
      "is text, and a string is never a color: read it with Macaw.Layers.Color.parse/1, " <>
        "or write ~RGB\"...\""

  def words({:unknown_color, name}),
    do: "names #{inspect(name)}, which is not a color of this theme's table"

  def words({:unknown_ramp, name}),
    do: "reads the ramp #{inspect(name)}, which is not one of the theme's ramps"

  def words({:unresolved_color, name}),
    do: "names #{inspect(name)}, which this theme doesn't resolve to a literal color"

  def words({:duplicate_kind, kind, other}),
    do: "declares the kind #{inspect(kind)}, which #{inspect(other)} declares too"

  def words({:unknown_tag, tag}), do: "#{inspect(tag)} is not a tag this document reads"
  def words({:retired_tag, tag, why}), do: "#{inspect(tag)} #{why}"

  def words({:unsafe, :font_family}),
    do:
      "a font family may not hold <, >, /, ;, {, }, \\ or a control character, and closes every quote"

  def words({:unsafe, :class}), do: "must be CSS class names separated by spaces"
  def words({:unsafe, :identifier}), do: "must be one CSS identifier"
  # A URL's fault never quotes it: it may carry a credential, or be meant to mislead
  # whoever reads the log (spec/01 §8).
  def words({:url, :relative}), do: "the URL is refused: it has no scheme"

  def words({:url, :malformed}),
    do:
      "the URL is malformed: whitespace, a control character or a broken placeholder, or a data URL without a comma"

  def words({:url, :userinfo}),
    do: "the URL is refused: it carries a user or a password before its host"

  def words({:url, :no_host}), do: "the URL has no host"
  def words({:url, :scheme}), do: "the URL's scheme is refused: this host does not allow it"
  def words({:url, :http}), do: "the URL is refused: http is not allowed by this host; use https"

  def words({:url, :data_type}),
    do: "the URL is refused: this host does not allow data of its type"

  def words({:url, :host}), do: "the URL's host is not one this host allows"

  def words({:url, :subdomains}),
    do:
      "the URL's {s} must stand in its host, with subdomains that are host labels, and subdomains need a {s}"

  def words(_reason), do: nil

  # Layers' own leaf types, worded inside base's compounds (`Fault.type_words/2`).
  defp leaf(:color_value),
    do:
      "a color value: color(name), ramp(name, t), {:series, i}, a literal " <>
        "%Macaw.Layers.Color{} or a transform of them"

  defp leaf(:colors), do: "a non-empty list of color values"
  defp leaf(:color_name), do: "a color's name: an atom or a non-empty string"
  defp leaf(:unit), do: "a number in 0..1"
  defp leaf(:step), do: "a step in 0..1000"
  defp leaf(:host), do: "a host, or \"*.domain\" for any host under the domain"
  defp leaf(:url_policy), do: "a Macaw.Layers.Url.Policy"
  defp leaf(:vocabulary), do: "%{keys: [atom], atoms: [atom]}"
  defp leaf(:vocabularies), do: "a map from the store's types to vocabularies"
  defp leaf(:fragment_type), do: "a fragment type: a module with kinds/0"
  defp leaf(:url), do: "a URL: its text, or its text and its subdomains"
  defp leaf(_type), do: nil
end
