defmodule Macaw.Layers.WordsTest do
  # Layers' own reasons and leaf types (spec/01 §3), worded by `Macaw.Layers.Words` through
  # macaw_base's formatter, as the kernel's table worded them before the split.
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Macaw.Base.Fault
  alias Macaw.Layers.Words

  doctest Words

  defp words(reason) do
    Fault.format({[:k], reason}, words: &Words.words/1) |> String.replace_prefix("k: ", "")
  end

  @tag verifies: "kernel-faults-words"
  test "every layers reason, as spec/01 §3's table says" do
    assert words({:limit, :bytes, 10, 12}) == "is 12 bytes; the limit bytes is 10"
    assert words({:limit, :depth, 64, 65}) == "is nested 65 deep; the limit depth is 64"
    assert words({:limit, :items, 5, 6}) == "holds at least 6 items; the limit items is 5"

    assert words({:limit_value, 64}) ==
             "must be a positive integer up to the default 64, or {:raise, max} above it"

    assert words({:limit_loosened, 64}) ==
             "is above the default 64; a host raises a limit only by saying so, {:raise, max}"

    assert words({:limit_not_raised, 64}) ==
             "raises the limit to no more than its default 64; tighten it with a plain value"

    assert words(:needs_data_scheme) == ~s(allows data: types only with "data" among the schemes)

    assert words(:needs_data_types) ==
             ~s(allows "data" only with the types it allows, as data: [...])

    assert words(:style_atom) ==
             "is a bare atom, a style and not a color; write color(name) for a color"

    assert words(:color_text) =~ "a string is never a color"
    assert words({:unknown_color, :brand}) =~ "names :brand, which is not a color"
    assert words({:unknown_ramp, :heat}) =~ "reads the ramp :heat"
    assert words({:unresolved_color, :ink}) =~ "names :ink, which this theme doesn't resolve"
    assert words({:unknown_tag, "$x"}) == ~s("$x" is not a tag this document reads)
    assert words({:retired_tag, "$old", "was removed"}) == ~s("$old" was removed)

    assert words({:duplicate_kind, :panel, Layout}) ==
             "declares the kind :panel, which Layout declares too"

    assert words({:unsafe, :class}) == "must be CSS class names separated by spaces"
    assert words({:unsafe, :identifier}) == "must be one CSS identifier"
    assert words({:unsafe, :font_family}) =~ "a font family may not hold"
    assert words({:url, :http}) =~ "http is not allowed by this host"
  end

  @tag verifies: "kernel-faults-words"
  test "layers' leaf types read whole, alone and inside base's compounds" do
    for {type, expected} <- [
          color_value: "a color value: color(name)",
          colors: "a non-empty list of color values",
          color_name: "a color's name: an atom or a non-empty string",
          unit: "a number in 0..1",
          step: "a step in 0..1000",
          host: "a host, or \"*.domain\"",
          url: "a URL: its text, or its text and its subdomains",
          url_policy: "a Macaw.Layers.Url.Policy",
          vocabulary: "%{keys: [atom], atoms: [atom]}",
          vocabularies: "a map from the store's types to vocabularies",
          fragment_type: "a fragment type: a module with kinds/0"
        ] do
      assert words({:type, type}) =~ "must be #{expected}"
    end

    assert words({:type, {:list, :color_value}}) =~ "must be a list of a color value"

    assert words({:type, {:one_of, [:string, :url_policy]}}) ==
             "must be a string or a Macaw.Layers.Url.Policy"
  end

  @tag verifies: "kernel-faults-words"
  test "a general reason is base's, not layers': Words answers nil for it" do
    for reason <- [:required, :unknown_key, {:enum, [:a]}, {:type, :string}, :not_data],
        do: assert(Words.words(reason) == nil)

    assert Words.words({:type, {:list, :integer}}) == nil
    assert Words.words({:type, :shape}) == nil
    assert words({:type, :string}) == "must be a string"
  end

  @tag verifies: "kernel-faults-words"
  property "layers' formatting words any reason, never a raise" do
    check all(reason <- term()) do
      assert is_binary(Fault.format({[:k], reason}, words: &Words.words/1))
    end
  end
end
