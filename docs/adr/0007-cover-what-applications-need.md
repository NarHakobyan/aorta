# Cover what applications on PostgreSQL need, not all of TypeORM

`aorta.orm` started with what one application used. We went through TypeORM 1.0 and added what applications commonly need for everyday reading and writing. Something counts as covered when that takes no handwritten SQL. For reports, aggregates and the like, `sql".."` is good enough, because it can answer entities, excerpts and reports. The README lists the rest, with what to do instead.

These stay out on purpose:

- **`save()`, cascades, lazy relations and subscribers,** because [entities don't track changes](0003-entities-dont-track-changes.md).
- **Inheritance.** One table for several entities leaves most columns empty, and nothing says which of them belong together. An embedded struct shares fields without that.
- **`synchronize`.** It changes tables without anyone reading how, and can drop a column with its values.
- **Join tables that nobody sees.** They need an entity as soon as the link has a date or an order, and that would change every query over them. A join entity has a name from the start, and `through` makes it as short to load.
- **Closure tables, nested sets and materialized paths for trees.** They make reading a large tree faster, but need more bookkeeping whenever a row is added or moved, also from handwritten SQL. One recursive query over the parents' ids needs none.
