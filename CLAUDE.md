# CLAUDE.md

Guidance for Claude Code when working in this repository.

## What this is

Test projects for [Nordvest](https://github.com/peder280370/nordvest-lang), a statically typed,
compiled language with mathematical notation. They are written outside the compiler's repository
to find out what it is like to write real programs and libraries in the language. They are test
material, not products: a finding about the language or its tools is as much a result here as
working code.

| Project | Kind | What it does | Depends on |
|---|---|---|---|
| `flate` | library | deflate and inflate (RFC 1951), the zlib format (RFC 1950), Adler-32 | |
| `pdf` | library | the text of the pages of a PDF file, for a small subset of the format | `flate` |
| `web` | library | a web application over `std.http`: routes, pages from templates, error pages, settings | |
| `pdftext` | program | prints the text of a PDF file, or shows it in a browser (`--serve`) and keeps what it read in a database (`std.sql`, PostgreSQL) | `pdf`, `web` |
| `tracer` | program | renders scenes on the graphics processor as PNG pictures | |

The compiler's checkout is expected beside this one, at `../nordvest-lang`. Its `CLAUDE.md` has
the language reference, its `docs/status.md` what runs and the known limits, and its
`docs/roadmap.md` what is still to be built; `nv guide` prints a short reference to the language
as it runs.

## Commands

`nv` must be on `PATH` (it needs Java 25 and Clang). Run these inside a project:

```bash
nv check                  # compile errors in every file, without building
nv test                   # tests/*.nv, and the example clauses in src/
nv test tests/x_test.nv   # one test file
nv run -- args            # pdftext and tracer: build and run the entry
nv build                  # pdftext and tracer: writes ./pdftext or ./tracer (tracer: --release)
nv prove src/adler.nv     # Lean proves the contracts of the pure functions (needs elan)
nv fmt src/x.nv --check   # see "Conventions" before formatting anything
nv explain <code>         # what an error code means
nv api <module | symbol>  # the standard library
nv example <words>        # a program known to run for a feature
pdftext/tests/run.sh      # builds pdftext, runs it on a real PDF file, and serves it to curl (starts the PostgreSQL of pdftext/docker-compose.yml)
```

After a change, run `nv check` and `nv test` in the project and in the projects that depend on
it (`flate` → `pdf` → `pdftext`, `web` → `pdftext`; `tracer` stands alone), then `pdftext/tests/run.sh`. Run
`tracer`'s tests with `NV_GPU=off` as well. The proofs that must keep going
through: `flate/src/adler.nv`, `pdf/src/parser.nv`, `pdf/src/filters.nv`.

If `nv` here is a link to the compiler's checkout, it runs that checkout's JAR: after a change
to the compiler, rebuild it there (`./gradlew :tools:fatJar`) before trusting a result here.

## Layout

Each project is a package: a directory with an `nv.pkg`.

```
pdf/
    nv.pkg              name, version, license, [dependencies] by path or from git
    nv.local            checkouts to build from in place of what nv.pkg names: flate = { path = "../flate" }
    src/                the modules: src/fonts.nv is pdf.fonts, src/pdf.nv is pdf
    tests/              files with @test functions; no module of the package
```

- A module's name is `<name in nv.pkg>.<path from src/>`. The directory's own name is never used.
- No `module` line is needed; one that disagrees with the file's place is an error.
- A test imports the package by name (`import pdf.fonts`). Code shared by several tests is a
  file beside them, imported as a file.
- `pub` is exported, `pub(pkg)` is for the package and its tests, the default is the file.

What is in each:

- **flate**: `adler` (the checksum, with proved contracts), `inflate` (`BitReader`, Huffman
  codes, the three kinds of block), `deflate` (`Matcher` finds copies, `lengthsOf` and `codeOf`
  make a block's codes, `BitWriter`), `zlib` (`Zlib.decompress`, `Zlib.compress`, `Zlib.store`).
- **pdf**: `objects` (the sealed class `PdfObject`), `parser` (bytes into objects), `filters`
  (stream filters), `document` (every object by number, references, the page tree), `fonts`
  (`Font` and `CMap`: what the bytes of a string mean, and how wide the glyphs are), `matrix`
  (where a point lands on the page), `text` (the text a content stream shows), `pdf` (the
  class `Pdf` that a user of the library calls).
- **web**: one module, `web`: the class `App` (a `Router` and `Templates` of the standard
  library, with pages read from a directory of templates and kept, error pages, the catching
  of panics, a log, and `serve(settings)`).
  It has sessions on a signed cookie (`app.session(req)`) and refuses requests from other sites
  that would change something, and answers over https with a certificate (`app.secure`).
  Who may ask is in modules of their own under `src/auth/`: `web.auth.basic`, `web.auth.signin`
  (the routes and guards of signing in with an identity provider) and `web.auth.oauth` (the protocol,
  which must not import `web`: it is to be able to move into the library). A whole sign-in is tried
  by `pdftext/tests/signin.sh` against the Keycloak of `pdftext/docker-compose.yml`.
  What it reads it keeps in a PostgreSQL (`store`, over `std.sql.postgres`), which is the other service of
  that file: `docker compose up -d postgres` in `pdftext` before `nv test` or `nv run -- --serve` there.
  A test has a store of its own (`Store.scratch`: temporary tables, gone with the program).
- **pdftext**: `options` (the command line), `main`, and for `--serve` `site` (the routes and
  handlers, on an `App`) with its pages in `templates/*.html` and what they name (stylesheet, picture)
  in `static/`, both found from the working directory and then beside the built program. A page is changed there, never in a string.
- **tracer**: `vec`, `shapes`, `camera`, `picture`, `mesh` and `scene` describe a scene with
  classes; `tree` sorts the shapes into boxes within boxes; `Scene.pack` lays it all out in
  Buffers (`World`), the planes first and the rest leaf after leaf of the tree; `trace` is the
  kernel (`radiance`, and `surfaceAt`, `colourAt`, `calmed`, `smoothed` for the denoiser), which
  computes with numbers, `f64x4` and structs of numbers only since it runs inside the `gpu`
  expressions of `render`; `png` writes and reads the picture; `scenes` holds the scenes by
  name; `options` and `main` are the command line. The layout of the rows is in the comment
  at the top of `trace.nv`: change it there, in `scene.nv` and in `scene_test.nv` together.
  Run its tests with `NV_GPU=off` too. `pictures/` holds the README's renders, and the scene
  `gallery` hangs three of them on its wall, so render it after the others.

## Conventions

- **Flat code.** No function nests more than three constructs deep. Use an early `return` or
  `continue`, `??` on a nullable or a `Result`, `match` on strings and number ranges, and small
  named functions or a small class that holds a loop's state. Where a loop only selects, tests
  or sums, write a comprehension (also one that builds a map, `[k: v for …]`), `∈` / `∉`,
  `∀` / `∃` / `∑` or `reduce`. A value that may be missing is dealt with where it is taken:
  `x ?? → v`, `a ?▷ f(_)`; a function gives `int?` and not -1. A function that produces
  elements one at a time is a `Sequence<T>` with `yield`.
- **Do not add to the language to make this code nicer.** Where Nordvest lacks something, write
  the code with what exists and record the gap (see below). Proposals wait for a decision.
- **A mistake while writing Nordvest is a finding.** If a program fails to compile or runs wrongly
  because the language or library was guessed wrong, fix the program, then ask what would have
  stopped it: a better error, a name the library should accept, a line in `nv guide`. Fixes to
  diagnostics belong in `../nordvest-lang`; anything not fixed at once goes under "Open
  findings" in its `docs/roadmap.md`.
- **Every public declaration has a doc comment**, and each file opens with one that says what
  the file is and shows how it is used.
- **Tests and proofs go with the code.** A new function gets a test or an `example` clause; a
  pure function with an arithmetic contract is worth an `ensures` that `nv prove` can prove.
- **Do not run `nv fmt` over these files** for now: it changes more of the layout than it
  should (the known limits of the compiler's `docs/status.md`).
- **Scope stays small.** Quality of text extraction is not the goal; say in the project's
  README what is read and what is not, and keep that list true.
- Generated files stay out of git: `.nv-cache/`, built binaries, `.ll` and `.lean` files.

## Things that are easy to get wrong

- A `match` with its arms on lines of their own cannot stand inside brackets: give it a function.
- `assertTrue` takes the condition only, no message.
- `x!` after a nil check is an error: the value is already known not to be nil there.
- A bare `→` is not a statement; a function without a result leaves with `return`.
- Several values in one match arm are joined by `|`: `"Td" | "TD":`.
- A word of the language (`then`, `where`, `by`) names no variable, parameter or top-level function; a
  method or a field may have it.
- `xs.pop()` gives the element, not a nullable; test the length first.
- The constant is `ℯ` (`math.e`); `e` is a name like any other.
- `%` is what `÷` leaves, with the sign of the divisor: `-7 % 2` is 1. `a.remainder(b)` is C's.
- `+ - *` on `int` that overflow stop the program, except in a release build; a hash that is meant
  to wrap says `wrappingMul`.
- A `Result` in a string is an error: `{r ?? other}`, or `r.toString()` to show it. `x?` needs a
  function that returns a `Result`; `f() ?? e → other(e)` names the error where it is dealt with.
- "Between" is a chain: `0 ≤ i < n`.
- A `pure fn` reads a top-level `let` array only while the whole program reads it in place
  (`T[i]`, `x ∈ T`, `for x in T`); passed to a function it is no longer a constant.
- `a = a + b` copies all of `a`; `a.pushAll(b)` appends.
- A function's body goes on the line below its `fn` line, and so does the body of an `if`.
- `nv prove` leaves out a function that shifts bits, and one written with a comprehension, a
  sequence or `?▷`.

## Known limits

- `pdf` reads simple fonts as WinAnsiEncoding whatever they say, and gets nothing from fonts of
  two-byte codes without a ToUnicode map. Encrypted files are refused with an error.
- The projects depend on each other from git, by the tag `<project>/v<version>` (as a package
  elsewhere would: `nv pkg add pdf --git <url> --dir pdf`), and each `nv.local` puts the
  directory beside it in place of the tag, so work on `flate` shows in `pdf` at once. `nv test
  --released` builds with the tags, as a machine with one project checked out would. A release
  is a new `version` in the project's `nv.pkg` and that tag on the commit; a project that needs
  it then raises the version on its line and runs `nv pkg install`. `flate` and `pdf` are at
  0.2.0 and tagged; `tracer` and `web` have no tag yet, and `pdftext` names `web` by path until it has. None states a `license` yet.
