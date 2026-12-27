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

A file is read from the request and forgotten with it; one of up to 50 MB is taken. The names of
the last five are shown on the first page: they are kept in the browser's session, a cookie the
site signs, and nowhere on the server. `--server.secret <text>` (or the same in the environment)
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
nv test                 # option parsing, and the site asked without a server
tests/run.sh            # builds the program, runs it on tests/files/printed.pdf, and serves it to curl
tests/signin.sh         # signs in through the Keycloak, as a browser and as a script (needs Docker; not part of run.sh)
```
