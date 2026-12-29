# Nordvest projects

Test projects for [Nordvest](https://github.com/peder280370/nordvest-lang), written outside the
compiler's repository. They are here to find out what it is like to write real programs and
libraries in the language with an installed `nv`: packages, dependencies, tests and proofs.

They are test material, not products. Each does a small part of its job, chosen to exercise the
language and its tools.

![A gallery, with three pictures by the same program on its wall](tracer/pictures/gallery.png)

This picture was made by one of them: [`tracer`](tracer) followed the light of the room on the
graphics processor and wrote the PNG file, and the three pictures on the wall are its own, of
other scenes (`./tracer gallery --denoise`).

| Project | Kind | What it does | Depends on |
|---|---|---|---|
| [`flate`](flate) | library | Compression: deflate and inflate (RFC 1951), the zlib format, Adler-32 | |
| [`pdf`](pdf) | library | Reads PDF files: the text of their pages, for a small subset of the format | `flate` |
| [`web`](web) | library | A web application over `std.http`: routes, pages from templates, error pages, settings | |
| [`pdftext`](pdftext) | program | Prints the text of a PDF file, or shows it in a browser (`--serve`) | `pdf`, `web` |
| [`tracer`](tracer) | program | Renders scenes on the graphics processor as PNG pictures | |

Each project is a Nordvest package: a directory with an `nv.pkg`, its sources in `src/` and its
tests in `tests/`. Each names what it depends on as it is released, a tag of this repository, and
has an `nv.local` beside its `nv.pkg` that builds from the directory next to it instead. So
checked out together, as they are here, they build from each other's sources, and `nv` says so
on each build; `--released` builds with the tags.

## Using them

You need `nv` on your `PATH`, which needs Java 25 and Clang; see
[building Nordvest](https://github.com/peder280370/nordvest-lang/blob/main/docs/building.md).

```
cd pdftext
nv run -- some.pdf        # build and run: the text of the file
nv build                  # writes ./pdftext
```

`tracer` is the other program (`nv build --release`, then `./tracer`, which writes `spheres.png`;
`./tracer --list` names the scenes, and its [README](tracer) shows a picture of each). In any of
the five:

```
nv check                  # compile errors, without building
nv test                   # the tests in tests/ and the examples in the sources
```

`flate` and `pdf` also have contracts that Lean proves (this needs
[elan](https://github.com/leanprover/elan)):

```
cd flate && nv prove src/adler.nv
cd pdf   && nv prove src/parser.nv && nv prove src/filters.nv
```

## Depending on one from another package

Each project is tagged with its version, `<project>/v<version>`, so a package anywhere can
depend on one from git:

```
nv pkg add pdf --git https://github.com/peder280370/nordvest-projects --dir pdf
```

That writes `pdf = { git = "…", version = "0.2.0", dir = "pdf" }` into `nv.pkg`, fetches it
(and `flate`, which it needs) and writes `nv.lock`, the list of what the build holds. The
projects depend on each other the same way.

## What they are for

- **A test of the toolchain.** Everything here is built with an installed `nv`, as packages of
  their own, and not from inside the compiler's checkout.
- **A source of findings.** Errors and gaps met while writing these projects were fixed in the
  compiler, or are listed among the known limits of its
  [status](https://github.com/peder280370/nordvest-lang/blob/main/docs/status.md).
- **Evidence for the language's design.** Their code was read for what the language makes easy
  and what it makes clumsy, and comprehensions that build maps, lazy sequences and `??` with a
  way out came of it
  ([the decision record](https://github.com/peder280370/nordvest-lang/blob/main/docs/decisions/ADR-012-language-choices.md)).

Each project's own README says what it covers and what it leaves out.
