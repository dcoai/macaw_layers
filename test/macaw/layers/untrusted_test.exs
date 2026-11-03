defmodule Macaw.Layers.UntrustedTest do
  @moduledoc """
  Untrusted text (spec/01 §8): a font family and a class refuse what their contexts can't
  carry, wherever a theme holds them, built in Elixir or read from a document, and the
  stylesheet escapes what reaches it. Ported from visualize's untrusted_test "strings".
  """
  use ExUnit.Case, async: true

  alias Macaw.Layers.{Fault, Theme, Untrusted}
  alias Macaw.Layers.Theme.{Document, Sheet}

  doctest Untrusted

  @bad_families ["Inter</text>", "a;b", "x{y}", "a/b", "a\\b", "a\nb", "a\u0085b", "'Segoe UI"]

  @tag verifies: "untrusted-text-checks"
  test "a font family refuses markup, rule, escape and control characters and an open quote" do
    for good <- ["Inter, 'Segoe UI', sans-serif", ~s("Fira Code", monospace), "sans-serif"] do
      assert Untrusted.font_family?(good), good
    end

    for bad <- @bad_families, do: refute(Untrusted.font_family?(bad), inspect(bad))
    refute Untrusted.font_family?(:sans)
    refute Untrusted.font_family?(<<0xFF>>)
  end

  @tag verifies: "untrusted-text-checks"
  test "a class is CSS class names separated by spaces, and an identifier is one" do
    for good <- ["critical", "a b-c _d", "-x"], do: assert(Untrusted.class?(good), good)

    for bad <- ["6", ~s(a" onload="x), "a;b", "a>b", "", " a", "a\tb", :critical],
        do: refute(Untrusted.class?(bad), inspect(bad))

    assert Untrusted.identifier?("wiggle")
    refute Untrusted.identifier?("a b")
    assert Untrusted.check(:identifier, "a b", [:x]) == [{[:x], {:unsafe, :identifier}}]
  end

  @tag verifies: "untrusted-text-theme"
  test "a theme document refuses an unsafe family at its path, wherever the theme holds one" do
    for bad <- @bad_families do
      assert Document.from_map(%{theme: %{font_family: bad}}) ==
               {:error, [{[:theme, :font_family], {:unsafe, :font_family}}]}

      styles = %{"label" => %{font: %{family: bad, size: :label_size}}}

      assert Document.from_map(%{theme: %{styles: styles}}) ==
               {:error, [{[:theme, :styles, "label", :font, :family], {:unsafe, :font_family}}]}

      listed = %{"bold" => ["emphasis", %{font: %{family: bad}}]}

      assert {:error, faults} = Document.from_map(%{theme: %{styles: listed}})
      assert {[:theme, :styles, "bold", 1, :font, :family], {:unsafe, :font_family}} in faults
    end

    ok = %{theme: %{font_family: "Inter, 'Segoe UI', sans-serif"}}
    assert {:ok, %Theme{font_family: "Inter, 'Segoe UI', sans-serif"}} = Document.from_map(ok)
  end

  @tag verifies: "untrusted-text-theme"
  test "a theme document refuses an unsafe class, and the JSON form of the injection is refused" do
    assert Document.from_map(%{theme: %{styles: %{"bold" => %{class: ~s(a" onload="x)}}}}) ==
             {:error, [{[:theme, :styles, "bold", :class], {:unsafe, :class}}]}

    assert {:ok, %Theme{}} = Document.from_map(%{theme: %{styles: %{"bold" => %{class: "b"}}}})

    json = ~s({"$version": 2, "theme": {"font_family": "x; } body { background: red"}})

    assert Document.from_json(json) ==
             {:error, [{[:theme, :font_family], {:unsafe, :font_family}}]}

    assert Fault.format({[:theme, :font_family], {:unsafe, :font_family}}) =~
             "theme.font_family: a font family may not hold <"

    assert Fault.format({[:styles, "s", :class], {:unsafe, :class}}) ==
             "styles.s.class: must be CSS class names separated by spaces"
  end

  @tag verifies: "untrusted-text-theme"
  test "a theme built in Elixir is held to the same rules, and every built-in passes them" do
    assert Theme.new(font_family: "x;} body{color:red") ==
             {:error, [{[:font_family], {:unsafe, :font_family}}]}

    assert Theme.new(styles: %{bold: %{class: "a>b"}}) ==
             {:error, [{[:styles, "bold", :class], {:unsafe, :class}}]}

    assert_raise ArgumentError, ~r/font_family: a font family may not hold/, fn ->
      Theme.new!(font_family: "x;} body{color:red")
    end

    for name <- Theme.builtins(), do: assert(Theme.unsafe(Theme.builtin(name)) == [], name)
  end

  @tag verifies: "untrusted-text-escape"
  test "the stylesheet escapes rule and control characters in a value, though a reader refuses them" do
    # A struct update skips the checks, as a writer must not rely on them.
    css = sheet_rule(%{Theme.default() | font_family: "x;} body{color:red\n--mw-text: red"})
    assert css =~ ~S|--mw-font-family: x\3B \7D  body\7B color:red\A --mw-text: red;|
    refute css =~ "\n--mw-text"

    assert length(String.split(css, ";\n")) ==
             length(String.split(sheet_rule(Theme.default()), ";\n"))
  end

  # The value of a theme query that answers {:ok, value} (#36).
  defp sheet_rule(theme) do
    {:ok, css} = Sheet.rule(theme)
    css
  end
end
