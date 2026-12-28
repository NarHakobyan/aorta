# Hide soft-deleted rows everywhere

An entity with a `deleted` column keeps its rows when they're soft-deleted. Every query, relation, change and upsert then acts as if they weren't there, unless a query says `with_deleted`. That includes `unique` rules, which become unique indexes with `WHERE deleted_at IS NULL`, so someone can register again with the address of a deleted account. TypeORM keeps the plain rule. With it, an upsert would change a hidden row and leave it hidden.

`delete` stays a real deletion and also reaches soft-deleted rows, because a call shouldn't change its meaning when an entity gets a new column, and because something has to clear them out for good.

## Consequences

- `restore` fails with `UniqueViolation` if another row has the value by now.
- A primary key still counts every row, so an insert or upsert with the key of a soft-deleted row fails.
- Foreign keys see an update, not a deletion, so `on_delete` does nothing: soft-deleting a user leaves their posts.
- Handwritten SQL has to leave the rows out itself.
- `compare` understands a unique index that leaves out rows in which one column isn't `NULL`. It leaves other people's alone, as long as they aren't about the `deleted` column or the same columns as a `unique` rule.
