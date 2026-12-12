# C1: event loop and timers

**Steps:** 2 (loop), 5 (timers) · **Read first:** [concepts, PART 4](../01-concepts.md#part-4-serving-many-clients-at-once)

## Job

Own the OS readiness service, all connections and all timers. Wake up the right connection at
the right moment. It knows nothing about HTTP.

## Data it owns

| Data | Purpose |
|------|---------|
| Poller | An `epoll` instance |
| Listening sockets | Registered for "readable", which here means "a client is waiting" |
| Connection table: token → connection | A **token** is a value you give `epoll_ctl` in `epoll_event.data`; events carry it back. In C this is the fd, or a pointer to the connection |
| Timers, ordered by deadline | Finds the nearest deadline quickly |

## Rules

| ID | Rule |
|----|------|
| C1-R1 | Every socket, listening or connected, is non-blocking. |
| C1-R2 | When a listening socket is ready, accept **until would-block**. Several clients can hide behind one event. |
| C1-R3 | A failure on one connection closes only that connection. The loop continues. |
| C1-R4 | If accept fails because there are no free fds (`EMFILE`), log it and keep running. Don't retry in a tight loop. |
| C1-R5 | Closing a connection removes its registration, its table entry and its timer. All three. |
| C1-R6 | An event for a token that no longer exists is ignored. This is normal: the connection may have been closed earlier in the same batch of events. |
| C1-R7 | The wait timeout is the time to the nearest deadline, or infinite if there are no timers. Never poll with a fixed short interval. |
| C1-R8 | Deadlines use a **monotonic** clock (one that never jumps), not the wall clock. |
| C1-R9 | Each connection has at most one active timer. Setting a new one replaces the old one. |
| C1-R10 | At most `worker_connections` connections are open. At the limit, stop accepting until one closes. |

## Timers

You need three operations: set a deadline for a token, cancel it, and remove everything that has
already expired. The C library has no sorted set, so choose one:

| Structure | Set / cancel | Find nearest | Use it |
|-----------|--------------|--------------|--------|
| Array of connections, scan all | instant | slow | First version. Correct, and fine for 1000 connections |
| **Binary min-heap**, each connection storing its position | fast | instant | Second version, a good exercise |
| Red-black tree | fast | fast | What nginx does. Not needed here |

Hide the choice behind `timer.h`, so that you can replace it without touching other files.

## Freeing a connection safely in C

`epoll_wait` returns several events at once. Suppose handling the first event closes connection B,
and the second event in the same batch is also for B. If you already called `free(B)`, its pointer now
points to released memory (**use-after-free**). If you use the fd instead, `accept` may already have
given the same number to a new client.

Safe pattern: on close, mark the connection as closed, close the fd, and put it on a "to free" list. Skip events
for closed connections. Free the list after the whole batch. This is how to meet C1-R6.

## Typical mistakes

| Symptom | Likely cause |
|---------|--------------|
| 100% CPU while idle | Write interest left on, or a wait timeout of 0 |
| Some clients hang under load | You accept or read once per event instead of until would-block |
| fd count keeps growing | A close path that skips C1-R5 |
| A new client gets an old client's timeout | The timer was not cancelled before its token was reused |
