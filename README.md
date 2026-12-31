# aorta

A web framework for [Blood](https://github.com/anomalyco/blood), for people who like how NestJS organises an application. It builds on Blood's own `http` package and on the language's compile-time dependency injection, so there is no runtime container.

> **Experimental.** Blood is pre-alpha and changes without backward compatibility. Its own TLS and cryptography are unaudited, and a runtime trap in any handler stops the whole server. Don't use this in production.

[blood-server](https://github.com/NarHakobyan/blood-server) is a complete application to start from: users, sign-in, posts, uploads and a PostgreSQL database.

| Package | What it does |
|---|---|
| `aorta` | Modules, guards, validation, errors, documentation and the server |
| `aorta.config` | Typed settings from TOML, `.env` and the environment |
| `aorta.s3` | Stores files in Amazon S3 or anything that speaks its API |
| `aorta.nats` | Calls other services through NATS |
| `aorta.orm` | Describes PostgreSQL tables as entities, with typed queries and generated migrations |
| `aorta.events` | Publishes events once their transaction commits, and runs the event handlers that react to them |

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
    Grant { via: ["aorta", "http"], source: .Blood, caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler] }
    Grant { via: ["aorta", "http", "schedule"], source: .Blood, caps: [.Clock] }
    Grant { via: ["aorta", "http", "tls"], source: .Blood, caps: [.Fs] }
    Grant { via: ["aorta", "http", "tls.io"], source: .Blood, caps: [.Fs, .Net] }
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

`aorta.orm` needs Blood's database packages too:

```blood
    Dep {
        name: "aorta.orm"
        source: .Git { url: "https://github.com/NarHakobyan/aorta.git", branch: "main", path: "packages/orm" }
        caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler]
    }
    Dep { name: "sql", source: .Blood, caps: [.Clock] }
    Dep { name: "sql.pg", source: .Blood, caps: [.Clock, .Fs, .Net, .Random] }
    Dep { name: "crypto.awslc", source: .Blood, caps: [], allow_ffi: true }
    Dep { name: "tls.awslc", source: .Blood, caps: [.Fs, .Random], allow_ffi: true }
```

and this among the `grants`:

```blood
    Grant { via: ["sql.pg", "pg"], source: .Blood, caps: [.Clock, .Fs, .Net, .Random] }
```

Blood lets the program choose its cryptography, and a connection to PostgreSQL needs some. The last two packages bring AWS-LC. Provide them around everything else in `main`, with `crypto.awslc.Sys, crypto.awslc.Live, tls.awslc.Sys, tls.awslc.Live`. An `http.Client`, which `aorta.s3` calls, needs `tls.Tls` too. If you name `tls` in your own code, add `Dep { name: "tls", source: .Blood, caps: [.Fs] }` and remove its grant.

`aorta.events` works with or without a database:

```blood
    Dep {
        name: "aorta.events"
        source: .Git { url: "https://github.com/NarHakobyan/aorta.git", branch: "main", path: "packages/events" }
        caps: [.Clock]
    }
```

It uses Blood's `sql` either way. If `sql` isn't among your own `deps`, add `Grant { via: ["aorta.events", "sql"], source: .Blood, caps: [.Clock] }`.

`aorta.config` also needs `Grant { via: ["aorta.config", "config"], source: .Blood, caps: [.Env, .Fs] }`. Blood takes one grant per package, so `aorta.s3` uses the ones for `http` above.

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

## Tables

An entity is a struct that describes one table:

```blood
@derive(aorta.orm.Column, Copy, Eq, Show)
pub enum Role { User, Admin }

@derive(aorta.orm.Entity)
@aorta.orm.Entity(table: "users")
pub struct User {
    pub id: aorta.Id,
    @aorta.orm.Entity(unique: true)
    pub email: str,
    @aorta.orm.Entity(default: "'User'")
    pub role: Role,
    @aorta.orm.Entity(there: "user_id", order: "title")
    pub posts: aorta.orm.Many<Post>,
}

@derive(aorta.orm.Entity)
@aorta.orm.Entity(table: "posts", unique_together: "user_id, title")
pub struct Post {
    pub id: aorta.Id,
    @aorta.orm.Entity(created: true)
    pub created_at: std.time.Timestamp,
    @aorta.orm.Entity(updated: true)
    pub updated_at: std.time.Timestamp,
    pub title: str,
    pub subtitle: Option<str>,
    pub user_id: aorta.Id,
    @aorta.orm.Entity(here: "user_id", on_delete: "CASCADE")
    pub user: aorta.orm.One<User>,
}
```

A field is a column, and an `Option` allows `NULL`. A `One` or a `Many` is a relation: `here` names the field of this struct that holds the other row's id, and `there` the field of the other struct that holds this one's.

The primary key is the field `id`, or the one marked `pk: true`. An `aorta.Id` is made when the row is inserted, and with `identity: true` the database counts an `i32` or an `i64`. Any other key is part of what you insert.

Several marked fields are the key together. `find`, `change` and `delete` then take a `PostTag.Key { post_id, tag_id }`, which suits a join entity. Such an entity can lead to others with `here`, but no relation can lead to it by its key.

Fields that belong together, or that several entities share, can be a struct of their own:

```blood
pub struct Address {
    pub city: str,
    pub postcode: Option<str>,
}

// In User:
@aorta.orm.Entity(embedded: true)
pub address: Address,
```

The table has the columns `address_city` and `address_postcode`. Conditions and changes name them the same way: `User.c().address_city`. An embedded struct can't be an `Option`, because the table couldn't tell a missing address from an empty one.

`aorta.orm.Entity.Attrs` lists everything else an entity can say, such as `index`, `sql_type` and `column`.

### Queries

```blood
let posts = Post.query()
    .filter(Post.r().user.has(User.c().email.eq(email)))
    .filter(aorta.orm.any_of([Post.c().subtitle.is_null(), Post.c().title.ilike("%blood%")]))
    .with(Post.r().user)
    .order(Post.c().created_at, .Desc)
    .page(20, 0)
    .all()?
```

`c()` lists the columns and `r()` the relations, so a condition on another entity, or with a value of another type, doesn't compile. End a query with `all`, `first`, `exists` or `count`. `aorta.orm.raw(sql"..")` is a condition written as SQL, and `sql".."` can answer entities too: `.query_as<Post>()`.

`order_by(Post.r().user, User.c().email, .Asc)` sorts by a column of the row that a `One` leads to, and `order_sql(sql"lower(title) DESC NULLS LAST")` by anything else.

`lock(.Update)` keeps others from changing the rows until the transaction ends, and `lock(.Update, .SkipLocked)` leaves out rows that someone else has locked. `.NoWait` fails with `sql.Error.Busy` instead. Outside a transaction a lock ends with its query, so it does nothing.

A relation is `.None` until `with` loads it, which takes one more query however many rows there are. Those queries can see changes made in between, unless they run in a transaction that is isolated from them.

`with_query` gives a relation a query of its own, which can filter, sort and load further relations:

```blood
let users = User.query()
    .with_query(User.r().posts, Post.query().order(Post.c().created_at, .Desc).page(3, 0).with(Post.r().user))
    .all()?
```

- **A page counts for each row.** This loads the three newest posts of every user, not three in total.
- **These rows can't be locked.** A query with `lock` inside `with_query` fails with `Usage`.
- **Nothing says that rows were left out.** A `Many` with some of its rows looks like one with all of them, and a `One` whose row was left out is `.Some(.None)`.

#### Many rows

`all` keeps every row in memory. `batches` hands them over a few at a time, with their relations:

```blood
Post.query().with(Post.r().user).order(Post.c().created_at, .Asc).batches(500, { posts =>
    for p in posts { write_line(p)? }
})?
```

The rows come from a cursor in a transaction, so all batches show them as they were at the start. Relations are read with each batch, so they can show newer changes, unless the whole thing runs in a transaction that is isolated from them. The cursor holds on to a connection until the end, and what the block does itself uses another one, unless everything runs in a transaction already.

#### Only some columns

An excerpt has some of an entity's columns, so a `Post` always has all of its fields. `Of` says which entity it's of, and the other fields are named and typed like those of the entity:

```blood
@derive(aorta.orm.Excerpt)
pub struct PostCard {
    pub of: aorta.orm.Of<Post>,
    pub id: aorta.Id,
    pub title: str,
}

let cards = Post.query().order(Post.c().title, .Asc).excerpts(PostCard.c())?
```

A field that `Post` doesn't have, or has with another type, doesn't compile. Handwritten SQL can answer excerpts too, with `.query_as<PostCard>()`.

For anything else that handwritten SQL answers, derive `Report`. Its fields are named like the columns, and hold ids, times and enums as well:

```blood
@derive(aorta.orm.Report)
pub struct Author {
    pub user_id: aorta.Id,
    pub posts: i64,
}

let authors = sql"SELECT user_id, count(*) AS posts FROM posts GROUP BY user_id".query_as<Author>()?
```

#### Many-to-many

A join entity connects two others, and can have columns of its own. `through` leads over it to the other side:

```blood
@derive(aorta.orm.Entity)
@aorta.orm.Entity(table: "post_tags", unique_together: "post_id, tag_id")
pub struct PostTag {
    pub id: aorta.Id,
    pub post_id: aorta.Id,
    pub tag_id: aorta.Id,
    @aorta.orm.Entity(here: "post_id", on_delete: "CASCADE")
    pub post: aorta.orm.One<Post>,
    @aorta.orm.Entity(here: "tag_id", on_delete: "CASCADE")
    pub tag: aorta.orm.One<Tag>,
}
```

```blood
// In Post:
@aorta.orm.Entity(there: "post_id")
pub post_tags: aorta.orm.Many<PostTag>,
@aorta.orm.Entity(through: "post_tags.tag", order: "name")
pub tags: aorta.orm.Many<Tag>,
```

`Post.r().tags` works like any other relation, also with `has` and `with_query`. To add or remove a tag, insert or delete a `PostTag`.

#### Trees

Rows that belong to other rows of the same entity are a tree:

```blood
@derive(aorta.orm.Entity)
@aorta.orm.Entity(table: "folders")
pub struct Folder {
    pub id: aorta.Id,
    pub name: str,
    @aorta.orm.Entity(index: true)
    pub parent_id: Option<aorta.Id>,
    @aorta.orm.Entity(here: "parent_id", tree: true)
    pub parent: aorta.orm.One<Folder>,
    @aorta.orm.Entity(there: "parent_id", order: "name")
    pub folders: aorta.orm.Many<Folder>,
}
```

| Call | Answers |
|---|---|
| `Folder.ancestors(id)` | The rows above it, its parent first |
| `Folder.descendants(id)` | The rows below it, nearest first |
| `Folder.tree(id)` | The row itself, with everything below it in `folders` |

Each is one recursive query. To move a row with everything below it, change its `parent_id`. A soft-deleted row takes what's below it out of the tree.

### Writes

```blood
let made = Post.insert(Post.New { title: "Hello", user_id })?
let changed = Post.change(made.id).set(Post.c().subtitle, .Some("World")).row()?
let gone = Post.delete_where(Post.c().user_id.eq(user_id))?
```

An insert answers the whole row, with the id made here and the times made by the database. `insert_all` adds many rows, all or none. A change writes only the columns it names, plus the `updated` one. `add(Post.c().views, 1)` adds to a number without losing what others add at the same time. Changing or deleting takes an id or a condition, and a condition that says nothing is refused.

An upsert adds a row, or changes the one in its way:

```blood
let post = Post.upsert(Post.New { title: "Hello", user_id, subtitle: .Some("World") })
    .on(Post.c().user_id)
    .on(Post.c().title)
    .overwrite(Post.c().subtitle)
    .row()?
```

`on` names the columns of one `unique` rule or the key, and `overwrite` what to write to a row that's there already. Its other columns stay as they are. A column that's overwritten but left out of the new row gets its default.

#### Changes that can't get lost

Two people can open the same post, and the one who saves last overwrites the other. A row version finds out:

```blood
// In Post:
@aorta.orm.Entity(version: true)
pub version: i64,
```

```blood
let saved = Post.change(id).set(Post.c().title, title).expect(input.version).row()? catch {
    aorta.orm.Stale {} => fail aorta.refuse(409, "error.postChanged")
    _ => ?
}
```

A new row has version 1, and every change and upsert raises it. `expect` goes last. It fails with `Stale` if the row has another version by now, and answers `.None` if the row is gone. A change without `expect` doesn't check anything, and handwritten SQL doesn't raise the version.

#### Soft delete

A row can be marked as deleted instead of going away:

```blood
// In Post:
@aorta.orm.Entity(deleted: true)
pub deleted_at: Option<std.time.Timestamp>,
```

```blood
let gone = Post.soft_delete(id)?
let back = Post.restore(id)?
let all = Post.query().with_deleted().all()?
```

- **Queries, relations, `has`, `change` and `upsert` leave these rows out.** `with_deleted` finds them again. A relation needs it in its own query.
- **`delete` still deletes,** also rows that are soft-deleted.
- **Their `unique` values are free.** `restore` fails with `UniqueViolation` if someone has taken one since.
- **Nothing happens to other rows.** Soft-deleting a user leaves their posts, whatever `on_delete` says.
- **Handwritten SQL sees them,** so leave them out yourself.

[Why soft-deleted rows are hidden everywhere](docs/adr/0006-hide-soft-deleted-rows-everywhere.md).

### Migrations

`aorta.orm.compare` finds out how a database differs from the entities, and writes the migration for it:

```blood
let found = aorta.orm.compare([User.table(), Post.table()], migrations)?
if !found.is_empty() {
    let next = found.migration("add_subtitles")
    std.sys.write_text("migrations/${next.file_name()}", next.source("app", "aorta.orm.Migration"))?
}
```

`migrations` is a `Vec<aorta.orm.Migration>`: one function in each file, listed by hand. `aorta.orm.migrate` runs those that haven't run, `applied` lists the ones that have, and `revert` undoes the newest. If a database already has what the first migrations would change, `mark_as_run(migrations, 4)` says that those up to version 4 have run.

- **Every migration has to have run** before anything can be compared, and the database user needs the right to create a schema.
- **Renames are never guessed.** Mark the new name with `was: "old_name"`, or the old column is dropped and its values with it. `found.warnings` says what a migration could lose or fail on, also because something that no entity describes still uses an enum type that has to go.
- **`found.left_alone`** lists what no entity describes, such as views, triggers, check rules, special indexes, columns the database computes, and tables without an entity. Nothing drops those, except that PostgreSQL drops check rules and indexes along with a column they're about.
- **A rule keeps its name** when its column is renamed. If a new column later takes the old name with a rule of the same kind, the names collide and the migration fails without changing anything. Rename the old rule by hand first.
- **Making an index without blocking writes** needs a migration of its own with `outside_transaction: true` and one statement, such as `CREATE INDEX CONCURRENTLY IF NOT EXISTS ..`. If it fails, PostgreSQL leaves a broken index behind. The migration then keeps failing until someone drops that index.
- **Undoing** brings a dropped column back without its values. If the table has rows, the column then allows `NULL`.

Compare in a test too, so that nobody forgets a migration. [blood-server](https://github.com/NarHakobyan/blood-server) does, and has the command-line program.

### Coming from TypeORM

| TypeORM | Here |
|---|---|
| `@PrimaryGeneratedColumn("uuid")` | `id: aorta.Id` |
| `@PrimaryGeneratedColumn()` | `identity: true` on an `i32` or an `i64` |
| Several `@PrimaryColumn`s | `pk: true` on each of the fields |
| `@Column(() => Address)` | `embedded: true` |
| `@CreateDateColumn`, `@UpdateDateColumn` | `created: true`, `updated: true` |
| `@DeleteDateColumn`, `softDelete`, `restore` | `deleted: true`, `soft_delete`, `restore` |
| `@VersionColumn` | `version: true`, and `expect` to compare it |
| `transformer`, and columns of JSON or arrays | `impl aorta.orm.Column` for a type of your own |
| `@ManyToOne` and `@JoinColumn`, or the `@OneToOne` that has it | A `One` with `here` |
| `@OneToMany`, or the other `@OneToOne` | A `Many` or a `One` with `there` |
| `@ManyToMany` and `@JoinTable` | A join entity, and a `Many` with `through` |
| `@Tree`, `@TreeParent`, `@TreeChildren` | `tree: true`, which only needs the parent's id |
| `leftJoinAndSelect`, `relations` | `with`, or `with_query` for some of the rows or more relations |
| `innerJoin` to filter by a relation | `has` |
| `select` in the find options | `excerpts`, which answers a struct of its own |
| `withDeleted` | `with_deleted` |
| `exists`, `setLock`, `stream` | `exists`, `lock`, `batches` |
| `repository.save(entity)` | `insert`, or `change` with the columns to write |
| `repository.upsert(entity, ["slug"])` | `upsert(row).on(slug)`, with an `overwrite` for each column to write |
| `increment`, `decrement` | `change(id).add(column, by)` |
| `TypeOrmModule.forRoot` | `provide { sql.pg.Pooled(pool) }` |
| `@InjectRepository` | `needs { sql.Db }` |
| `autoLoadEntities` | The list you give `compare` |
| `transaction = false` in a migration | `outside_transaction: true` |
| `migration:run --fake` | `mark_as_run` |

This is for what applications on PostgreSQL commonly need, [not all of TypeORM](docs/adr/0007-cover-what-applications-need.md). These have no equivalent:

| TypeORM | What to do instead |
|---|---|
| `save`, `preload` and `merge` with tracked changes, `cascade`, `orphanedRowAction` | [Write what changes](docs/adr/0003-entities-dont-track-changes.md), in one transaction. `on_delete` works in the database |
| Subscribers and listeners such as `@BeforeInsert` | Do it where the row is written, or [publish an event](#events) |
| Lazy and eager relations | Say `with` in the query |
| `@TableInheritance`, `@ChildEntity` | An embedded struct for shared fields, or an entity of their own with a `One` |
| `synchronize` | `compare` writes a migration, and someone reads it |
| `@ManyToMany` without an entity for the join table | A join entity |
| Joins, grouping, `sum` and the like, `DISTINCT`, subqueries, common table expressions | `sql".."`, which can answer entities, excerpts and reports |
| `ArrayContains`, `JsonContains` and other operators | A condition from `aorta.orm.raw(sql"..")` |
| `findAndCount` | `all` and `count` |
| `upsert` for several rows, `orIgnore` | One `upsert` for each in a transaction, or `sql".."` |
| `clear`, `updateAll`, `deleteAll` | `sql".."`. A change or deletion without a condition is refused on purpose |
| `orderBy` on the entity | `order` in each query, or on the `Many` |
| `update: false`, `insert: false` | Nothing checks this. Only name such a column where it may be written |
| Custom repositories | A service, such as `PostQueries` |
| Query hints and time limits | `sql".."`, such as `SET LOCAL statement_timeout` |
| `@ViewEntity`, `@VirtualColumn` | Make the view in a migration, and read it with `sql".."` into a report |
| `@Check`, `@Exclusion`, special indexes, computed columns, comments, collations, deferrable foreign keys, names for rules | A handwritten migration. `compare` doesn't touch them |
| `createForeignKeyConstraints: false` | Only `here` makes a foreign key. A relation with `there` alone has none |
| Foreign keys of several columns, and relations to such a key | Give the entity an `id`, and a `unique_together` for the rest |
| `select: false` | An excerpt without the column |
| Isolation levels | `sql.pg.Pg.begin_with`, and `sql.InTx` with what it answers |
| Tables in another schema | `sql".."` |
| A cache for query results, replicas, other databases | Nothing yet |

## Events

An event says that something has happened. An event handler is a service with one operation for each event it reacts to:

```blood
@derive(std.Json, aorta.events.Event)
pub struct PostCreated { pub post_id: aorta.Id }

@derive(aorta.events.EventHandler)
pub service SearchIndex {
    fn post_created(e: PostCreated) fails { SearchFailed }
}

pub bundle SearchModule = { SearchIndex.Live, SearchIndex.Handler }
```

Events travel as JSON, so every field needs a type that JSON can hold. To carry a `std.time.Timestamp`, derive `aorta.Output` instead of `std.Json`.

`SearchIndex.Live` is the layer you write. The deriver makes `SearchIndex.Handler`, which registers it. Publish from anywhere that has `needs { aorta.events.EventBus }`:

```blood
aorta.events.publish(PostCreated { post_id: post.id })
```

Turn events on in the application's `run`, with the bus directly after the connection pool:

```blood
fn run(mut call: aorta.Call) {
    provide { aorta.RequestScope(call.scope()), sql.pg.Pooled(pool), aorta.events.EventBus.Transactional, AppModule } {
        call.run()
        aorta.events.deliver()
    }
}
```

- **Events wait for the commit.** An event published in a transaction is delivered after it commits, and forgotten if it's rolled back. One published outside a transaction is delivered too. [Why events wait](docs/adr/0005-events-wait-for-the-commit.md).
- **Event handlers run before the response leaves** but can't change it, so a slow one delays it. A crash after the commit loses the events that weren't delivered yet.
- **An event handler that fails is logged,** with its name and its error. The others still run, in no promised order, and nothing is tried again.
- **Event handlers can publish too.** After 16 rounds of events that follow from each other, the rest is dropped and logged.
- **A forgotten `deliver()` is logged** as an error for every event that was left.
- **Without a database,** use `aorta.events.EventBus.Live`.

In a test, `aorta.events.EventBus.Recorder` keeps events instead of delivering them, and `aorta.events.recorded<PostCreated>()?` lists them. It doesn't follow transactions, so it also lists events from ones that were rolled back.

### Coming from `@nestjs/cqrs`

| `@nestjs/cqrs` | Here |
|---|---|
| `CommandBus` and `QueryBus`, with a class for each command and each handler | A service, such as `PostCommands`, with one operation for each command. Its layer does the work |
| `CommandHandlerNotFoundException` | A compile error |
| `@EventsHandler(PostCreated)` | `@derive(aorta.events.EventHandler)` on a service with an operation that takes a `PostCreated` |
| `eventBus.publish(event)` | `aorta.events.publish(event)` |
| `eventBus.publishAll(events)` | A loop |
| `CqrsModule.forRoot()` | `EventBus.Transactional` and `deliver()` in `run` |
| `@Saga()` | An event handler that needs `PostCommands`. There's nothing for rules over time or several events |
| `AggregateRoot` and `EventPublisher` | The command publishes the event itself, and the transaction's commit does what `commit()` did |
| `UnhandledExceptionBus` | The log |
| `eventPublisher` in the options | Your own layer of `aorta.events.EventBus` |

## Testing

`aorta.call(req)` sends a request through the real guard and validation without a socket. `aorta.call_with(options, req)` adds the server's options, rate limits and access log.

## Develop

You need Blood 0.0.28, Clang 16 or newer, and Docker for the tests of `aorta.orm` and `aorta.events`.

```sh
blood pkg fetch
blood check
sh scripts/test.sh     # all tests, with a throwaway PostgreSQL in Docker
sh refusals/check.sh   # programs that must not compile
```

The project's vocabulary is in [GLOSSARY.md](GLOSSARY.md) and its design decisions are in [docs/adr](docs/adr).

## License

MIT
