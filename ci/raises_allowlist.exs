# The raises macaw_layers keeps, read by ci/raises.exs (#31, #35, dco-tek/macaw/macaw#243,
# spec/00). Each entry names one function that raises, its class and why:
#
#   %{at: {Module, :fun, arity}, class: :bang | :compile | :mix_task | :invariant, reason: "..."}
#
# A raise outside the list fails the check, and so does an entry that matches no raise.
# Prefer answering a value.
[
  %{
    at: {Macaw.Layers.Color, :parse!, 1},
    class: :bang,
    reason: "parse/1's twin, for a color written in code: raises where parse/1 answers nil"
  },
  %{
    at: {Macaw.Layers.Color, :sigil_RGB, 2},
    class: :compile,
    reason:
      "~RGB reads its text while the caller compiles: text it doesn't read is a CompileError"
  },
  %{
    at: {Macaw.Layers.Document, :encode!, 1},
    class: :bang,
    reason:
      "encode/1's twin, for a term the caller built: raises where encode/1 answers :not_data"
  },
  %{
    at: {Macaw.Layers.Limits, :new!, 1},
    class: :bang,
    reason: "new/1's twin, for limits written in a host's code"
  },
  %{
    at: {Macaw.Layers.Store, :check_types!, 1},
    class: :bang,
    reason: "check_types/1's twin, for a store's types written in code"
  },
  %{
    at: {Macaw.Layers.Tags, :__using__, 1},
    class: :compile,
    reason: "a tag table's literal tag that isn't live is a CompileError where it is written"
  },
  %{
    at: {Macaw.Layers.Tags, :tag!, 3},
    class: :bang,
    reason: "tag/3's twin: what a table's tag/2 macro calls for a name the caller's code computes"
  },
  %{
    at: {Macaw.Layers.Theme, :new!, 1},
    class: :bang,
    reason: "new/1's twin, for a theme written in code"
  },
  %{
    at: {Macaw.Layers.Theme, :merge!, 2},
    class: :bang,
    reason: "merge/2's twin, for a theme written in code"
  },
  %{
    at: {Macaw.Layers.Url.Policy, :new!, 1},
    class: :bang,
    reason: "new/1's twin, for a host's URL policy written in code"
  },
  %{
    at: {Macaw.Layers.Url.Policy, :narrow!, 2},
    class: :bang,
    reason: "narrow/2's twin, for a host's URL policy written in code"
  }
]
