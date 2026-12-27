# web

What a web application needs around `std.http`, in one object. A
[Nordvest](https://github.com/peder280370/nordvest-lang) library; it depends on nothing but the
standard library, and needs a compiler that has `std.http` (0.2.0).

```
import web
import std.http
import std.value

fn main()
    let app = App("hello")
    app.templatesFrom("templates") ?? → println("the pages were not read")      // templates/index.html: <h1>Hello, {{ name }}</h1>
    app.get("/", req → app.page("index.html", Map(["name": Str(req.query["name"] ?? "world")])))
    match app.run("127.0.0.1", 8080)
        Ok(port): return
        Err(e): println(e.message())
```

The protocol, the router and the types are the standard library's: a handler is a function from a
`Request` to a `Response`, and middleware a function from a handler to a handler. An `App` holds a
`Router` and the `Templates` of the site, and adds what every site wants:

| | |
|---|---|
| Pages | `app.page(name, data)` answers with a template written out. The templates are files of the project: `app.templatesFrom("templates")` reads every file under the directory once and keeps them, each under its path from it. The directory is looked for from where the program is run and then beside the program, so a site is found wherever it is started from. `app.reload = true` reads them again for every page, for writing them. `app.template(name, text)` adds one the program holds as text. |
| Files | `app.files("/static", "static")` answers `/static/css/site.css` with `static/css/site.css`: the stylesheets, pictures and scripts the pages name. The directory is found as the pages' is. Each file carries an `ETag`, and a browser that has it already is answered 304. |
| Error pages | A template named `error.html`, if the site has one, is what a browser is shown for 404, 500 and the like, with `status`, `message` and `path`. A client that does not ask for HTML gets plain text. |
| Panics | A handler that panics is a 500 and the error page, and the site carries on. |
| A log | A line for each request on standard error (`app.log = false` for none). |
| Sessions | `app.session(req)` is what the site remembers of one browser: `session["user"] = "ada"`, and `session["user"]` on a later request; `session.clear()` signs out. It is kept in a cookie the site signs (HMAC-SHA256), so the browser holds the values and can read them, and cannot change them. It lasts 14 days from its last change (`app.sessionSeconds`). Set `app.secret`, or the option `server.secret`, to a text no one can guess; without one the key is made when the program starts, and sessions end when it does. |
| Other sites | A request that changes something (POST, PUT, PATCH, DELETE) and comes from a page of another site is answered 403, so a form elsewhere cannot act for one who is signed in here. The browser says where a request comes from (`Sec-Fetch-Site`, `Origin`); a script, which says neither, is let through. `app.trust(origin)` lets a site through. No token goes into the forms. |
| https | `app.secure("site.crt", "site.key")` has the site answer over TLS, from two files of PEM: the certificate (with those of whoever signed it) and its private key. The session cookie then travels over https only. The options `server.certificate` and `server.key` do the same through `app.serve(settings)`. For development a certificate of one's own making will do; the doc comment of `secure` has the `openssl` line that makes one. |
| Settings | `app.serve(settings)` listens where the options `server.host` and `server.port` of a `Settings` say, and signs sessions with `server.secret`, so a file, the environment and the command line set them. |
| Tests | `app.handle(Request.of("GET", "/"))` is the answer the server would give, without a server. |

Not here yet: signing in with an identity provider (OAuth). A session is signed and not encrypted,
and holds some 4000 bytes at most.

```
nv check
nv test                 # tests/app_test.nv: pages, files, error pages, a panic, sessions, other sites, https, a site served and stopped
```

[`pdftext --serve`](../pdftext) is a site written with it.
