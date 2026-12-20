# pdf

Reads PDF files in [Nordvest](https://github.com/peder280370/nordvest-lang): the text of their pages. A library; it depends
on [`flate`](../flate) by path.

```
import pdf

let doc = Pdf.open("paper.pdf")?
println(doc.pageCount)
println(doc.text()?)                      // or doc.pageText(0)?
```

A small subset of the format, chosen to read ordinary files:

- **Read:** files that are not encrypted; objects in the file and in object streams (PDF 1.5);
  streams in FlateDecode (with PNG predictors), ASCIIHexDecode and ASCII85Decode; fonts with a
  ToUnicode map, and simple fonts taken as WinAnsiEncoding.
- **Not read:** encrypted files (an error says so); LZW and the image filters; fonts without a
  ToUnicode map that use an encoding of their own or two-byte codes (their text comes out wrong
  or not at all).
- **Order and spacing:** text comes in the order the page shows it, which is the reading order
  for most files and not for all (columns, a page drawn bottom first). Where each piece lands
  is worked out from the matrices and the widths of the glyphs: a piece at another height starts
  a line, and one that begins clear of where the last ended starts a word. So a file that places
  every glyph by itself reads as words, and one that never writes a space still gets them.
- **Known to come out wrong:** simple fonts whose encoding is not WinAnsi (MacRomanEncoding, a
  `Differences` array): accented letters and ligatures are the wrong characters. Japanese and
  Korean fonts without a ToUnicode map give nothing. Text turned on its side has not been tried.

| Module | Has |
|---|---|
| `pdf` | `Pdf`: `open`, `parse`, `pageCount`, `pageText`, `text`, `version`, `title`, `author` |
| `pdf.objects` | `PdfObject`, the sealed class of what a file is made of |
| `pdf.parser` | `PdfParser`: bytes into objects, for files and for page content |
| `pdf.document` | `Document`: every object of a file by number, references, streams, the page tree |
| `pdf.filters` | The stream filters |
| `pdf.fonts` | `Font` and `CMap`: what the bytes of a shown string mean |
| `pdf.matrix` | `Matrix`: where a point of the content lands on the page |
| `pdf.text` | `textOf(content, fonts)`: the text a content stream shows |

```
nv test                 # example clauses and tests/*.nv, which build small PDF files in memory
nv prove src/parser.nv      # hexValue stays in [-1, 15]
nv prove src/filters.nv     # the Paeth predictor returns one of its three arguments
```
