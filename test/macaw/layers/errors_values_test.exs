defmodule Macaw.Layers.ErrorsValuesTest do
  # Errors are values (#31, #35, spec/00 §3): the readers of untrusted input answer a value
  # over generated malformed input, never a raise, and every fault they give is worded.
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Macaw.Layers.{Bundle, Document, Fault, Form}
  alias Macaw.Layers.Theme.Document, as: ThemeDocument
  alias Macaw.Layers.Url.Policy

  # A document's JSON-shaped content: what a file from elsewhere can hold, tags and the
  # stamp among its keys.
  defp json_term do
    leaf =
      one_of([
        constant(nil),
        boolean(),
        integer(),
        float(),
        string(:printable, max_length: 8),
        member_of(["#fff", "default", "series_1", "2026-10-29T00:00:00Z", "https://a.example/"])
      ])

    key =
      one_of([
        string(:alphanumeric, max_length: 6),
        member_of(~w($version $atom $rgb $ramp $color $url $time $use $var $$x theme name
                     series ramps colors styles defaults provenance entries snapshot id
                     fragment store exported_at version))
      ])

    tree(leaf, fn child ->
      one_of([list_of(child, max_length: 4), map_of(key, child, max_length: 4)])
    end)
  end

  # A map form JSON could not hold, as a caller can hand one over: atom and other keys
  # beside the strings, and strings that are not UTF-8 (#45).
  defp map_form_term do
    leaf =
      one_of([
        constant(nil),
        integer(),
        string(:printable, max_length: 6),
        binary(max_length: 6),
        member_of([<<0xFF>>, <<0xC3>>, "é", "$atom"])
      ])

    key =
      one_of([
        string(:alphanumeric, max_length: 6),
        member_of(~w($version $atom $rgb $color $url $$x name series colors styles)),
        atom(:alphanumeric),
        member_of([:name, :series, :"$atom", :"$version", 1, <<0xFF>>])
      ])

    tree(leaf, fn child ->
      one_of([list_of(child, max_length: 4), map_of(key, child, max_length: 4)])
    end)
  end

  # A map form holding terms no document holds, as a caller can hand one over: structs,
  # tuples, functions, PIDs, references, ports and improper lists among JSON's values (#37).
  defp foreign_term do
    one_of([
      constant(~U[2026-01-01 00:00:00Z]),
      constant(~D[2026-01-01]),
      constant(URI.parse("https://a.example/")),
      constant(MapSet.new([1])),
      constant(elem(Macaw.Layers.Url.new("https://a.example/"), 1)),
      map(list_of(integer(), max_length: 3), &List.to_tuple/1),
      constant(&Function.identity/1),
      constant(self()),
      constant(make_ref()),
      constant(hd(Port.list())),
      constant([1 | 2]),
      constant(["a", "b" | "c"])
    ])
  end

  defp foreign_form do
    leaf =
      one_of([
        constant(nil),
        boolean(),
        integer(),
        string(:printable, max_length: 6),
        foreign_term()
      ])

    key =
      one_of([
        string(:alphanumeric, max_length: 6),
        member_of(~w($version $atom $rgb $color $url $time $ramp $$x name series colors styles))
      ])

    child =
      tree(leaf, fn child ->
        one_of([list_of(child, max_length: 4), map_of(key, child, max_length: 4)])
      end)

    map_of(key, child, max_length: 4)
  end

  defp foreign?(term) when is_list(term) do
    List.improper?(term) or Enum.any?(term, &foreign?/1)
  end

  defp foreign?(term) when is_map(term) and not is_struct(term),
    do: Enum.any?(term, fn {_k, v} -> foreign?(v) end)

  defp foreign?(term),
    do: not (is_nil(term) or is_boolean(term) or is_number(term) or is_binary(term))

  defp input do
    one_of([
      map(json_term(), &JSON.encode!/1),
      json_term(),
      map_form_term(),
      binary(max_length: 40),
      member_of(["{", "[1,", ~s({"$version": 99}), ~s({"$version": "x"}), "null", ""])
    ])
  end

  defp junk do
    leaf =
      one_of([
        constant(nil),
        integer(),
        atom(:alphanumeric),
        string(:alphanumeric, max_length: 4),
        member_of([:keys, :atoms, :bytes, :items, ThemeDocument, Bundle])
      ])

    tree(leaf, fn child ->
      one_of([list_of(child, max_length: 3), map_of(leaf, child, max_length: 3)])
    end)
  end

  defp option(:urls), do: one_of([junk(), constant(Policy.new!(schemes: ["https"]))])
  defp option(_key), do: junk()

  # A term to digest: data, and every kind of term that is not.
  defp any_term do
    leaf =
      one_of([
        integer(),
        float(),
        atom(:alphanumeric),
        binary(max_length: 4),
        bitstring(max_length: 9),
        constant(self()),
        constant(make_ref()),
        constant(&Function.identity/1),
        constant([1 | 2])
      ])

    tree(leaf, fn child ->
      one_of([
        list_of(child, max_length: 3),
        map(list_of(child, max_length: 3), &List.to_tuple/1),
        map_of(child, child, max_length: 3)
      ])
    end)
  end

  defp value?({:ok, _value}), do: true
  defp value?({:error, [_ | _] = faults}), do: Enum.all?(faults, &is_binary(Fault.format(&1)))
  defp value?(_other), do: false

  @tag verifies: "layers-errors-values"
  property "Form.read/3 answers a value over any input and options" do
    check all(given <- input(), opts <- list_of(option_pair(), max_length: 3)) do
      assert value?(Form.read(given, ThemeDocument, opts))
    end
  end

  @tag verifies: "forms-string-keys"
  property "Form.from_map/3 answers a value over map forms with atom keys and bytes that are not UTF-8" do
    check all(given <- map_form_term(), opts <- list_of(option_pair(), max_length: 2)) do
      assert value?(Form.from_map(given, ThemeDocument, opts))
    end
  end

  @tag verifies: "forms-map-form-terms"
  property "Form.from_map/3 and read/3 refuse a map form holding a term no document holds" do
    check all(given <- foreign_form()) do
      results = [
        Form.from_map(given, ThemeDocument),
        Form.from_map(given, Macaw.Layers.Test.Design),
        Form.read(given, ThemeDocument)
      ]

      for result <- results do
        assert value?(result)
        if foreign?(given), do: assert(match?({:error, _faults}, result))
      end
    end
  end

  @tag verifies: "forms-utf8"
  property "Form.to_json/3 answers a value over terms with atom keys and bytes that are not UTF-8" do
    check all(
            given <- one_of([map_form_term(), any_term()]),
            opts <- list_of(option_pair(), max_length: 2)
          ) do
      assert value?(Form.to_json(given, ThemeDocument, opts))
    end
  end

  @tag verifies: "layers-errors-values"
  property "Bundle.from_json/3 and from_map/3 answer a value over any input and options" do
    check all(given <- input(), opts <- list_of(option_pair(), max_length: 3)) do
      result =
        if is_binary(given),
          do: Bundle.from_json(given, [ThemeDocument], opts),
          else: Bundle.from_map(given, [ThemeDocument], opts)

      assert value?(result)
    end
  end

  @tag verifies: "layers-errors-values"
  property "a digest is a value over any term, and digest!/1 raises exactly where it errs" do
    check all(t <- any_term()) do
      case Document.digest(t) do
        {:ok, digest} ->
          assert Document.digest!(t) == digest

        {:error, [_ | _] = faults} = result ->
          assert value?(result)
          assert Enum.all?(faults, &match?({path, :not_data} when is_list(path), &1))
          assert_raise ArgumentError, fn -> Document.digest!(t) end
      end
    end
  end

  @tag verifies: "layers-errors-values"
  property "a fault's path is worded whatever it holds" do
    check all(path <- list_of(any_term(), max_length: 4)) do
      assert is_binary(Fault.format({path, :required}))
    end
  end

  defp option_pair do
    bind(member_of([:vocabulary, :vocabularies, :urls, :limits]), fn key ->
      tuple({constant(key), option(key)})
    end)
  end
end
