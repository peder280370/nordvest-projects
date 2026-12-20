# pdftext

Prints the text of a PDF file. A [Nordvest](https://github.com/peder280370/nordvest-lang) program; it depends on
[`pdf`](../pdf) by path, which depends on [`flate`](../flate).

```
nv build                          # writes ./pdftext
./pdftext paper.pdf               # the text of every page
./pdftext --page 2 paper.pdf      # one page, counted from 1
./pdftext --marks paper.pdf       # "--- page n ---" before each page
./pdftext --info paper.pdf        # version, page count, title, author

nv run -- paper.pdf               # without building first
```

It exits with 0 when the text was printed, 1 when the file could not be read, and 2 when the
command line was wrong. What it can and cannot read is what [`pdf`](../pdf) can.

```
nv test                 # option parsing
tests/run.sh            # builds the program and runs it on tests/files/printed.pdf
```
