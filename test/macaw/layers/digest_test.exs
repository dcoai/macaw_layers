defmodule Macaw.Layers.DigestTest do
  # A record cites a value by its digest (spec/01 §7): the term itself, never a
  # representation of it. The encoding is macaw_base's (`Macaw.Base.Encoding`), tested
  # there; here, the citation of a value layers' Form reads and writes.
  use ExUnit.Case, async: true

  alias Macaw.Base.{Encoding, Vocabulary}
  alias Macaw.Layers.Form

  defmodule Note.Tags do
    use Macaw.Layers.Tags
  end

  defmodule Note do
    @behaviour Macaw.Layers.Form

    @impl true
    def tags, do: Note.Tags
    @impl true
    def keys, do: Vocabulary.table([:title, :kind, :tags])
    @impl true
    def atoms, do: Vocabulary.table([:memo, :todo])
  end

  @tag verifies: "kernel-digest-cite"
  test "a record cites a value by its digest, however it was built, and its own forms are other values" do
    built = %{title: "Q3", kind: :memo, tags: %{"b" => 2, "a" => 1}}
    rebuilt = Map.new([{:tags, Map.new([{"a", 1}, {"b", 2}])}, {:kind, :memo}, {:title, "Q3"}])

    {:ok, cited} = Encoding.digest(built)
    assert {:ok, cited} == Encoding.digest(rebuilt)
    assert cited =~ ~r/\A[0-9a-f]{64}\z/
    assert Encoding.digest!(built) == cited

    # Any change to the value is a different citation.
    refute Encoding.digest!(%{built | kind: :todo}) == cited

    # The map form is a representation, a different term: it has a digest of its own.
    {:ok, map} = Form.to_map(built, Note)
    refute Encoding.digest!(map) == cited
  end
end
