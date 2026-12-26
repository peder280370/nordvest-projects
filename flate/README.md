# flate

Compression for [Nordvest](https://github.com/peder280370/nordvest-lang): deflate and inflate (RFC 1951), the zlib format
around them (RFC 1950), and the Adler-32 checksum. A library; it depends on nothing but the standard library.

```
import flate.zlib

let bytes = Zlib.decompress(data)?        // Bytes → Result<Bytes>
let packed = Zlib.compress(bytes)         // Bytes → Bytes
```

| Module | Has |
|---|---|
| `flate.inflate` | `inflate(data)? → Bytes` for a bare DEFLATE stream; `inflateFrom(values, start)?` also says where the stream ended |
| `flate.deflate` | `deflate(data) → Bytes`, a bare DEFLATE stream |
| `flate.zlib` | `Zlib.decompress(data)?`, which checks the header and the checksum; `Zlib.compress(data)`; `Zlib.store(data)`, a valid stream that holds the bytes uncompressed |
| `flate.adler` | `adler32(bytes) → int` |

The compressor looks for the longest repeat among up to 48 earlier places in the last 32768 bytes,
without looking a byte ahead, and writes blocks of 32768 literals and copies, each with Huffman
codes of its own. On the rows of a rendered picture it comes within 5% of zlib at its highest
level. It writes no stored or fixed-code blocks of its own, and the header of a block is not
run-length coded, so a very small input gains nothing (`Zlib.compress` then stores it).

```
nv test                 # the example clauses and tests/*.nv (streams made by a real zlib)
nv prove src/adler.nv       # Lean proves that the sums stay below 65521 and the checksum fits 32 bits
```
