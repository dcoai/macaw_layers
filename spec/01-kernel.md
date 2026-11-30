# 01 — The document kernel {#documents-kernel}

<!-- surfex: class orientation -->

Every declarative value Macaw reads is a **document**: pages, surfaces, templates, layers, themes, visualize designs, component settings and records ([macaw_compose 01](https://github.com/dcoai/macaw/blob/main/spec/01-vocabulary.md#vocab-documents)). One kernel reads them all. It knows nothing of any document type: each type brings its own keys, schema, migration steps, tags and wording, and the kernel supplies everything they share.

The kernel generalizes what visualize built for its designs, fragments, boards, snapshots and bundles. That code is spread over `Visualize.Chart.Migration`, `Chart.Limits`, `Chart.Codec.Tags`, `Chart.Codec`, `Chart.Validator`, `Chart.Names` and `Visualize.Vocabulary`. What is generic in it moves here; what is chart-specific stays in visualize as an implementer of the kernel's behaviors ([macaw_compose 00 §5](https://github.com/dcoai/macaw/blob/main/spec/00-overview.md#overview-order), step 2).

**What every Macaw package shares is macaw_base's** ([macaw_base 01](https://github.com/dcoai/macaw_base/blob/main/spec/01-base.md#base), macaw#478): names, closed vocabularies, faults and their formatter, version lines, the canonical encoding and digest, and optional callbacks moved there at the package split, renamed `Macaw.Base.*`. The kernel builds on them, and §1–§4, §7 and §9 say what it takes from them. What stays here is the kernel's own: judging a document type's value, the gates and the JSON adapter, the forms and tags, untrusted strings and URLs, and the words for its own fault reasons.

| Module | What it is | § |
|---|---|---|
| `Macaw.Base.Names`, `Macaw.Base.Vocabulary` (macaw_base) | names a document declares, and closed vocabularies looked up by spelling | 1, 2 |
| `Macaw.Base.Fault` (macaw_base), `Macaw.Layers.Words` | the fault and its formatter; the words for the kernel's own reasons | 3 |
| `Macaw.Base.Version` (macaw_base) | one version line per document type, and stepwise migration | 4 |
| `Macaw.Layers.Document` | a value judged by its type, `check/2`, with no encoding | 5 |
| `Macaw.Layers.Form`, `Macaw.Layers.Limits`, `Macaw.Layers.Scan` | the JSON adapter: the gates, in order, and reading a document to its value | 5 |
| `Macaw.Layers.Tags`, `Macaw.Layers.Form` | the map and JSON forms: the codec, `to_json/2`, and the `$` tag table | 6 |
| `Macaw.Base.Encoding` (macaw_base) | a canonical digest | 7 |
| `Macaw.Base.Callback` (macaw_base) | optional callbacks, found whether or not their module is loaded | 9 |

## 1. Names {#kernel-names}

<!-- surfex: class orientation -->

**A name a document declares is a string:** a source, a field, a variable, a frame, a style, a fragment's key. Nothing in the kernel ever makes an atom from document data. Names are macaw_base's `Macaw.Base.Names` ([macaw_base 01 §1](https://github.com/dcoai/macaw_base/blob/main/spec/01-base.md#base-names)): `is_name/1`, `name/1`, `name?/1`, `category/1`, `same?/2`, `keys/1`, `key/2` and `fetch/2`, specified and tested there. The kernel reads every name a document declares through them.

## 2. Closed vocabularies {#kernel-vocabulary}

<!-- surfex: class orientation -->

**A closed vocabulary is read from a string by lookup,** never by making an atom or asking the node whether one exists. Vocabularies are macaw_base's `Macaw.Base.Vocabulary` ([macaw_base 01 §2](https://github.com/dcoai/macaw_base/blob/main/spec/01-base.md#base-vocabulary)): `table/1`, `fetch/2` and `read/2`, specified and tested there. The kernel's reader vocabularies (a type's keys and atoms, §6) are its tables.

## 3. Faults {#kernel-faults}

**A fault is `{path, reason}`, every one is reported, they are ordered by path, and one formatter words them all.** The fault, its order and its formatter are macaw_base's `Macaw.Base.Fault` ([macaw_base 01 §3](https://github.com/dcoai/macaw_base/blob/main/spec/01-base.md#base-faults)): `sort/1`, `format/2`, `format_path/2` and `sentence/2`, with the general reasons' words (`:required`, `:unknown_key`, `:key_spelling`, `{:type, t}` for the general types, `{:enum, allowed}`, `{:unknown_atom, spelling}`, `{:newer_schema, needs, this}`, `:not_data` and `{:json, message}`). A caller's words come first, then the general ones.

**The kernel words its own reasons with `Macaw.Layers.Words.words/1`,** which answers `nil` for a reason that isn't layers' own, so base words the general ones. Every layers formatter passes it as `words:` after any type's own words: `Text.format/1`, `Theme.format/1`, and the `!` twins' messages of `Limits`, `Url.Policy` and `Store`. A caller formatting a layers fault itself passes it too: `Macaw.Base.Fault.format(fault, words: &Macaw.Layers.Words.words/1)`. A type's own words function answers `nil` for a reason it doesn't word.

The kernel's own reasons and their words:

| Reason | Words |
|---|---|
| `{:limit, name, max, given}` | for `:bytes`, is *given* bytes; the limit bytes is *max*; for `:depth`, is nested *given* deep; the limit depth is *max*; for `:items`, holds at least *given* items; the limit items is *max* (a scan that stops at the limit knows only that much) |
| `{:limit_value, default}` | must be a positive integer up to the default *default*, or {:raise, max} above it |
| `{:limit_loosened, default}` | is above the default *default*; a host raises a limit only by saying so, {:raise, max} |
| `{:limit_not_raised, default}` | raises the limit to no more than its default *default*; tighten it with a plain value |
| `{:unknown_tag, tag}` | *tag* is not a tag this document reads |
| `{:retired_tag, tag, why}` | *tag* *why* |
| `{:duplicate_kind, kind, other}` | declares the kind *kind*, which *other* declares too ([03 §1](03-stores.md#stores-behavior)) |
| `{:unsafe, :font_family}`, `{:unsafe, :class}`, `{:unsafe, :identifier}` | the untrusted-text words of §8.1 |
| `{:url, reason}`, `:needs_data_scheme`, `:needs_data_types` | the URL words of §8.2 and §8.3, which never quote the URL |
| `:style_atom`, `:color_text`, `{:unknown_color, name}`, `{:unknown_ramp, name}`, `{:unresolved_color, name}` | the color words of [04 §1](04-themes.md#themes-color) |

The kernel's own types in `{:type, type}`, worded alone and inside base's compounds (`{:list, t}`, `{:map, t}`, `{:one_of, types}`) through `Macaw.Base.Fault.type_words/2`: `:color_value`, `:colors`, `:color_name`, `:unit` (a number in 0..1), `:step` (a step in 0..1000), `:host`, `:url`, `:url_policy` (a Macaw.Layers.Url.Policy), `:vocabulary` (%{keys: [atom], atoms: [atom]}), `:vocabularies` (a map from the store's types to vocabularies) and `:fragment_type` (a fragment type: a module with kinds/0).

```test:kernel-faults-words
Words words each of the kernel's own reasons as the table says, and each of its types alone and inside a compound; it answers nil for a general reason, which base words; and over any reason, formatting with it never raises
```

## 4. Version lines and migration {#kernel-versions}

<!-- surfex: class orientation -->

**Each document type has its own version line,** and a document carries its version as the stamp `"$version"`, a string key at the top of the document in the map form and the JSON form alike. Version lines are macaw_base's `Macaw.Base.Version` ([macaw_base 01 §4](https://github.com/dcoai/macaw_base/blob/main/spec/01-base.md#base-versions)): the behavior (`current/0`, `step/2`), `stamp/0`, `check/2` (no stamp reads as current, a newer stamp is refused by name before anything else is read) and `migrate/2` (pure, step by step), specified and tested there. A document type the kernel reads implements it, and the gates run `check/2` and `migrate/2` in their order (§5).

## 5. The gates {#kernel-gates}

**A document's one true form is its value: BEAM terms.** An encoding (the JSON form, or any other) is a representation, made and read by an **adapter at the edge**. A representation never decides a value's validity or which values it may hold: the type judges the value, and a value an adapter can't represent fails at that adapter, never where it was built (macaw#188).

**The type judges its value.** A document type implements the behavior `Macaw.Layers.Document`, whose one callback, `validate/1`, judges the type's **value**: the terms Elixir holds (atom keys where the type has a key, string names elsewhere, atoms, times, the type's own structs), at the current version. `Macaw.Layers.Document.check/2` (`check(value, type)`) is how any value is judged, built in Elixir or read from an encoding: `{:ok, value}`, or the type's faults, ordered by path. No encoding is written or read, and no limit applies: the limits bound what reading an encoding costs.

**An encoding from elsewhere is read through the gates,** in this order, by the JSON adapter (§6): `Macaw.Layers.Form.gates/3` (`gates(input, type, opts)`), whether the document came from a file, a database or an object store. A fetched document is untrusted input: the same gates apply, and nothing in it is evaluated. The type implements macaw_base's `Macaw.Base.Version` (§4).

1. **Bytes.** An encoded document (a JSON binary) longer than the `bytes` limit is refused as `{[], {:limit, :bytes, max, given}}` before anything else is done with it.
2. **Decode with `depth` and `items` limits, by a scan that stops at a limit.** `Macaw.Layers.Scan` walks the encoded bytes, tracking strings and their escapes, the nesting, and the entries of each object and array. It builds no value: it holds one frame per open container and the current key of each open object, so its fault can name a path. **It stops at the first limit it passes** and reports that one. Only a document that passes the scan is decoded, with Elixir's `JSON`.
   - Malformed JSON is `{[], {:json, words}}`. The scan never fails on malformed input: what it can't make sense of, it leaves to the decoder.
   - A document whose root is not an object is `{[], {:type, :map}}`.
   - A decoded map form given directly skips the bytes gate and is walked for the same limits instead (`Macaw.Layers.Limits.structure/2`), every fault reported.
3. **Version** (§4): a newer stamp is refused by name before anything else of the document is read.
4. **Migrate** (§4), step by step, on the map form.
5. **Recount `depth` and `items`,** since a migration can grow a document, every fault reported.

Faults from one gate stop the gates after it: a document over a limit is not decoded, one that does not decode has no version to read, and one the recount refuses is not read further. `gates/3` returns `{:ok, map}`, the map form at the type's current version, its stamp included, or `{:error, faults}`.

**`Macaw.Layers.Form.read/3`** (`read(input, type, opts)`) reads the value a document from elsewhere holds: the gates, then the value from the map form by `from_map/3` (§6), the stamp dropped, then the value judged by `Document.check/2`. It returns `{:ok, value}`, or the faults of the first step that refuses: a gate's, the map form's (a tag, a key or an atom the type does not read), or the type's. The type implements `Version`, `Form` and `Document`. Besides `limits:`, it takes `vocabulary:`, the words the reader may make atoms of beyond the type's own (§6): **the vocabulary is the reader's**, a property of reading an encoding, never of the value. Last, it holds every URL the value holds to the host's policy, `urls:` (§8.3), closed when not given.

**The limits** (`Macaw.Layers.Limits`) are the adapter's:

| Limit | Default | Bounds |
|---|---|---|
| `bytes` | `8_000_000` | the encoded document's size |
| `depth` | `64` | how deeply objects and arrays nest; the document itself is depth 1 |
| `items` | `100_000` | the entries any one object or array holds |

- **A host may tighten every limit,** by `limits:` in `gates/3`'s and `read/3`'s options; a limit it does not name keeps its default. `Limits.new/1` answers `{:ok, limits}` or every fault of the given limits by name: a plain value above the default, `{:limit_loosened, default}` (a host can't loosen a sanity limit by mistake); a value that is neither a positive integer nor `{:raise, max}`, `{:limit_value, default}`; a raise not above the default, `{:limit_not_raised, default}`; and a name that is not a limit, `:unknown_key`. `Limits.new!/1` raises `ArgumentError` exactly there, for limits written in code. A reader given limits it can't build answers their faults under `[:limits]` before reading anything.
- **A host may raise a limit only by naming the raise,** per limit: `limits: [items: {:raise, 500_000}]`. The host knows its inputs are trusted and large (a bundle import of a whole library); Macaw knows only generic sanity values. A raise not above the default is `{:limit_not_raised, default}`, so a raise always says what it is, and a document over the raised value is still refused with the same `{:limit, name, max, given}` fault.
- **Depth:** a container beyond the limit is reported once, at its own path, as `{path, {:limit, :depth, max, max + 1}}`, and nothing inside it is walked.
- **Items:** a container over the limit is reported at its own path as `{path, {:limit, :items, max, given}}`. The scan stops once a container holds one entry more than the limit, so its *given* is `max + 1`; the walk of a map form counts every entry. A key that appears twice in one object is counted twice by the scan, as the document holds it twice.

**Unknown keys are refused by name,** at their own key: a key the document type does not know is `{path ++ [key], :unknown_key}`. A key a reader keeps at its own spelling, a string (§6), is named as the document wrote it. `Macaw.Layers.Document.unknown_keys/3` gives these faults for a map and the type's known keys, for a type's `validate/1` to report.

```test:gates-bytes
a document one byte over a tightened bytes limit is refused as the bytes fault alone, and one at the limit passes; a map form skips the gate
```

```test:gates-scan-stops
a document nested a million deep, and one whose array holds a million entries, are refused at their first limit with bounded work: far fewer reductions than reading the document, and no value built
```

```test:gates-scan-paths
the scan's fault names the path of the container that passes the limit, through object keys (escapes read) and array indexes, and strings holding brackets, commas and escaped quotes are not structure
```

```test:gates-scan-agrees
over generated JSON values, the scan passes exactly those the walk of the decoded value passes, and when it refuses one, its fault is one the walk reports, at the same path and limit
```

```test:gates-json
malformed JSON is one {:json, words} fault at the root, never a crash, whatever the bytes; a root that is not an object is {[], {:type, :map}}
```

```test:gates-order
a newer stamp is refused before the type's validate/1 runs; a document over a limit is not version-checked; a migrated document the recount refuses is not read or judged; past the gates, the type's faults on the value are all reported, ordered by path
```

```test:gates-value-check
check/2 judges a value built in Elixir with no encoding and no limit: a value holding a tuple the type accepts is {:ok, value}, and Form.to_json/2 refuses it at that path as {:type, :term}; an invalid value has every fault of the type's, ordered by path
```

```test:gates-recount
a migration that grows a document past the depth or items limit is refused after migration, at the grown path
```

```test:gates-limits
Limits.new/1 tightens a named limit and keeps the rest at their defaults; a loosened limit, a non-positive or non-integer value, and an unknown name are each a fault at the name, all at once, new!/1 raising there; a reader answers bad limits under :limits
```

```test:gates-limits-raise
{:raise, max} raises a named limit above its default, so a document over the default and under the raise is read and one over the raise is the limit fault; a raise not above the default, or not an integer, is a fault by the limit's name
```

```test:gates-unknown-keys
unknown_keys/3 refuses each key not among the known ones at its own key under the given path, ordered, and refuses none of the known
```

## 6. Forms and tags {#kernel-forms}

**A document has one true form, its value, and two representations made from it by the JSON adapter.**
- The **value** is the document as Elixir holds it: atom keys where the type has a key, string names elsewhere, atoms, times, the type's own structs. The type judges it (§5).
- The **map form** is JSON-ready: string keys, and a tag for every value JSON can't express.
- The **JSON form** is the map form encoded, stamped with the type's version.

`Macaw.Layers.Form` is the JSON adapter:
- **The codec,** `to_map/3` and `from_map/3`, converts between the value and the map form, exact inverses with no gates and no validation: for a value with a form, `from_map(to_map(v)) == {:ok, v}`; for a map form `to_map/2` wrote, `to_map(from_map(m)) == {:ok, m}`. `encode_term/3` (`encode_term(term, type, at \\ nil)`) writes one term's map form, `{:ok, form}` or its faults by path from the term, for a type writing a payload of its own tag whose keys are the tag's, not data (spec/02 §9); `at` is the term's place below the tag, as below.
- **Writing,** `to_json/3`: the value's map form, encoded, with the stamp `"$version"` set to the type's current version where the type has a version line (it exports `current/0`, found as §9 says) and no stamp where it has none. A value with no form is refused here, at its path, though `Document.check/2` holds it valid: the adapter's limits on what it can write are not the value's.
- **Reading,** `gates/3` and `read/3` (§5): a JSON document, or its decoded map form, through the gates to the map form at the current version, and from it to the value, judged. `read(to_json(v))` is `{:ok, v}` for a valid value with a form.

A document type implements the behavior `Macaw.Layers.Form`:
- `tags/0`, its tag table;
- `keys/0`, the keys it reads as atoms, and `atoms/0`, the atoms a `$atom` may spell, each a closed vocabulary (§2), so no atom is ever made from a document beyond those tables and the reader's `vocabulary:` (below);
- optionally, `encode_value/1` and `decode_value/2`, for values of its own (a struct, a tuple), written under its own live tags;
- optionally, `name_map?(path) :: boolean`, whether the map at `path` is a **name map**, whose keys are names, never the type's keys. `path` is from the document's root as the value holds it: atom keys, string names and list indexes. A fragment type answers with `Macaw.Layers.Fragment.name_map?/2`, from its specs ([02 §9](02-fragments.md#fragments-forms)). A type without it has no name maps: every map is a node.

**The reader's vocabulary.** The codec and the reader take `vocabulary: %{keys: [atom], atoms: [atom]}` (`to_map/3`, `from_map/3`, `to_json/3`, `read/3`), the words an adopter registers beyond the type's own, given by code and never by a document. They are merged over the type's tables, `keys` over `keys/0` and `atoms` over `atoms/0`, for that call alone: a key spelled like one of them reads as its atom, and a `$atom` spelling one reads as it; without them the key stays its string and the `$atom` is `{path, {:unknown_atom, spelling}}`, naming the spelling: the type's atom table is the whole document's, not the position's, so the reader lists none of it, and which values a position takes is the type's own check. No atom is made from the document beyond those tables. A value built in Elixir keeps every word as given, whatever the tables: the vocabulary bounds what reading an encoding may make, never what a value may hold. A `vocabulary:` that is not a map of `:keys` and `:atoms` to lists of atoms is `{:type, :vocabulary}` at `[:vocabulary]`, before anything is read.

```test:forms-vocabulary
a word outside the type's tables reads as its atom with vocabulary: naming it and is the unknown-atom fault naming its spelling (a $atom) or its string (a key) without it, and no atom is made either way; to_map/3 writes an atom key the vocabulary names and refuses it as :unknown_key without; a malformed vocabulary is a fault at [:vocabulary] from every call that takes it
```

**The kernel's terms:**

| Value | Map form |
|---|---|
| `nil`, a boolean, a number, a string | as it is; a string that is not UTF-8 has no form, since JSON text is UTF-8: `{path, {:type, :utf8}}` when written |
| another atom | `{"$atom": "spelling"}`, read back through the type's `atoms/0`; a spelling it lacks is `{path, {:unknown_atom, spelling}}` |
| a `DateTime` in `Etc/UTC` | `{"$time": "ISO 8601"}`; a payload that is not one is `{path, {:type, :time}}` |
| a `Macaw.Layers.Url` (§8.2) | `{"$url": "text"}`, or `{"$url": ["text", ["a", "b"]]}` for a `{s}` template and its subdomains; a payload of another shape is `{path, {:type, :url}}`, and one that is no URL `{path, {:url, reason}}` |
| a list | a list |
| a map | an object, keyed as below |

- **Keys are decoded against the type's tables.** A key the type's `keys/0` has becomes the atom; any other stays a string, at its own spelling, for the type's `validate/1` to refuse (§5). In the value, an atom key must be one of the type's keys (else `:unknown_key` when written), and a string key must not be spelled like one (`:key_spelling`), since it would read back as the key. A key that is neither an atom nor a string is `{:type, :name}`, and a string key that is not UTF-8 `{:type, :utf8}`, each when written. **A map form's keys are strings,** as JSON's are: `from_map/3` (and `read/3` of a map form) refuses any other key, an atom included, as `{path, {:type, :string_key}}` at the key's path, every one reported, and never raises on one.
- **A name map's keys are names, whatever their spelling.** At a map the type's `name_map?/1` says is a name map, a string key is written as the name it is (escaped as below when it starts with `$`) and read back as that string, never as a type key, so a style named `"fill"` stays `"fill"`; no `:key_spelling` applies. Names are strings (§1), so an atom key there, a type key included, is `{:type, :name}` when written. Every other map is a node, keyed as the previous rule says. **Below a tag a map's place is its place in the payload:** `name_map?/1` is asked `{:tag, tag}` followed by the map's path within the payload (`[{:tag, "$use"}, "local", :styles]`), never the path from the document's root, so a payload reads alike wherever its tag stands. A type writing a payload part with `encode_term/3` gives its place as `at` (`[{:tag, "$use"}, "local"]`), so writer and reader ask the same question; with no `at` every map in the term is a node, as it reads where the type answers `false`.
- **Values JSON can't express use one table of `$` tags.** A tag is a one-key object whose key starts with a single `$`. Each type declares its table with `use Macaw.Layers.Tags`, listing its live, retired and renamed tags; the kernel's `$atom`, `$time` and `$version` are live in every table. `Macaw.Layers.Tags` supplies:
  - `tag/2`, a macro in the table's module that refuses at compile time a literal tag the table does not list as live, so nothing is written that a reader would refuse;
  - `read/2`, which holds a parsed document to the table: a renamed tag is read under its new name, and an unknown or retired tag is refused at the path of its object, `{:unknown_tag, tag}` or `{:retired_tag, tag, why}`, never read as data;
  - **escaping:** a data key that starts with `$` is written with one more `$` and read back with one fewer, so data may hold any key, and `$$` never names a tag. The stamp `"$version"` at a document's root is not data and is not escaped.
- A live tag the type writes is read by its `decode_value/2`; one it doesn't read is `{path, {:unknown_tag, tag}}`.
- **A form holds no functions, and no document holds credentials or source configuration.** A function, a PID, a reference, a port, a tuple, a struct the type doesn't write or an improper list has no form, and is refused at its path as `{:type, :term}` when written (`to_map/2`, `to_json/2`), and so is each in a map form when read (`from_map/3`, and `read/3` of a map form), never a raise (#37): a map form is the decoded document's shape, so the tag walk and the `depth` and `items` gate take a struct or an improper list there as a leaf, and the reader refuses it; whether a value may hold one is the type's `validate/1` to say. Credentials and source configuration are the host's; a document names sources and state by name only ([macaw_compose 01](https://github.com/dcoai/macaw/blob/main/spec/01-vocabulary.md#vocab-data)).

```test:forms-round-trip
over generated valid values (type keys, string names, atoms of the type, UTC times, nesting, $-keys), from_map(to_map(v)) is {:ok, v} and read(to_json(v)) reads it back, the stamp dropped; to_map(from_map(m)) is {:ok, m} for the map forms written
```

```test:forms-json-stamp
to_json/2 stamps the type's current version where the type has a version line and writes no stamp for a type without one; read/3 of the JSON form and of the map form give the value, gates/3 the stamped map form, and a newer stamp or a $atom the type lacks is refused before the value is judged
```

```test:forms-terms
each kernel term has the map form the table gives, an atom spelling outside atoms/0 is the unknown-atom fault naming it, a $time that is not an ISO 8601 UTC time is the time fault, and no atom is made reading either
```

```test:forms-keys
a type key reads as its atom and any other key stays a string; writing an atom key the type lacks is :unknown_key, a string spelled like a type key is :key_spelling, and an integer key is {:type, :name}, each at its path
```

```test:forms-name-maps
at a name map a name spelled like a type key, or starting with $, round-trips through the map and JSON forms as its string, and an atom key there is {:type, :name}; at a node a string spelled like a type key is still :key_spelling; below a tag a map is asked at its place in the payload, as encode_term/3 writes it at; a type without name_map?/1 reads and writes every map as a node; over generated values with such names at name positions, from_map(to_map(v)) is {:ok, v}
```

```test:forms-utf8
to_map/3 and to_json/3 refuse a string that is not UTF-8, a value or a key, as {:type, :utf8} at its path, every one reported; over generated values holding such strings and atom keys, to_json/3 answers {:ok, json} or faults, never a raise
```

```test:forms-string-keys
from_map/3, and read/3 of a map form, refuse a key that is not a string, an atom included, as {:type, :string_key} at the key's path, every one reported; over generated map forms with atom keys and strings that are not UTF-8, from_map/3 answers {:ok, value} or faults, never a raise
```

```test:forms-no-functions
a function, a PID, a reference, a tuple and a struct the type doesn't write are each {:type, :term} at their path, all reported
```

```test:forms-map-form-terms
in a map form, a struct, a tuple, a function, a PID, a reference, a port and an improper list are each {:type, :term} at their path, all reported, from from_map/3 and read/3 alike, and the tag walk leaves a struct as it is; over generated map forms holding such terms, from_map/3 and read/3 answer faults, never a raise
```

```test:forms-own-values
a type's own value is written by encode_value/1 under its live tag and read back by decode_value/2, and a live tag decode_value/2 doesn't read is :unknown_tag; encode_term/2 writes one term's map form for a payload of the type's own, or its faults by path
```

```test:tags-read
a renamed tag reads as its new name, an unknown and a retired tag are refused at their object's path with their words, all of them ordered by path, and a $$ key is data
```

```test:tags-escape
escape/1 and unescape/1 are inverses on every string key, a $ key gains one $, and the root stamp is written and read unescaped
```

```test:tags-compile
tag/2 with a literal tag the table lacks is a compile error naming the table, a computed one is checked when called, and a table listing a tag that doesn't start with a single $ fails to compile
```

## 7. The digest {#kernel-digest}

**A value's digest fingerprints the term itself, never a representation of it.** The canonical encoding and digest are macaw_base's (`Macaw.Base.Encoding.digest/1`, `encode/1` and `version/0`, and the `Macaw.Base.Digest` protocol, [macaw_base 01 §5](https://github.com/dcoai/macaw_base/blob/main/spec/01-base.md#base-digest)), moved from `Macaw.Layers.Document` unchanged byte for byte, and specified and tested there. A value has one digest however it was built and whatever form it is later written in. Its map form or JSON form, which the kernel's Form writes, is another term with a digest of its own, so identity never depends on a representation existing (macaw#188). Records, base renders and bundles cite a value by it.

```test:kernel-digest-cite
a value built two ways has one digest, any change to it is another, and its map form, which Form writes, is a different term with a digest of its own
```


## 8. Untrusted strings {#kernel-untrusted}

**Untrusted strings are sanitized where they are read and escaped where they are written,** and **URLs are checked by a host policy** before a document may use one. Which strings and URLs a document holds is the document type's to say; the kernel supplies the checks so every type applies them the same way.

### 8.1 Untrusted text {#kernel-untrusted-text}

A document may come from a tenant or a store, so a string it holds that is written into CSS, SVG or a page is untrusted. **It holds only what its context can carry, judged on the value** by the type's `validate/1` (or, for a theme, its construction), so a value built in Elixir is held to the same rules as one read. `Macaw.Layers.Untrusted` has the checks, and `check(kind, value, path)` gives the fault, `{path, {:unsafe, kind}}`:

| Kind | A string of this kind | Refused |
|---|---|---|
| `:font_family` | a font family list, `Inter, 'Segoe UI', sans-serif`: commas, spaces and quotes stay | `<`, `>`, `/`, `;`, `{`, `}`, `\`, a control character (C0, DEL, C1), invalid UTF-8, and a quote left open, which would run past its declaration |
| `:class` | one or more CSS class names separated by spaces, each `-?[_a-zA-Z][_a-zA-Z0-9-]*` | anything else: the empty string and a non-string among them |
| `:identifier` | one CSS identifier, `-?[_a-zA-Z][_a-zA-Z0-9-]*`, for a type's own names written into CSS (an adopter's keyframes) | anything else |

**The kernel's own untrusted text is a theme's** ([04 §2](04-themes.md#themes-theme)): its `font_family`, and in each of its own palette entries (a node, or each node of a list entry, at its index) a string `font.family` and a `class`. A theme document refuses each at its path (`[:theme, :font_family]`, `[:theme, :styles, name, :font, :family]`, `[:theme, :styles, name, i, :class]`) beside its contract faults, and `Theme.new/1` and `merge/2` answer the same faults (`new!/1` and `merge!/2` raise naming the path and the rule). A theme's `defaults` is an adopter's node, not read by the kernel: the adopter judges what it writes from it with these checks. `Fault.format/2` words the faults.

**Escaped where written.** A writer never relies on the reader. The theme's stylesheet (`Macaw.Layers.Theme.Sheet`) writes `<`, `>`, `;`, `{`, `}`, `\` and every control character in a value as CSS escapes (`;` as `\3B `, a line break as `\A `), so a value never ends its declaration or its rule, nor a `<style>` around the sheet. Quotes are written as they are, since a family list needs them; the reader refuses one left open. Strings written into HTML (the core's cells, its built-in table) are escaped by HEEx and `Phoenix.HTML`.

```test:untrusted-text-checks
font_family?/1 passes a family list with quotes and commas, and refuses markup, rule, escape and control characters (C1 too), invalid UTF-8 and an open quote; class?/1 passes space-separated class names and refuses the rest; identifier?/1 is one name; check/3 is the fault at the path
```

```test:untrusted-text-theme
a theme document refuses an unsafe font_family, palette font.family (in a node and in a list entry) and class at their paths, the JSON form of an injection too; Theme.new/1 answers the fault at the path; every built-in theme passes
```

```test:untrusted-text-escape
the stylesheet writes a value's rule and control characters as CSS escapes, so a value that skipped the checks adds no declaration
```

### 8.2 The URL term {#kernel-url}

**A URL a document holds is a kernel term,** `%Macaw.Layers.Url{text, subdomains}`: the text as written, and for a template whose host rotates over `{s}`, the subdomains it rotates over (`[]` otherwise). It is not a string with a check beside it: as a term of its own type, every URL in any document is found by its type, so a host's policy (§8.3) judges every type's URLs the same way and no document type lists its URL fields. `%URI{}` is not used, since it holds no template.

**Well formed is the value's,** and every host agrees on it. `Url.new(text, subdomains: [...])` returns `{:ok, url}` or `{:error, reason}`:

| Reason | The text |
|---|---|
| `:relative` | has no scheme (`/path`, `//host/path`, `host/path`); a scheme is a letter, then letters, digits, `+`, `-` or `.`, then `:` (RFC 3986) |
| `:malformed` | holds whitespace, a control character (C0, DEL, C1) or invalid UTF-8; has a `{` or `}` that is not a placeholder, a placeholder being `{name}` with `name` lower-case letters, digits and `_`; or is a `data:` URL without its `,` |
| `:userinfo` | has a user or a password before its host (`https://user:secret@host/`): a document never carries a credential |
| `:no_host` | is an `http:` or `https:` URL with no host |
| `:subdomains` | has `{s}` outside its host; has a `{s}` host with no subdomains, or subdomains with no `{s}`; or names a subdomain that is not a host label |

Every scheme is well formed, `javascript:` among them: whether one may be used is the policy's, never the value's. `scheme/1` (lower-cased), `hosts/1` (lower-cased; one per subdomain for a `{s}` host; an IPv6 literal in its brackets; `[]` without a host) and `data_type/1` (a `data:` URL's media type, lower-cased) are what a policy reads.

**Its form is the `$url` tag,** live in every table (§6). The reader builds the URL through `new/2`, so a URL read is well formed; the writer judges a URL again as it writes it, so a struct built around `new/2` is refused at its path as `{:url, reason}` and nothing is written that the reader would refuse. A fault names the reason, **never the URL**: it may carry a credential, or be meant to mislead whoever reads a log. **Its digest** is a struct's (§7): its text and its subdomains, so two documents digest alike exactly when their URLs are written alike.

```test:url-term-structure
each structural refusal (relative, malformed, userinfo, no host, subdomains) and what passes, every scheme among it; scheme/1, hosts/1 and data_type/1 read a URL as a policy does
```

```test:url-term-form
a URL's map form is $url, a template's with its subdomains, read back through new/2, and a reader refuses another payload as {:type, :url} and a text that is no URL as {:url, reason} at its path; a struct that skipped new/2 is refused when written; no fault's words quote a URL; over generated URLs, templates and data URLs among them, the map and JSON forms round-trip
```

```test:url-term-digest
a document holding a URL digests alike for the same text and subdomains, and apart for another text or other subdomains
```

### 8.3 The URL policy {#kernel-url-policy}

**Whether a URL may be used is the host's.** The host knows where its documents come from and what its pages may load, so its policy is its intent: a value, `Macaw.Layers.Url.Policy`, built once and passed to the reads it makes. It is never application config, and never part of a document's value: a document is well formed everywhere (§8.2) and allowed or not by the host that reads it.

**Closed by default, and bounded.** `Policy.new(opts)` allows exactly what it names, and `Policy.new([])` allows nothing:

| Key | Allows | Default |
|---|---|---|
| `schemes` | a list drawn from `"https"`, `"http"` and `"data"`: no other scheme can be allowed (`javascript:`, `file:`, `ftp:` never) | `[]` |
| `hosts` | `:any`, or a list of hosts (an IPv6 literal in its brackets) and `"*.domain"`, any host under the domain (not the domain itself), lower-cased and matched without regard to case | `[]` |
| `data` | a list drawn from `"image/png"`, `"image/jpeg"` and `"image/webp"`, the types a `data:` URL may have: `image/svg+xml` can carry script, and no other type can be allowed | `[]` |

`Policy.new/1` answers `{:ok, policy}` or every fault of `opts` by key, all at once: an unknown key, `:unknown_key`; a scheme or a data type outside its set, `{:enum, allowed}` at its index; a host that is not one, `{:type, :host}` at its index; a key's value of the wrong shape, `{:type, …}`; `data` types without the `data` scheme, `:needs_data_scheme` at `[:data]`, and the reverse, `:needs_data_types` at `[:schemes]`. What can never be allowed is a mistake, not a setting, and `Policy.new!/1` raises `ArgumentError` exactly there, for a policy written in code. The loosest policy a host can write is https and http to any host, and those images.

**A read may be stricter than its host, never looser.** `Policy.narrow(policy, opts)` takes `new/1`'s keys and keeps, for each key given, only what both allow: the schemes and data types in both, and the hosts the read names that the policy covers (a host it names or a wildcard covers, or a wildcard under one of its own); `:any` narrows to the other's list. A key not given keeps the policy's. It answers `{:ok, policy}`, or `opts`' faults as `new/1` gives them; `narrow!/2` raises there.

**What a policy refuses**, `Policy.allows(policy, url)`, `:ok` or `{:error, reason}`, read from the URL's text:

| Reason | The URL |
|---|---|
| `:http` | is `http:`, where the policy allows `https:` and not `http:` |
| `:scheme` | has a scheme the policy does not allow (and the case above does not apply) |
| `:data_type` | is a `data:` URL of a type the policy does not allow |
| `:host` | has no host, or a host the policy does not list; a `{s}` host is checked once for each of its subdomains, and refused if any one is |

**Every URL a value holds is held to it.** `Policy.check(value, policy)` walks the value, its maps, lists, tuples and structs, and gives `{path, {:url, reason}}` for each URL the policy refuses, ordered by path. `Form.read/3` takes `urls:`, the policy, and runs `check/2` last, once the type has judged the value; without `urls:` it reads under the empty policy, `Policy.new([])`'s, so a document from elsewhere uses no URL its host has not allowed. A `urls:` that is not a policy is `{:type, :url_policy}` at `[:urls]`, before anything is read. A document holding no URL reads as it did. Like a structural refusal, a policy's fault names the path and the reason, **never the URL**, and `Fault.format/2` words it.

```test:url-policy-rules
https passes and javascript, file, ftp and a relative URL do not; data is png, jpeg or webp and only the types named, never svg; http passes only where the policy allows it, and narrowing cannot loosen that; a host list, its *.domain and its {s} checked per subdomain, case aside, an IPv6 literal, and a read narrowing it; a refusal names the path and the reason, never the URL
```

```test:url-policy-new
new([]) allows nothing and new/1 normalizes hosts; an unknown key, a scheme or data type outside its set, a bad host, and data types without the data scheme (or the reverse) are each a fault by key and index, all at once and worded by the kernel, new!/1 raising exactly there; narrow/2 answers bad options as faults too
```

```test:url-policy-read
read/3 without urls: refuses every URL, reads it under a policy that allows it, refuses a urls: that is no policy as a fault at [:urls], and reads a document with no URL as it did; check/2 finds every URL in maps, lists, tuples and structs, ordered by path
```

## 9. Optional callbacks {#kernel-callbacks}

**An optional callback is found whether or not its module is loaded.** A behavior's optional callbacks (a type's `encode_value/1`, `decode_value/2`, `identity/2`, `inline/2`, `current/0` and the rest) are asked for through macaw_base's `Macaw.Base.Callback.exported?/3` ([macaw_base 01 §6](https://github.com/dcoai/macaw_base/blob/main/spec/01-base.md#base-callbacks)), which loads the module before it answers, so a bare `function_exported?/3` never silently takes the path of a type that lacks the callback because the module wasn't loaded yet. Every site in the kernel that asks for one goes through it.

CI refuses a bare `function_exported?/3` anywhere in `lib/` (`ci/callbacks.exs`).

```test:callbacks-unloaded
with the type module unloaded first, exported?/3 finds its callback, encode_term/2 writes the type's own value, from_map/2 reads it back, and the cascade replaces an element by its identity; a module that doesn't exist raises
```
