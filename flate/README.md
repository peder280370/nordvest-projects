# flate

Decompression for [Nordvest](https://github.com/peder280370/nordvest-lang): inflate (RFC 1951), the zlib format around it
(RFC 1950), and the Adler-32 checksum. A library; it depends on nothing but the standard library.

```
import flate.zlib

let bytes = Zlib.decompress(data)?        // Bytes → Result<Bytes>
```

| Module | Has |
|---|---|
| `flate.inflate` | `inflate(data)? → Bytes` for a bare DEFLATE stream; `inflateFrom(values, start)?` also says where the stream ended |
| `flate.zlib` | `Zlib.decompress(data)?`, which checks the header and the checksum; `Zlib.store(data)`, a valid stream that holds the bytes uncompressed |
| `flate.adler` | `adler32(bytes) → int` |

There is no compressor: `Zlib.store` writes stored blocks.

```
nv test                 # the example clauses and tests/*.nv (streams made by a real zlib)
nv prove src/adler.nv       # Lean proves that the sums stay below 65521 and the checksum fits 32 bits
```
