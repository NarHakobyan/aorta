# aorta

A web framework for [Blood](https://github.com/anomalyco/blood), for people who like how NestJS organises an application. It builds on Blood's own `http` package and on the language's compile-time dependency injection, so there is no runtime container.

> **Experimental.** Blood is pre-alpha and changes without backward compatibility. Its TLS is unaudited, and a runtime trap in any handler stops the whole server. Don't use this in production.

## Status

Only `aorta.serve` exists today. See [blood-server](https://github.com/NarHakobyan/blood-server) for an application that uses it.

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

- **Modules:** a `bundle` of layers, with each module's controller mounted by a root controller.
- **Guards:** `@aorta.roles(any: "admin")` or `@aorta.public` on every route. A route with neither doesn't compile.
- **Current user:** the application supplies the authenticator, and handlers read the user as a service.
- **Errors:** every error response is `application/problem+json`.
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
```

The project's vocabulary is in [GLOSSARY.md](GLOSSARY.md) and its design decisions are in [docs/adr](docs/adr).

## License

MIT
