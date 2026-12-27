# aorta

A web framework for [Blood](https://github.com/anomalyco/blood), for people who like how NestJS organises an application. It builds on Blood's own `http` package and on the language's compile-time dependency injection, so there is no runtime container.

> **Experimental.** Blood is pre-alpha and changes without backward compatibility. Its TLS and cryptography are unaudited, and a runtime trap in any handler stops the whole server. Don't use this in production.

[blood-server](https://github.com/NarHakobyan/blood-server) is a complete application to start from: users, sign-in, posts, uploads and a PostgreSQL database.

| Package | What it does |
|---|---|
| `aorta` | Modules, guards, validation, errors, documentation and the server |
| `aorta.config` | Typed settings from TOML, `.env` and the environment |
| `aorta.s3` | Stores files in Amazon S3 or anything that speaks its API |
| `aorta.nats` | Calls other services through NATS |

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

The other packages are optional. Add the ones you need to `deps`:

```blood
    Dep {
        name: "aorta.config"
        source: .Git { url: "https://github.com/NarHakobyan/aorta.git", branch: "main", path: "packages/config" }
        caps: [.Env, .Fs]
    }
    Dep {
        name: "aorta.s3"
        source: .Git { url: "https://github.com/NarHakobyan/aorta.git", branch: "main", path: "packages/s3" }
        caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler]
    }
    Dep {
        name: "aorta.nats"
        source: .Git { url: "https://github.com/NarHakobyan/aorta.git", branch: "main", path: "packages/nats" }
        caps: [.Clock, .Net, .Random]
    }
```

`aorta.config` also needs `Grant { via: ["aorta.config", "config"], caps: [.Env, .Fs] }`. Blood takes one grant per package, so `aorta.s3` uses the ones for `http` above.

## Controllers and guards

Every route says who may call it, or the program doesn't compile:

```blood
@derive(http.Api, aorta.Guarded)
pub service Notes {
    @http.get(path: "/")
    @aorta.signed_in
    fn list() -> Vec<Note>

    @http.delete(path: "/{id}")
    @aorta.roles(any: "admin, editor")
    fn remove(id: aorta.Id) fails { aorta.Refused }
}
```

| Access rule | Who gets through |
|---|---|
| `@aorta.public` | Anyone |
| `@aorta.signed_in` | Any signed-in user |
| `@aorta.roles(any: "admin, editor")` | Users with at least one of the roles |

A request without a user gets 401, and a user without the role gets 403. A root controller mounts the others, and each mount brings the controller's rules along:

```blood
@http.mount(path: "/notes")
@aorta.mounted(rules: Notes.access_rules)
fn notes(mut r: http.At<Notes.Http.Routes>) -> http.Response
```

## The application

```blood
pub layer App.Live(pool: sql.pg.Pool): aorta.App needs { .. } {
    fn guards() -> aorta.Guards fails { aorta.GuardError } { aorta.Guards.new(Root.Http.contract(), Root.access_rules())? }

    fn run(mut call: aorta.Call) {
        provide { aorta.RequestScope(call.scope()), sql.pg.Pooled(pool), AppModule } { call.run() }
    }
}
```

`run` provides everything one request needs. It runs on [worker threads](docs/adr/0002-handlers-run-on-worker-threads.md), so what outlives a request, such as a connection pool, is a parameter of the layer. An `aorta.Authenticator` layer turns a request into an `aorta.User` or nobody.

```blood
pub fn main() -> u8 {
    provide { std.sys.Host, std.tasks.Tasks = std.tasks.PoolTasks, std.Log.Null, aorta.RateLimiter.Off, .. } {
        try {
            aorta.serve(aorta.Options { port: 3000 })?
            0
        } catch {
            aorta.GuardError { route } => { std.sys.Stdio.eprintln("$route has no access rule."); 1 }
            std.sys.IoError { .. } | http.WorkerLimitExceeded { .. } => 1
            e => { std.sys.Stdio.eprintln("Two routes are the same: $e"); 1 }
        }
    }
}
```

`aorta.serve(options)` starts the server and refuses to if any route has no rule. On `SIGINT` or `SIGTERM` it finishes open requests first. `aorta.Options` has the port, the number of workers, CORS, compression, the largest body, languages and whether a proxy is in front.

## Input and output

```blood
type Title = str where self.len() <= 100

@derive(aorta.Input)
@aorta.Input(rename_all: "camelCase")
pub struct Draft {
    @aorta.Input(must: "have at most 100 characters")
    pub title: Title,
    @aorta.Input(lower: true)
    pub contact_email: aorta.Email,
    pub tags: Vec<str> = [],
}
```

Use an `Input` as a JSON body, as query parameters, or with `aorta.read_form` for a form with files. Wrong, missing and unknown fields are all reported in one 422:

```json
{"title":"Unprocessable Content","status":422,"errors":[{"field":"contactEmail","code":"email","message":"must be an email address"}]}
```

`@derive(aorta.Output)` is for responses. Both describe themselves, so `aorta.Docs` can turn an application into an OpenAPI document, and `aorta.docs_page` shows it with Swagger UI.

## In a handler

| Need | Gives |
|---|---|
| `aorta.CurrentUser` | `CurrentUser.user()`, the signed-in user |
| `aorta.CurrentLanguage` | `CurrentLanguage.language()`, from `X-Language-Code`, `?lang`, `X-Lang` or `Accept-Language` |
| `aorta.Refusals` | `fail aorta.refuse(404, "error.noteNotFound")` and `aorta.refuse_field(..)` |

Every error is `application/problem+json`. The exceptions are requests too broken to reach the application, such as a malformed first line, which Blood's `http` answers itself.

## Testing

`aorta.call(req)` sends a request through the real guard and validation without a socket. `aorta.call_with(options, req)` adds the server's options, rate limits and access log.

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
