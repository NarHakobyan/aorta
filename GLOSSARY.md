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

### Requests

**Input**:
What a client sends, checked as a whole before a controller sees it.
_Avoid_: Payload, form object, request model

**Output**:
What a controller answers with, described so that clients can rely on it.
_Avoid_: Response model, serializer, presenter

**Field Error**:
One thing wrong with one field of an input. A request gets all of its field errors at once.
_Avoid_: Validation message, constraint

**Refusal**:
A controller's decision not to do what was asked, with a status and a code that programs can recognise.
_Avoid_: Exception, error response

**Request Scope**:
What exists for one request only: its current user, its language, and its refusal if there is one.
_Avoid_: Context, session, request container

### Data

**Entity**:
A description of one table, whose values are its rows.
_Avoid_: Model, record

**Relation**:
A link from an entity to the rows of another that belong to it, or that it belongs to.
_Avoid_: Association, reference

**Excerpt**:
Some of an entity's columns, as a struct of their own.
_Avoid_: Projection, partial entity, view

**Embedded Struct**:
Fields that belong together, kept as columns of the entity that contains them.
_Avoid_: Value object, component, mixin

**Join Entity**:
An entity whose rows link the rows of two others, so that each side can have several of the other.
_Avoid_: Pivot, junction table, join table

**Row Version**:
A number that goes up each time a row changes, to notice changes made in between.
_Avoid_: Version (migrations have one too), revision, optimistic lock

**Soft Delete**:
Marking a row as deleted, so that queries leave it out, instead of removing it.
_Avoid_: Archive, trash, deactivate

**Tree**:
An entity whose rows can each belong to another row of the same entity.
_Avoid_: Hierarchy, nested set, closure table

**Migration**:
One numbered change to a database's tables, and how to undo it.
_Avoid_: Revision, schema change

### Events

**Event**:
Something that has happened in the application, which other parts may react to.
_Avoid_: Message, notification, signal

**Event Handler**:
A service that reacts to events. Always use the full name, because a plain handler is what answers a route.
_Avoid_: Listener, subscriber, consumer

**Event Bus**:
What takes published events to their event handlers.
_Avoid_: Dispatcher, emitter, broker

### Dependency injection

**Service**:
A named set of operations that code can depend on without knowing what carries them out.
_Avoid_: Provider, injectable, interface

**Layer**:
One implementation of a service, chosen where the application starts or in a test.
_Avoid_: Provider, implementation class, factory
