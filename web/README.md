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
| Files | `app.files("/static", "static")` answers `/static/css/site.css` with `static/css/site.css`: the stylesheets, pictures and scripts the pages name. The directory is found as the pages' is. Each file is passed through a piece at a time, whatever its length, and one who asks for a part of it (`Range`: a film wound forward, a download taken up again) is given that part. Each carries an `ETag`, and a browser that has it already is answered 304. No path leads out of the directory, and a file whose name begins with a dot is not given (but for `.well-known`). |
| Error pages | A template named `error.html`, if the site has one, is what a browser is shown for 404, 500 and the like, with `status`, `message` and `path`. A client that does not ask for HTML gets plain text. |
| Panics | A handler that panics is a 500 and the error page, and the site carries on. |
| A log | A line for each request on standard error (`app.log = false` for none). |
| Sessions | `app.session(req)` is what the site remembers of one browser: `session["user"] = "ada"`, and `session["user"]` on a later request; `session.clear()` signs out. It is kept in a cookie the site signs (HMAC-SHA256), so the browser holds the values and can read them, and cannot change them. It lasts 14 days from its last change (`app.sessionSeconds`). Set `app.secret`, or the option `server.secret`, to a text no one can guess; without one the key is made when the program starts, and sessions end when it does. A site whose secret is shorter than 32 characters does not start. |
| Other sites | A request that changes something (POST, PUT, PATCH, DELETE) and comes from a page of another site is answered 403, so a form elsewhere cannot act for one who is signed in here. The browser says where a request comes from (`Sec-Fetch-Site`, `Origin`); a script, which says neither, is let through. `app.trust(origin)` lets a site through. No token goes into the forms. |
| Stopping | `app.run` and `app.serve` return when the program is told to end, by Ctrl-C or by what `kill` and a service manager send; the answers under way are still given, and what the program has after them runs. |
| Compression | An answer that is text of a kilobyte or more (a page, a style sheet, a script, JSON) is sent as gzip to a browser that takes it, with `Vary: Accept-Encoding`; a picture goes as it is. `app.compress = false` leaves it to a proxy in front. |
| Headers | Every answer says what a browser is to hold it to, unless the handler set a header of that name: `X-Content-Type-Options: nosniff`, `X-Frame-Options: SAMEORIGIN` and `Referrer-Policy: strict-origin-when-cross-origin`, which are those the OWASP Secure Headers Project asks of every site, and over https `Strict-Transport-Security` for a year (`app.httpsSeconds`; never to a browser that asks for `localhost`). `app.headers` is the table: `app.headers["Content-Security-Policy"] = "default-src 'self'"` adds a policy for what the pages may load, which only the site can write. |
| https | `app.secure("site.crt", "site.key")` has the site answer over TLS, from two files of PEM: the certificate (with those of whoever signed it) and its private key. The session cookie then travels over https only. The options `server.certificate` and `server.key` do the same through `app.serve(settings)`. For development a certificate of one's own making will do; the doc comment of `secure` has the `openssl` line that makes one. |
| Settings | `app.serve(settings)` listens where the options `server.host` and `server.port` of a `Settings` say, and signs sessions with `server.secret`, so a file, the environment and the command line set them. Where `server.url` begins with `https:`, as behind a proxy that does the encrypting, the session cookie travels over https only. |
| Tests | `app.handle(Request.of("GET", "/"))` is the answer the server would give, without a server. |

A session is signed and not encrypted, and holds some 4000 bytes at most. Nothing of it is kept by the
site, so signing out has the browser forget the cookie and does not end a copy of it that someone
else took: that one holds until it runs out (`app.sessionSeconds`), which is a reason to serve over
https and to make the time short where much is at stake.

A page escapes its values for HTML: for text, and for an attribute's value in quotes. A value written
into a `<script>`, into an attribute without quotes or as the whole of an `href` is not made safe by
that; give a script its data with `{{ json(x) }}` in an attribute, and check an address before it is a link.

## Many requests at once

Every request is answered by a task of its own, so a site is put together first and answers
afterwards: a route, a page or a trusted site added after the first request is refused with a panic
that says so. What the handlers of a site share and change among themselves is theirs to keep with a
`Mutex` of `std.concurrent`. A session is in the browser's cookie, so of two requests of one browser
that change it at the same moment, the later answer is the one that stays.

## Who may ask

Three modules, which a site that does not import them does not carry:

| Module | What it gives |
|---|---|
| `web.auth.basic` | A name and a password that the browser itself asks for (HTTP Basic): `admin.use(basic("the back office", users(["ada": "a long password"])))` on a group of routes, and `req.value(USER)` in a handler. For a back office and for `curl -u`; only over https. |
| `web.auth.signin` | Signing in with an identity provider (OpenID Connect, the code flow with PKCE). `SignIn.on(app, client)` adds `GET /login`, `GET /login/callback` and `POST /logout`; `signIn.required(handler)` is a handler for those who are signed in (a browser is sent to sign in and comes back, a script is told 401); `signIn.role("keeper")` is middleware for a group; `signIn.user(req)` is who asks: `name`, `email`, `roles`. A request with an access token of the provider (`Authorization: Bearer …`) is signed in by it, if the token is made for this program (`aud` or `azp` is the client's name; `signIn.audience` names another, and `signIn.anyAudience` takes them all). Where the provider gives a refresh token the program keeps it, in its own memory, and asks the provider again when the access token has run out (`signIn.renewAfter` says otherwise, `signIn.renew = false` keeps none): changed roles take effect, one who signed out at the provider or was shut out is signed out here, and when the program starts again those it kept tokens for sign in again. `SignIn.configured(app, settings)` reads `oauth.issuer`, `oauth.client`, `oauth.secret`, `oauth.scopes`, `oauth.trust`, `oauth.introspect` and `server.url`. |
| `web.auth.oauth` | The protocol under it, which knows nothing of an application: `Provider.discover(issuer)` reads a provider's configuration and keys, and `Client(provider, id, secret)` has `signInUrl`, `exchange`, `identity`, `access`, `refresh`, `renew` (which tells a refusal from no answer), `inForce` (asks the provider whether it still stands by a token, RFC 7662) and `signOutUrl`. Tokens are checked with `std.jwt`: RS256, PS256, ES256 and EdDSA. With `client.introspect = true` each access token is also asked about at the provider, so one that was withdrawn is refused before it runs out. |

```
let provider = Provider.discover("https://id.example.com/realms/demo")?
let signIn = SignIn.on(app, Client(provider, "notes", secret))
app.get("/account", signIn.required(account))
```

Who signed in is kept in the session: the provider's name for the user, the name to show, the address
and the roles. The tokens are not kept, so a role that is taken away at the provider is gone here
when the user signs in next, and no sooner. Roles are read where a Keycloak puts those of a realm
(`realm_access.roles`); `signIn.rolesAt` names another place. Tokens signed with RS256 only.

A browser that is signed in costs a keyed hash for each request, since it is the session cookie that
is checked. A request with an access token costs the check of a signature, some milliseconds, so a
token that held is taken again for a minute without it (`provider.cacheSeconds`), and never beyond
its own end. The provider's keys are fetched again every ten minutes (`provider.keysSeconds`), which
is how long a key it has withdrawn is still trusted. Each program remembers for itself: there is
nothing shared between several servers.

```
nv check
nv test                 # tests/app_test.nv: pages, files, error pages, a panic, sessions, other sites, https, a site served and stopped
                        # tests/auth_test.nv: Basic, a provider played by the test, the sign-in routes and guards, access tokens
                        # tests/concurrent_test.nv: a site asked by many at once, and a token checked from many tasks
```

[`pdftext --serve`](../pdftext) is a site written with it.
