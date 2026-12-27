# aorta

A web framework for [Blood](https://github.com/anomalyco/blood), for people who like how NestJS organises an application. It builds on Blood's own `http` package and on the language's compile-time dependency injection, so there is no runtime container.

> **Experimental.** Blood is pre-alpha and changes without backward compatibility. Its TLS is unaudited, and a runtime trap in any handler stops the whole server. Don't use this in production.

## Status

Modules, guards and the current user work today. See [blood-server](https://github.com/NarHakobyan/blood-server) for a complete application.

## Guards

Every route says who may call it, or the program doesn't compile:

```blood
@derive(http.Api, aorta.Guarded)
pub service Notes {
    @http.get(path: "/")
    @aorta.signed_in
    fn list() -> Vec<Note>

    @http.delete(path: "/{id}")
    @aorta.roles(any: "admin, editor")
    fn remove(id: u64) fails { std.NotFound }
}
```

| Access rule | Who gets through |
|---|---|
| `@aorta.public` | Anyone |
| `@aorta.signed_in` | Any signed-in user |
| `@aorta.roles(any: "admin, editor")` | Users with at least one of the roles |

A request without a user gets 401, and a user without the role gets 403. `HEAD` follows the `GET` route's rule.

A root controller mounts the others. Each mount brings the controller's rules along:

```blood
@http.mount(path: "/notes")
@aorta.mounted(rules: Notes.access_rules)
fn notes(mut r: http.At<Notes.Http.Routes>) -> http.Response
```

The application supplies two layers. An `aorta.Authenticator` turns a request into an `aorta.User` or nobody. An `aorta.App` lists the routes and their rules, and runs one request for one user; copy it from [root.blood](https://github.com/NarHakobyan/blood-server/blob/main/app/root.blood). Handlers read the user through `needs { aorta.CurrentUser }`.

`aorta.serve(port)` always puts the guard in front. It refuses to start if the rules don't match the root controller's routes, and a route the guard doesn't know answers 500 without running. In tests, `aorta.call(req)` sends a request through the same guard without a socket.

## Install

Add this to your `package.blood` and run `blood pkg lock`. The grants let `aorta` pass host access on to the `http` package beneath it. In a workspace, put them in `workspace.blood` instead.

```blood
deps: [
    Dep {
        name: "aorta"
        source: .Git { url: "https://github.com/NarHakobyan/aorta.git", branch: "main", path: "packages/aorta" }
        caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler]
    }
]
grants: [
    Grant { via: ["aorta", "http"], caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler] }
    Grant { via: ["aorta", "http", "schedule"], caps: [.Clock] }
    Grant { via: ["aorta", "http", "tls"], caps: [.Fs] }
    Grant { via: ["aorta", "http", "tls.io"], caps: [.Fs, .Net] }
]
```

## Planned for v0.1

- **Errors:** every error response is `application/problem+json`. Today 404 and 405 for unknown routes are still plain text.
- **Validation:** refined types in request bodies.
- **Shutdown:** open requests finish before the server stops.
- **`aorta.config`:** typed settings from TOML, `.env` and environment variables, in rising priority. Bad settings stop startup.

Later: full OpenAPI, a project generator, per-route interceptors and databases.

## Develop

You need Blood 0.0.25 and Clang 16 or newer.

```sh
blood pkg fetch
blood check
blood test
sh refusals/check.sh   # programs that must not compile
```

The project's vocabulary is in [GLOSSARY.md](GLOSSARY.md) and its design decisions are in [docs/adr](docs/adr).

## License

MIT
