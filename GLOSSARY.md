# Aorta

The language of `aorta`, a web framework for Blood. HTTP concepts use the words NestJS made familiar; dependency injection uses Blood's own words.

## Language

### HTTP

**Module**:
A named group of layers that together deliver one feature of an application.
_Avoid_: Plugin, package, component

**Controller**:
A service whose operations are HTTP routes.
_Avoid_: Handler class, router, resource

**Root Controller**:
The controller that places every module's controller at its path. An application has exactly one.
_Avoid_: App router, main module

### Access

**Access Rule**:
A route's statement of who may call it: anyone, any signed-in user, or only users with one of the named roles. Every route has exactly one.
_Avoid_: Permission, policy, decorator

**Guard**:
The check that applies a route's access rule before the route runs.
_Avoid_: Middleware, filter, interceptor

**Public Route**:
A route whose access rule lets anyone call it, signed in or not.
_Avoid_: Open route, anonymous route, unguarded route

**Current User**:
The user on whose behalf one request was made. It exists only for that request.
_Avoid_: Principal, session, account

**Authenticator**:
The part an application supplies to decide which user, if any, a request comes from.
_Avoid_: Auth provider, strategy, guard

### Dependency injection

**Service**:
A named set of operations that code can depend on without knowing what carries them out.
_Avoid_: Provider, injectable, interface

**Layer**:
One implementation of a service, chosen where the application starts or in a test.
_Avoid_: Provider, implementation class, factory
