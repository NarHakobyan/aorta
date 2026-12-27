# No runtime dependency injection container

People coming from NestJS will look for a container that resolves providers when the application starts. Aorta has none: dependencies are Blood `service`s, implementations are `layer`s, and modules are `bundle`s, so the compiler rejects an application with a missing dependency before it runs. We gave up a literal port of Nest's class-and-decorator model for this, because rebuilding it would work against the language and turn compile errors into startup errors.

## Consequences

- A `bundle` doesn't hide what it groups, unlike a Nest module's `exports`. A module hides its internals by being its own package and marking them `priv`.
- Values that belong to one request, such as the Current User, are provided again for each request. The layers that need them are rebuilt with it, so state shared between requests has to live in a layer outside the request.
