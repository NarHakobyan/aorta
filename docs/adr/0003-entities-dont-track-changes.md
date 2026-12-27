# Entities don't track changes or query the database

People coming from TypeORM will look for `repository.save(entity)`, cascades and relations that load themselves. An entity here is a plain value: writes name the columns they change, and relations are `.None` until a query loads them. We gave up the convenience because `save` has to guess what changed, so two requests can overwrite each other, and because Blood's traits are pure, so an entity can't reach the database by itself anyway.

## Considered options

- **Loading relations with joins, as TypeORM does:** one query instead of several, but rows repeat for each related row, and paging then needs a second query to count the right ones. One more query for each relation keeps paging simple.
- **Building on Blood's `sql.Table`:** it has no foreign keys, enum types or rules over several columns, and a deriver sees only its own attributes, so ours couldn't add them. Entities still implement `sql.Row`, so handwritten SQL can answer them.

## Consequences

- A page and its relations are separate queries, and can see changes made between them. Where that matters, use a transaction that is isolated from them.
- Hashing a password or anything else a TypeORM subscriber would do happens where the row is written.
