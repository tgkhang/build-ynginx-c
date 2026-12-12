# C2: connection

**Steps:** 1 (simple), 2 (non-blocking), 5 (keep-alive), 9 (sendfile) · **Read first:** [the state table](../02-architecture.md#part-3-connection-states)

## Job

Represent one client: its socket, its state, the bytes received but not yet used, and the bytes
not yet sent.

## Data it owns

| Data | Notes |
|------|-------|
| Socket | Only this component reads and writes it |
| State | One of the states in the table |
| Read buffer | Received bytes not yet used. May hold part of a request, or several |
| Parser state | See [C3](C03-request-parser.md) |
| Output queue | Memory blocks and file ranges, plus how much is already sent |
| Keep-alive flag | Decided when the headers are complete |

## Reading and writing

| ID | Rule |
|----|------|
| C2-R1 | On "readable", read until would-block, EOF, or the buffer limit. |
| C2-R2 | If the buffer limit stopped you, data is still waiting. Read again after making room, **without waiting for a new event**. |
| C2-R3 | EOF before a complete request: close silently. |
| C2-R4 | After a partial write, remember the position and turn write interest on. When everything is sent, turn it off. |
| C2-R5 | Try to write immediately. Wait for a writable event only after would-block. |
| C2-R6 | Never load a large file into memory whole. Read a piece (for example 64 KB), send it, continue. Step 9 replaces this with `sendfile`. |
| C2-R7 | While a response is being written, don't handle the next pipelined request. Leave it in the buffer. |
| C2-R8 | A write error such as "broken pipe" means the client left. Close quietly. Ignore the signal `SIGPIPE` at startup, or it kills the process. |
| C2-R9 | **Lingering close:** before closing after an error response, shut down the sending side, read and throw away input briefly (limit both time and bytes), then close. This avoids the reset from [concepts, PART 2](../01-concepts.md#part-2-talking-over-the-network). Optional until step 11. |

## Keep-alive (step 5)

| ID | Situation | Connection afterwards |
|----|-----------|-----------------------|
| C2-R10 | HTTP/1.1, no `Connection` header | Stays open |
| C2-R11 | HTTP/1.1 with `Connection: close`, in any letter case | Closes (observed) |
| C2-R12 | HTTP/1.0, no `Connection` header | Closes (observed) |
| C2-R13 | HTTP/1.0 with `Connection: keep-alive` | Stays open (observed) |
| C2-R14 | The response is 400, 413, 414, 501 or 505 | Always closes (observed) |
| C2-R15 | The response is 301, 304, 403, 404, 405 or 502 | Follows R10-R13 (observed) |
| C2-R16 | The request has a body you did not read | Read and discard it, or close. Never parse body bytes as a request |

Every response states the decision in a `Connection: keep-alive` or `Connection: close` header.

## Timeouts (step 5)

| ID | Timeout (nginx default) | Measured | When it expires |
|----|-------------------------|----------|-----------------|
| C2-R17 | `client_header_timeout` (60s) | From the start until **all** headers have arrived. **Not** restarted by each byte (observed) | Close without sending anything (observed) |
| C2-R18 | `keepalive_timeout` (75s) | From the end of a response to the first byte of the next request | Close without sending anything (observed) |
| C2-R19 | `send_timeout` (60s) | Between two successful writes, not in total | Close |

R17 is what defeats **slowloris**, an attack that holds connections open by sending
one byte at a time. Restarting the timer on every byte would let the attack work.
