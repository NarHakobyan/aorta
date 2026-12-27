# Compare entities with a live database

`aorta.orm.compare` writes a migration from the difference between the entities and a real database, as TypeORM does. It builds the wanted tables in a schema of their own, inside a transaction that is always rolled back, and reads both sides with the same queries. That way PostgreSQL itself says what `varchar(80)` or a default means, instead of us imitating it.

## Considered options

- **A snapshot file next to each migration:** no database needed, but two branches conflict in it, and it can say something else than the database does.
- **Guessing renames, as TypeORM does when exactly one column differs:** convenient until it's wrong, and then a column silently has another one's values. A rename has to be marked with `was`.

## Consequences

- Comparing needs a database on which every migration has run, and refuses otherwise, because the difference would be wrong.
- The database user needs the right to create a schema. Only developers and CI compare, not the running application.
- What an entity can't describe, such as a view, is listed, and no statement drops it. PostgreSQL still drops a check rule or an index along with a column it's about, and the migration says so.
