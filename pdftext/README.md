# pdftext

Prints the text of a PDF file, or shows it in a browser. A [Nordvest](https://github.com/peder280370/nordvest-lang)
program; it depends on [`pdf`](../pdf), which depends on [`flate`](../flate), and on [`web`](../web) for its pages.

```
nv build                          # writes ./pdftext
./pdftext paper.pdf               # the text of every page
./pdftext --page 2 paper.pdf      # one page, counted from 1
./pdftext --marks paper.pdf       # "--- page n ---" before each page
./pdftext --info paper.pdf        # version, page count, title, author

nv run -- paper.pdf               # without building first
```

The same program is a web site: a page that takes a PDF file and shows the text of its pages.

```
./pdftext --serve                                   # http://127.0.0.1:8080
./pdftext --serve --server.port 9090 --server.host 0.0.0.0
curl -F document=@paper.pdf http://127.0.0.1:8080/api/text      # the same as JSON
curl http://127.0.0.1:8080/api/documents                        # what was read before; /api/documents/1 is one of them
curl -X DELETE http://127.0.0.1:8080/api/documents/1            # forgotten
```

The pages are the files of [`templates/`](templates), written in the templates of `std.template`:
`layout.html` is what the others stand in, `index.html` the form, `text.html` what a file holds, and
`error.html` what is shown when something goes wrong. They are read when the site starts and kept.
What the pages name, the stylesheet and the picture, are the files of [`static/`](static), answered
under `/static/`; a browser that has one already is told so and not sent it again.
Both directories are looked for from where the program is run and then beside the program, so an
installed `pdftext` has `templates/` and `static/` next to it; `--server.templates <dir>` names another.
While changing a page, `--server.reload` reads them again for every request:

```
nv run -- --serve --server.reload
```

A file of up to 50 MB is taken. The text of what was read is kept, and the file itself is not: the
first page lists the documents, each to be read again (`/documents/1`) or forgotten. They are in a
database, PostgreSQL through `std.sql`: the one of `docker-compose.yml` here (`docker compose up -d postgres`),
unless `--store.url postgres://user:password@host/database` names another (or `PDFTEXT_STORE_URL` in the environment,
which keeps the password off the command line). The connection to a server that is not this machine is
encrypted and the server's certificate checked. What is kept is in the clear: whoever can read the database
can read every document. The same file sent again is the document that is there, by its
SHA-256. With sign-in a document is its sender's, and nobody else is shown it or can forget it: a key
that is another's is answered as one that is not there. One who has the role `keeper` at the provider
is the exception: a keeper is shown the documents of all, with who sent each, and can forget any of
them. Without sign-in the documents are everyone's.
[`src/store.nv`](src/store.nv) is all of it. A `Document` has `Page`s; the two classes say
`@derive(Value)`, and one line says how they are kept: a field `pageCount` is the column `page_count`,
and the list `pages` is rows of a table of its own, put in, read and taken out with the document, all
or nothing. The same derivation makes a document the JSON the site answers with and the data its pages
are drawn from. The tables are the steps of a migration, and every value is bound to its place in a
query, never written into the SQL:

```
@derive(Value)
pub class Page(pub number: int, pub text: str, pub problem: str? = nil)
    pub var documentId: int? = nil

@derive(Value)
pub class Document(pub owner: str, pub var name: str, …)
    pub var id: int? = nil
    pub var pages: [Page] = []

fn documents() → Mapped<Document>
    → Mapped<Document>("documents", d → d.toValue(), v → Document.fromValue(v)).owns("pages", pages(), "document_id", "number")

Table<Document>(db, documents()).find("id = {id} and owner = {owner}")?     // → [Document], each with its pages

fn savedIn(session: Session, sent: Document) → Result<Document, SqlError>   // db.session(s → savedIn(s, document))
    let kept = session.table(documents())
    let before = kept.find("owner = {sent.owner} and sha256 = {sent.sha256}")?
    let known = before.first() ?? → kept.add(sent)
    known.name = sent.name              // the same file again: what changed in the document that is there
    known.savedAt = sent.savedAt        // is written when the session ends, and nothing says update
    → Ok(known)
```

The names of the last five files a browser sent are also shown on the first page: they are kept in
the browser's session, a cookie the site signs. `--server.secret <text>` (or `PDFTEXT_SERVER_SECRET` in the environment)
is the key it signs with; without one, a restart forgets them. A form on another site cannot send
a file here: such a request is answered 403.
With a certificate it answers over https:

```
./pdftext --serve --server.certificate site.crt --server.key site.key
```

With an identity provider (OpenID Connect) it reads a file only for one who is signed in, in the
browser or by a script that sends an access token of the provider:

```
./pdftext --serve --oauth.issuer http://localhost:8180/realms/pdftext --oauth.secret pdftext-development-secret
curl -H "Authorization: Bearer $TOKEN" -F document=@paper.pdf http://localhost:8080/api/text
```

`--oauth.client` is the name the program is registered under there (`pdftext` unless given),
`--server.url` where the site is reached when that is not what the browser's request says, and
`--oauth.trust` a file of authorities for a provider with a certificate of one's own making.
With `--oauth.introspect` the provider is asked about each access token that a script sends, so
that one it has withdrawn is refused before it runs out. A Keycloak answers that question only for
a token that names the program among those it is for (`aud`), which a mapper on the client sees to
(`keycloak/pdftext-realm.json` has it); without one it says of every token that it does not stand. One who signed in with the browser is
asked about again at the provider every few minutes, when the access token runs out: roles that
changed there change here, and one who signed out there is signed out here.
There is a Keycloak to develop against:

```
docker compose up -d    # http://localhost:8180, console admin / admin; docker compose down ends it
```

It keeps nothing between starts: each time it reads the realm `pdftext` of
[`keycloak/pdftext-realm.json`](keycloak/pdftext-realm.json), with the client `pdftext` (secret
`pdftext-development-secret`, coming back to ports 8080, 8443 and 18080 of localhost) and the users
`alice` (role `reader`) and `bob` (`reader` and `keeper`), whose passwords are their names.

It exits with 0 when the text was printed, 1 when the file could not be read, and 2 when the
command line was wrong. What it can and cannot read is what [`pdf`](../pdf) can.

```
nv test                 # option parsing, the store, and the site asked without a server
docker compose up -d postgres   # the database that the tests and --serve keep what was read in
tests/run.sh            # builds the program, runs it on tests/files/printed.pdf, and serves it to curl
tests/signin.sh         # signs in through the Keycloak, as a browser and as a script (needs Docker; not part of run.sh)
```
