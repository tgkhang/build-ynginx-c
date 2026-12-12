# C13: load balancer

**Step:** 13 · **Pure**: pass it the current time as an argument instead of letting it read the clock

## Job

Choose which upstream server gets a request, and remember which ones are failing.

```nginx
upstream backend {
    server 10.0.0.1:9000 weight=5;
    server 10.0.0.2:9000 max_fails=3 fail_timeout=30s;
}
location / { proxy_pass http://backend; }
```

A **peer** is one `server` line.

## Interface

```
choose(now, already_tried) -> peer | none
report(peer, success | failure, now)
```

## Smooth weighted round-robin

The obvious method for weights 5:1:1 gives `a a a a a b c`: five requests in a row hit one server.
nginx spreads them out. Every peer has a fixed `weight` and a `current` value that starts at 0.
For each request:

1. Add every peer's `weight` to its `current`.
2. Choose the peer with the largest `current`. On a tie, take the first in the list.
3. Subtract the sum of all weights from the chosen peer's `current`.

| Request | After 1 (a, b, c) | Chosen | After 3 (a, b, c) |
|---------|-------------------|--------|-------------------|
| 1 | 5, 1, 1 | a | -2, 1, 1 |
| 2 | 3, 2, 2 | a | -4, 2, 2 |
| 3 | 1, 3, 3 | b | 1, -4, 3 |
| 4 | 6, -3, 4 | a | -1, -3, 4 |
| 5 | 4, -2, 5 | c | 4, -2, -2 |
| 6 | 9, -1, -1 | a | 2, -1, -1 |
| 7 | 7, 0, 0 | a | 0, 0, 0 |

The order is `a a b a c a a`, then it repeats. Real nginx with one worker gives exactly this (observed).

## Rules

| ID | Rule |
|----|------|
| C13-R1 | The default method is the algorithm above, with a default weight of 1. |
| C13-R2 | `least_conn`: choose the peer with the fewest active requests relative to its weight. Break ties with R1. |
| C13-R3 | `max_fails` (default 1) failures within `fail_timeout` (default 10s) make a peer unavailable for `fail_timeout`. Then it is tried again. `max_fails=0` turns this off. |
| C13-R4 | If a peer fails before any response reached the client, try the next one. Each peer at most once per request. |
| C13-R5 | Connection errors and timeouts count as failures. A normal 404 or 500 from the upstream does not. |
| C13-R6 | Don't retry a POST that was already sent. It could run twice, for example charging a customer twice. |
| C13-R7 | No peer is left: 502. |
| C13-R8 | Connection reuse: keep up to `keepalive N` idle upstream connections. Reuse one only if its last response was read completely. Remove it if it closes while idle. |
| C13-R9 | If a **reused** connection fails before any response byte, the upstream probably just closed it. Try again on a new connection, within the limits of R6. |

**Each worker balances on its own.** With two workers the combined order looks different, for
example `a a b a` (observed). Test the order with `worker_processes 1`, or directly as a unit test.
