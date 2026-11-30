# 00 — Overview {#layers-overview}

## 1. What macaw_layers holds {#layers-holds}

`macaw_layers` is Macaw's document layer ([macaw_compose 00 §4](https://github.com/dcoai/macaw/blob/main/spec/00-overview.md#overview-packaging)):
- **the document kernel** ([01](01-kernel.md)): a type's value judged, the gates, the map and JSON forms with the `$` tag table, untrusted strings and URLs, and the words for its own fault reasons, on macaw_base's names, vocabularies, faults, version lines, digest and optional callbacks;
- **fragments and stacking** ([02](02-fragments.md)): fragments, composites, use sites, `stack/1` and `compose/2`, masks and `explain/1`;
- **stores and references** ([03](03-stores.md)): the store behavior, typed references, and bundles;
- **themes** ([04](04-themes.md)): the theme document, roles, and stylesheet compilation;
- **text measurement** ([05](05-text.md)): the seam every layer measures a text's width and wraps it through, a measurer passed in, the estimate by default.

It knows nothing of pages, components, state or data. Those belong to `macaw_compose` and `macaw_data`, which depend on it.

## 2. Terms are the form {#layers-terms}

**A value is a BEAM term, and its encodings are adapters** (dco-tek/macaw/macaw#188, #3, #9):
- **Identity is the term's.** The digest is over the value itself, by a type-tagged canonical encoding ([01 §7](01-kernel.md#kernel-digest)), so two values are one exactly when they are one term, whatever wrote them.
- **Validity is the term's.** A type judges its value, never a representation of it: `Document.check/2` judges a value built in Elixir, and a document read from elsewhere is judged the same way once read ([01 §5](01-kernel.md#kernel-gates)).
- **Each value has one form.** A name is a string; a literal color is `%Color{}` ([04 §1](04-themes.md#themes-color)); a theme's names are strings ([04 §2.1](04-themes.md#themes-slots)). No value is held in two spellings, so equality, digests and lookups need no either-way search.
- **JSON is an adapter at the edge.** `Macaw.Layers.Form` writes and reads the map and JSON forms, with the gates, the version line, the tag table and the reader's vocabulary ([01 §6](01-kernel.md#kernel-forms)); what an encoding cannot write, or what reading one may make (an atom), is the adapter's limit, never the value's.

## 3. Errors are values {#layers-errors}

**A failure is answered as a value, and a raise is asked for by name** (#31, dco-tek/macaw/macaw#243), as in every Macaw library ([macaw_compose 00 §4.3](https://github.com/dcoai/macaw/blob/main/spec/00-overview.md#core-errors)):
- **Every public function that can fail on its input** (a document, a value to digest, a theme's fields, a host's limits, URL policy, vocabulary or store types) answers `{:ok, value}` or `{:error, faults}`, every fault by path, or `:ok`. A host decides what a failure means; a wrong document never crashes it.
- **A function raises only as the `!` twin** of a value-answering function of the same name and arity (`Theme.new!/1` beside `new/1`, `Limits.new!/1` beside `new/1`, `Store.check_types!/1` beside `check_types/1`), so a caller who wants the raise, a theme or a policy written in code, asks for it by name.
- **Nothing raises, throws or exits on input a document or a host controls,** implicit raises included: a fault's path from a document is shown as its term when it is no name ([01 §3](01-kernel.md#kernel-faults)), and a reader's options are judged before anything is read. The digest, macaw_base's, answers a value that isn't data as a fault ([01 §7](01-kernel.md#kernel-digest)).
- **Compile time is the compiler's.** A tag table's literal tag that isn't live, and `~RGB` text that isn't a color, are a `CompileError` where they are written: no input reaches them.
- **A callback an adopter supplies** (a type's `validate/1`, a struct's canonical term) may raise; the kernel never catches it with `try/rescue`.
- **Enforced in CI:** `ci/raises.exs`, the family's copy, finds every explicit `raise`, `throw` and `exit` in `lib/` and fails on one outside `ci/raises_allowlist.exs`, which names each by function with its class (`:bang`, `:compile`, `:mix_task`, `:invariant`) and reason, defaults to `[]`, and fails on a stale entry. Implicit raises are guarded by property tests: over generated malformed input, `Form.read/3`, `to_json/3` and `from_map/3` (atom keys and strings that are not UTF-8 among it, [01 §6](01-kernel.md#kernel-forms)), and `Bundle.from_json/3` and `from_map/3` answer a value, every fault worded with `Macaw.Layers.Words`.

```test:layers-errors-values
over generated malformed JSON, map forms, options and terms, Form.read/3, Bundle.from_json/3 and from_map/3 answer {:ok, _} or {:error, faults}, and every fault they give is worded with Macaw.Layers.Words, never a raise
```

## 4. Dependencies {#layers-dependencies}


**One at runtime: `macaw_base`,** what every Macaw package shares (names, vocabularies, faults and their formatter, version lines, the canonical encoding and digest, optional callbacks; macaw#478), which depends on nothing. Beyond it, Elixir (a release with its built-in `JSON`, the floor `mix.exs` names) and OTP. There is no Phoenix and no Macaw library above the base, so an adopter using no other Macaw library (visualize, standalone) can depend on it with macaw_base alone. macaw_base is taken by git until the family's coordinated release, and CI fetches it with the job's token. In dev and test only: `stream_data` for properties and `surfex`, which keeps spec, tests and code aligned.

**The family's CI scripts are vendored, and a drifted copy fails** (#38, as macaw_data#165). `ci/advisories.exs`, `ci/raises.exs`, `ci/release_guard.exs`, `ci/rules.exs`, `ci/spec_links.exs` and `ci/stress.exs` are copied byte for byte from claude-tools' `macaw_ci/`, the family's reference, because CI can't reach it. A copy drifts two ways, and each is caught where it can be seen. `ci/vendored_manifest.exs` holds each copy's SHA-256 as vendored, and CI's `vendored` job (`ci/vendored.exs`) fails on a listed copy that is missing or differs from its hash, an edit made here that belongs upstream, and on a manifest that lists none. A reference that moved on is seen only where the reference is, so `mix hex.publish` first runs `ci/vendored.exs --reference` (the reference at `$MACAW_CI_REFERENCE`, else `~/Projects/claude-tools/macaw_ci`), before the release guard: a family script not vendored, a vendored one the family dropped and a copy unlike the reference's each fail, and so does a reference that isn't there, never a skipped check. `ci/vendored.exs --vendor` copies the reference in and rewrites the manifest, so the manifest is never edited by hand. `ci/vendored.exs` is macaw_data's script, copied here, not a family copy.

```test:layers-dependencies-vendored
this library's copies are the ones its manifest names and the manifest lists every family script; --vendor writes copies and a manifest both checks pass; an edited copy, a missing one and an empty manifest fail in CI; at a release a reference that moved on, gained a script or dropped one fails, and an absent reference fails
```

## 5. Order of work {#layers-order}

Built in the family's order of work ([macaw_compose 00 §5](https://github.com/dcoai/macaw/blob/main/spec/00-overview.md#overview-order)), which puts first what adopters consume:
1. **the document kernel** (step 2, macaw_compose#56): names, vocabularies and faults (#95), version lines (#96), the gates (#97), the forms (#98) and the digest (#99); then untrusted strings and the URL policy (#100, done in macaw_layers#25–#27);
2. **themes and the fragment machinery** (step 7, macaw_compose#94).

Each is released by git tag. An adopter published on Hex (visualize) switches when `macaw_layers` is published on Hex, keeping its own definitions meanwhile ([macaw_compose 00 §5](https://github.com/dcoai/macaw/blob/main/spec/00-overview.md#overview-order)).
