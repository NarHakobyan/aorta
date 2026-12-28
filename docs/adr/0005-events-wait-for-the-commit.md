# Events wait for the commit

In `@nestjs/cqrs`, event handlers run as soon as an event is published, even if the transaction is rolled back later. In `aorta.events`, an event waits until its transaction commits, its event handlers run before the response leaves, and a rollback forgets it. So nobody gets an email about a post that was never saved. In exchange, slow event handlers delay the response, and a crash right after the commit still loses the events.

## Considered options

- **Delivering after the response, from a queue in memory:** faster responses, but every crash or restart loses whatever is queued.
- **An outbox table, written in the same transaction:** events survive a crash, but it needs a migration, a background worker, and event handlers that can get the same event twice. The event bus is a service, so an outbox can become another layer without changing publishers or event handlers.
- **Holding events where each transaction is opened:** no layer around the database, but forgetting it once brings early events back, and nothing would warn about it.

## Consequences

- The event bus wraps `sql.Db` to see transactions begin and end. It goes directly after the connection pool, beneath layers such as `sql.ReadOnly`, or savepoints stop working. It can't see a `BEGIN` or `SAVEPOINT` written as SQL.
- Events travel as JSON, because Blood has no generic services. For the same reason there's no command bus: commands and queries are operations of a service, and leaving one out is a compile error.
- An event handler that fails is logged and isn't tried again.
