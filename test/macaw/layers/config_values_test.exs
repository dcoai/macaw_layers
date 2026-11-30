defmodule Macaw.Layers.ConfigValuesTest do
  # A host's limits and URL policy are its configuration, and a configuration that can't be
  # built is a value (#31, #32): over generated options, `Limits.new/1`, `Url.Policy.new/1`
  # and `narrow/2` answer `{:ok, _}` or `{:error, faults}`, and their `!` twins raise
  # exactly where those err.
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Macaw.Base.Fault
  alias Macaw.Layers.Limits
  alias Macaw.Layers.Url.Policy

  defp junk do
    leaf =
      one_of([
        constant(nil),
        integer(-2..9_000_000),
        float(min: 0.0, max: 2.0e7),
        string(:alphanumeric, max_length: 6),
        member_of(["https", "http", "data", "ftp", "a.example", "*.example", "*", "[::1]"]),
        member_of(["image/png", "image/svg+xml", :any, :raise, :https])
      ])

    tree(leaf, fn child ->
      one_of([list_of(child, max_length: 3), tuple({child, child})])
    end)
  end

  defp options(keys) do
    one_of([
      list_of(tuple({member_of(keys), junk()}), max_length: 4),
      map_of(member_of(keys), junk(), max_length: 3),
      junk()
    ])
  end

  defp value?({:ok, _value}), do: true
  defp value?({:error, [_ | _] = faults}), do: Enum.all?(faults, &is_binary(Fault.format(&1)))
  defp value?(_other), do: false

  @tag verifies: "gates-limits"
  property "limits from any options are a value, and new!/1 raises exactly where new/1 errs" do
    check all(given <- options([:bytes, :depth, :items, :rows])) do
      result = Limits.new(given)
      assert value?(result)

      case result do
        {:ok, limits} -> assert Limits.new!(given) == limits
        {:error, _} -> assert_raise ArgumentError, fn -> Limits.new!(given) end
      end
    end
  end

  @tag verifies: "url-policy-new"
  property "a policy from any options is a value, and so is narrowing one" do
    check all(opts <- options([:schemes, :hosts, :data, :http])) do
      result = Policy.new(opts)
      assert value?(result)

      case result do
        {:ok, policy} -> assert Policy.new!(opts) == policy
        {:error, _} -> assert_raise ArgumentError, fn -> Policy.new!(opts) end
      end

      widest = Policy.new!(schemes: ["https", "http"], hosts: :any)
      assert value?(Policy.narrow(widest, opts))
    end
  end
end
