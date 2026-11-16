defmodule Macaw.Layers.Fault do
  @moduledoc """
  A fault in a document, `{path, reason}`, and the one formatter that words it (spec/01 §3).

  The path runs from the document's root: atoms or strings for keys, non-negative integers
  for list positions. A key the document type does not know stays at its own spelling, a
  string. Every fault is reported, never just the first, ordered by path (`sort/1`).

  `format/2` words a fault as `path: words`. The kernel words its own reasons; any other is
  the document type's, given as `words:`:

      iex> Macaw.Layers.Fault.format({[:frames, "main", "wdth"], :unknown_key})
      "frames.main.wdth: is not a key of this node"
      iex> Macaw.Layers.Fault.format({[], {:newer_schema, 4, 3}}, root: "design")
      "design: needs schema v4, this is v3"

  The formatter is visualize's `Visualize.Chart.Validator.format/1` and the generic part of
  its wording, with the root's name and the type's own wording as options.
  """

  @typedoc "Where a fault is: keys and list positions from the document's root."
  @type path :: [atom() | String.t() | non_neg_integer()]

  @typedoc "A fault: where, and why."
  @type t :: {path(), reason :: term()}

  @typedoc "`format/2`'s options."
  @type option :: {:root, String.t()} | {:words, (term() -> String.t())}

  @doc "Faults ordered by path, keeping the given order of faults at one path."
  @spec sort([t()]) :: [t()]
  def sort(faults) when is_list(faults), do: Enum.sort_by(faults, &elem(&1, 0))

  @doc """
  A fault as `path: words`.

  Options:
  - `root:` the name of the empty path, `"document"` by default;
  - `words:` a function that words the reasons the kernel does not. Without one, such a
    reason is shown with `inspect/1`.
  """
  @spec format(t(), [option()]) :: String.t()
  def format({path, reason}, opts \\ []) do
    "#{format_path(path, opts)}: #{words(reason, Keyword.get(opts, :words, &inspect/1))}"
  end

  @doc """
  A path as a person reads it: keys joined by `.`, an index as `[i]`, and the empty path
  as the root's name.

      iex> Macaw.Layers.Fault.format_path([:marks, 0, :channels])
      "marks[0].channels"
      iex> Macaw.Layers.Fault.format_path([])
      "document"

  A path comes from input, so an element that is no name or index is shown as its term:

      iex> Macaw.Layers.Fault.format({[[nil], %{}], :unknown_key})
      "[nil].%{}: is not a key of this node"
  """
  @spec format_path(path(), [option()]) :: String.t()
  def format_path(path, opts \\ [])
  def format_path([], opts), do: Keyword.get(opts, :root, "document")

  def format_path(path, _opts) do
    Enum.reduce(path, "", fn
      i, acc when is_integer(i) -> "#{acc}[#{i}]"
      k, "" -> segment(k)
      k, acc -> "#{acc}.#{segment(k)}"
    end)
  end

  # A path comes from input, so an element that is not a name is shown as its term, never
  # interpolated: a list or a map in a path would raise.
  defp segment(k) when is_atom(k) or is_binary(k), do: to_string(k)
  defp segment(k), do: inspect(k)

  # The kernel's reasons first, so each is worded one way whatever the document type; any
  # other reason, a compound type with a part the kernel does not word included, whole to
  # the type's function.
  defp words(reason, type_words) do
    case kernel_words(reason) do
      {:ok, words} -> words
      :error -> type_words.(reason)
    end
  end

  defp kernel_words(:required), do: {:ok, "is required"}
  defp kernel_words(:unknown_key), do: {:ok, "is not a key of this node"}

  defp kernel_words(:key_spelling),
    do: {:ok, "is a name spelled like a key of this document; it would read back as the key"}

  defp kernel_words({:type, type}) do
    case type_words(type) do
      {:ok, words} -> {:ok, "must be #{words}"}
      :error -> :error
    end
  end

  defp kernel_words({:enum, allowed}) when is_list(allowed),
    do: {:ok, "must be one of #{list(allowed)}"}

  defp kernel_words({:unknown_atom, spelling}),
    do:
      {:ok,
       "#{inspect(spelling)} is not an atom this reader knows; an adopter's atoms are given " <>
         "in vocabulary:"}

  defp kernel_words({:newer_schema, needs, this}),
    do: {:ok, "needs schema v#{needs}, this is v#{this}"}

  defp kernel_words({:limit, :bytes, max, given}),
    do: {:ok, "is #{given} bytes; the limit bytes is #{max}"}

  defp kernel_words({:limit, :depth, max, given}),
    do: {:ok, "is nested #{given} deep; the limit depth is #{max}"}

  defp kernel_words({:limit, :items, max, given}),
    do: {:ok, "holds at least #{given} items; the limit items is #{max}"}

  defp kernel_words({:limit_value, default}),
    do:
      {:ok, "must be a positive integer up to the default #{default}, or {:raise, max} above it"}

  defp kernel_words({:limit_loosened, default}),
    do:
      {:ok,
       "is above the default #{default}; a host raises a limit only by saying so, {:raise, max}"}

  defp kernel_words({:limit_not_raised, default}),
    do:
      {:ok,
       "raises the limit to no more than its default #{default}; tighten it with a plain value"}

  defp kernel_words(:needs_data_scheme),
    do: {:ok, "allows data: types only with \"data\" among the schemes"}

  defp kernel_words(:needs_data_types),
    do: {:ok, "allows \"data\" only with the types it allows, as data: [...]"}

  defp kernel_words(:style_atom),
    do: {:ok, "is a bare atom, a style and not a color; write color(name) for a color"}

  defp kernel_words(:color_text),
    do:
      {:ok,
       "is text, and a string is never a color: read it with Macaw.Layers.Color.parse/1, " <>
         "or write ~RGB\"...\""}

  defp kernel_words({:unknown_color, name}),
    do: {:ok, "names #{inspect(name)}, which is not a color of this theme's table"}

  defp kernel_words({:unknown_ramp, name}),
    do: {:ok, "reads the ramp #{inspect(name)}, which is not one of the theme's ramps"}

  defp kernel_words({:unresolved_color, name}),
    do: {:ok, "names #{inspect(name)}, which this theme doesn't resolve to a literal color"}

  defp kernel_words(:not_data),
    do:
      {:ok,
       "is not data, so it has no digest: a function, a PID, a reference, a port or an " <>
         "improper list"}

  defp kernel_words({:duplicate_kind, kind, other}),
    do: {:ok, "declares the kind #{inspect(kind)}, which #{inspect(other)} declares too"}

  defp kernel_words({:json, message}), do: {:ok, "JSON does not parse: #{message}"}

  defp kernel_words({:unknown_tag, tag}),
    do: {:ok, "#{inspect(tag)} is not a tag this document reads"}

  defp kernel_words({:retired_tag, tag, why}), do: {:ok, "#{inspect(tag)} #{why}"}

  defp kernel_words({:unsafe, :font_family}),
    do:
      {:ok,
       "a font family may not hold <, >, /, ;, {, }, \\ or a control character, and closes every quote"}

  defp kernel_words({:unsafe, :class}), do: {:ok, "must be CSS class names separated by spaces"}
  defp kernel_words({:unsafe, :identifier}), do: {:ok, "must be one CSS identifier"}
  # A URL's fault never quotes it: it may carry a credential, or be meant to mislead
  # whoever reads the log (spec/01 §8).
  defp kernel_words({:url, :relative}), do: {:ok, "the URL is refused: it has no scheme"}

  defp kernel_words({:url, :malformed}),
    do:
      {:ok,
       "the URL is malformed: whitespace, a control character or a broken placeholder, or a data URL without a comma"}

  defp kernel_words({:url, :userinfo}),
    do: {:ok, "the URL is refused: it carries a user or a password before its host"}

  defp kernel_words({:url, :no_host}), do: {:ok, "the URL has no host"}

  defp kernel_words({:url, :scheme}),
    do: {:ok, "the URL's scheme is refused: this host does not allow it"}

  defp kernel_words({:url, :http}),
    do: {:ok, "the URL is refused: http is not allowed by this host; use https"}

  defp kernel_words({:url, :data_type}),
    do: {:ok, "the URL is refused: this host does not allow data of its type"}

  defp kernel_words({:url, :host}), do: {:ok, "the URL's host is not one this host allows"}

  defp kernel_words({:url, :subdomains}),
    do:
      {:ok,
       "the URL's {s} must stand in its host, with subdomains that are host labels, and subdomains need a {s}"}

  defp kernel_words(_reason), do: :error

  defp type_words(:string), do: {:ok, "a string"}
  defp type_words(:name), do: {:ok, "a name: a non-empty string"}
  defp type_words(:integer), do: {:ok, "an integer"}
  defp type_words(:non_neg_integer), do: {:ok, "a non-negative integer"}
  defp type_words(:pos_integer), do: {:ok, "a positive integer"}
  defp type_words(:number), do: {:ok, "a number"}
  defp type_words(:positive), do: {:ok, "a positive number"}
  defp type_words(:boolean), do: {:ok, "true or false"}
  defp type_words(:map), do: {:ok, "a map"}
  defp type_words(:list), do: {:ok, "a list"}
  defp type_words(:keyword), do: {:ok, "a keyword list"}

  defp type_words(:word),
    do: {:ok, "lower-case words: letters, digits and _, starting with a letter"}

  defp type_words(:color_value),
    do:
      {:ok,
       "a color value: color(name), ramp(name, t), {:series, i}, a literal " <>
         "%Macaw.Layers.Color{} or a transform of them"}

  defp type_words(:colors), do: {:ok, "a non-empty list of color values"}
  defp type_words(:color_name), do: {:ok, "a color's name: an atom or a non-empty string"}
  defp type_words(:unit), do: {:ok, "a number in 0..1"}
  defp type_words(:step), do: {:ok, "a step in 0..1000"}
  defp type_words(:host), do: {:ok, "a host, or \"*.domain\" for any host under the domain"}

  defp type_words(:term),
    do: {:ok, "a value with a document form: no function, PID, reference, port, tuple or struct"}

  defp type_words(:url_policy), do: {:ok, "a Macaw.Layers.Url.Policy"}
  defp type_words(:vocabulary), do: {:ok, "%{keys: [atom], atoms: [atom]}"}
  defp type_words(:vocabularies), do: {:ok, "a map from the store's types to vocabularies"}
  defp type_words(:fragment_type), do: {:ok, "a fragment type: a module with kinds/0"}

  defp type_words(:time), do: {:ok, "an ISO 8601 time in UTC"}
  defp type_words(:utf8), do: {:ok, "text in UTF-8"}
  defp type_words(:string_key), do: {:ok, "a string key, as JSON's are"}
  defp type_words(:url), do: {:ok, "a URL: its text, or its text and its subdomains"}
  defp type_words({:enum, allowed}) when is_list(allowed), do: {:ok, "one of #{list(allowed)}"}
  defp type_words({:list, t}), do: part(t, &"a list of #{&1}")
  defp type_words({:map, t}), do: part(t, &"a map from names to #{&1}")
  defp type_words({:node, kind}), do: {:ok, "a #{kind} node"}

  defp type_words({:one_of, types}) when is_list(types) do
    Enum.reduce_while(types, {:ok, []}, fn type, {:ok, acc} ->
      case type_words(type) do
        {:ok, words} -> {:cont, {:ok, [words | acc]}}
        :error -> {:halt, :error}
      end
    end)
    |> case do
      {:ok, words} -> {:ok, words |> Enum.reverse() |> Enum.join(" or ")}
      :error -> :error
    end
  end

  defp type_words(_type), do: :error

  defp part(type, wrap) do
    case type_words(type) do
      {:ok, words} -> {:ok, wrap.(words)}
      :error -> :error
    end
  end

  defp list(values), do: Enum.map_join(values, ", ", &inspect/1)
end
