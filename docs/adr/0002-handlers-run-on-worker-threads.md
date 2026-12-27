# Handlers run on worker threads

Blood's `http` server handles connections on one thread, and a handler that waits for a database there stops every other request. So `aorta.serve` hands every request to a pool of worker threads, and an application gives one `run` function that provides everything a request needs, inside the worker. We measured it: with a two-second query running, another route answered in 38 ms instead of waiting.

## Considered options

- **Handlers on the server's own thread:** simpler, and fine without a database. One slow query would freeze the whole server.
- **Marking slow routes as slow:** `http` supports it route by route. Forgetting one mark brings the freeze back, and nothing would warn about it.

## Consequences

- `run` provides the layers for learning the routes and for answering them, so the guard can't check one controller while another one runs.
- What outlives a request is shared between threads and has to be `shareable`. A database connection isn't, so applications share the pool and open a connection for each request.
- When every worker is busy, new requests wait. `Options.workers` sets how many there are.
