# 05 — Text measurement {#text}

**How wide a text is, and the lines it wraps to, is asked through one seam** (#42, #59, as visualize#932). Box sizes, legend wrapping, label fit, margins and table column widths all depend on a text's width, and every layer above macaw_layers lays text out: macaw_compose's tables, tiles and surfaces, macaw_frame's legends and labels, visualize's charts. A seam held in one of them could not serve the others, so it lives here, beside the themes that own the fonts (spec/04 §2.1). It estimates now; a font library measuring glyphs implements the same behavior when it ships, and nothing above the seam changes.

| Module | What it is |
|---|---|
| `Macaw.Layers.Text.Metrics` | the behavior a measurer implements (§1) |
| `Macaw.Layers.Text.Estimate` | the estimating measurer, the default (§2) |
| `Macaw.Layers.Text` | measuring through a measurer passed in, and the font a theme names (§3) |
| `Macaw.Layers.Text.Measurer` | a resolved measurer: a measurer and a font judged once (§4) |

## 1. The seam {#text-seam}

A **measurer** is a module implementing `Macaw.Layers.Text.Metrics`:

| Callback | Contract |
|---|---|
| `width(text, font, size) :: number()` | the width of `text` set in `font` at `size` pixels, in pixels |
| `lines(text, font, size, max_width) :: [String.t()]` | the lines `text` wraps to set in `font` at `size` pixels within `max_width` pixels, broken at word boundaries, in order |

`text` is a string, `font` a CSS font-family string (a theme's `font_family`, §3), and `size` and `max_width` numbers in pixels. `Macaw.Layers.Text` (§3) calls a measurer only with arguments it has judged, so a measurer answers its value bare. A measurer is an adopter's callback: one that raises is the adopter's, and nothing catches it (spec/00 §3).

```test:text-seam-measurer
a module implementing both callbacks is a measurer the seam asks with the arguments as given, its answers returned; a module lacking them, or a term that is no module, is no measurer
```

## 2. The estimate {#text-estimate}

`Macaw.Layers.Text.Estimate` is the estimating measurer, ported from visualize's `Visualize.Chart.Text.width/2`:
- **`width(text, font, size)` is `0.6 × size × String.length(text)`**: 0.6 em per grapheme, whatever the font, `em/0` the 0.6. No font is read, so a wide glyph runs over it. Its widths are exactly, float for float, the ones visualize's estimate and macaw_frame's `Macaw.Draw.Text.width/2` give for the text at that size, so a layout moving onto the seam keeps its numbers and its goldens.
- **`lines(text, font, size, max_width)` breaks at word boundaries.** A newline (`\n` or `\r\n`) always breaks. Each line of the text is its words, separated by whitespace, set greedily one space apart, as many to a line as fit `max_width` by `width/3`. A word wider than `max_width` stands alone on its line, never cut, and a line holding no word is `""`, so `""` is `[""]`.
- **Both answer every input.** An argument of the wrong type is `{:error, faults}`, `{:type, :string}` or `{:type, :number}` at its name (`[:text]`, `[:font]`, `[:size]`, `[:max_width]`), every one at once.

```test:text-estimate-widths
over a corpus of texts (empty, spaces, accents, combining marks, CJK, emoji with modifiers and joiners, tabs, newlines, a long run) at integer, fractional, zero, negative and large sizes, the estimate's widths are the floats macaw_frame's Macaw.Draw.Text.width/2 gives, each identical; over generated texts and sizes they are 0.6 × size × the grapheme count
```

```test:text-estimate-lines
lines/4 breaks at word boundaries: each line fits max_width by width/3, whitespace runs collapse to one space, a newline always breaks, a word wider than max_width stands alone uncut, and over generated texts the lines' words are the text's words in order
```

## 3. Measuring, and the theme's font {#text-measure}

`Macaw.Layers.Text` measures through a measurer:
- **`width(text, font, size, opts \\ [])`** answers `{:ok, width}`, and **`wrap(text, font, size, max_width, opts \\ [])`** `{:ok, lines}`, each the measurer's answer.
- **The measurer is passed in, never configured.** A library reads no application environment (macaw_compose spec/00 §4.4, rule 3, which `ci/rules.exs` enforces), so the caller that lays a text out names what measures it: `metrics: module`, a measurer of §1. Without one it is the estimate (§2), `default_metrics/0`. A layer above passes its own caller's choice on, so one measurer, chosen once at the edge, measures every text of a render.
- **A theme names the font measured.** `font(theme, slot)` is `{:ok, {font_family, size}}`: the theme's `font_family` with one of its size slots, `font_size`, `label_size` or `title_size` (spec/04 §2.1), its atom or its string, read through `Theme.resolve/3` in `:literal` mode (spec/04 §3.1). It is the font and size a text of that kind is set in, which `width/4` and `wrap/5` take as they are.
- **Errors are values** (spec/00 §3). Every function answers `{:ok, value}` or `{:error, faults}`, every fault at once by path, and `format/1` words them. An argument of the wrong type is `{:type, type}` at its name (`[:text]`, `[:font]`, `[:size]`, `[:max_width]`), a theme that is none `{:type, :theme}` at `[:theme]`, and a slot that is no size slot `{:enum, slots}` at `[:slot]`. Options that are no keyword list are `{:type, :keyword}` at `[:opts]`, an option of no such name `:unknown_key` at it, and a `metrics:` that is no measurer (no module, or one without `width/3` and `lines/4`) `{:type, :metrics}` at `[:metrics]`. A measurer answering no width (a number) or no lines (a list of strings) is `{:bad_answer, :width}` or `{:bad_answer, :lines}` at `[:metrics]`.

```test:text-measure-passed-in
a measurer passed as metrics: is the one width/4 and wrap/5 ask, with the arguments as given; without metrics: the answers are the estimate's; font/2 is a theme's font_family with its size slot, its atom or its string, so a theme's fonts reach the measurer; a measurer answering no width or no lines is a fault at [:metrics]
```

```test:text-measure-values
over generated arguments, options and themes, width/4, wrap/5, font/2 and the estimate's width/3 and lines/4 answer a value or faults worded by format/1, never a raise; an argument of the wrong type is a type fault at its name, every one at once
```

## 4. A resolved measurer {#text-resolve}

**Options are judged once per measurer, not once per text** (#62, as macaw_frame#107). `width/4` and `wrap/5` judge their options on every call: the options are a keyword list, `metrics:` a loaded module exporting both callbacks. That costs about three times the estimate's own width, so a caller measuring every label of a render through them pays it per label, and would route around the seam. A **resolved measurer** carries that judgment:
- **`measurer(opts)`** answers `{:ok, measurer}`, a `Macaw.Layers.Text.Measurer`, or `{:error, faults}`. Its options are `font:`, required, the CSS font-family string its texts are set in (a theme's, §3), and `metrics:`, the measurer of §1, the estimate without it. A missing font is `:required` at `[:font]`, a font that is no string `{:type, :string}` there, and every option fault is §3's, every one at once.
- **Every fault of the options comes at resolve time.** A measurer resolved answers each text it is given with a width or its lines; a later call can be at fault only in its own arguments (`{:type, type}` at `[:text]`, `[:size]`, `[:max_width]`) or in the measurer's answer (`{:bad_answer, kind}` at `[:metrics]`, §3). `lines/4` given a first argument that is no resolved measurer is `{:type, :measurer}` at `[:measurer]`.
- **`width(measurer, text, size)`** answers `{:ok, width}` and **`lines(measurer, text, size, max_width)`** `{:ok, lines}`, in the measurer's font. A resolved width costs the measurer's own `width/3` and a constant; resolved lines cost the measurer's own `lines/4` and a check of each line it answers.
- **The conveniences are defined through it.** `width(text, font, size, opts \\ [])` and `wrap(text, font, size, max_width, opts \\ [])` resolve a measurer from their options and their font, then measure on it, so every path gives the same answer, float for float, and the same faults.
- A `Macaw.Layers.Text.Measurer` is built only by `measurer/1`; a struct written by hand is not judged.

```test:text-resolve-paths
over generated texts, fonts, sizes and widths, with the estimate and with a measurer passed in, width/4, width/3 with a font, width/3 on a resolved measurer and the measurer's own width/3 give equal widths, and wrap/5, lines/4 on a resolved measurer and the measurer's own lines/4 equal lines
```

```test:text-resolve-faults
measurer/1 answers every fault of its options at once: a missing font, a font that is no string, options that are no keyword list, an unknown option and a metrics: that is no measurer; the options' faults are those width/4 gives for the same options; and a resolved measurer given well-typed arguments answers a value, never an option fault
```

```test:text-resolve-cost
counted in reductions, a width on a resolved measurer costs the estimate's own width/3 and a small constant, whatever the text's length, and resolved lines the estimate's own lines/4 and a constant per line, under pinned bounds
```

```test:text-resolve-values
over generated arguments and options, measurer/1, width/3 on a resolved measurer or a text, and lines/4 on a resolved measurer or any term answer a value or faults worded by format/1, never a raise
```
