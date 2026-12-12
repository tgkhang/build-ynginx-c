# C9: process manager

**Step:** 8 · **Linux only** · **Read first:** [concepts, PART 6](../01-concepts.md#part-6-processes)

## Job

Run a master that supervises workers, and turn signals into stop, quit and reload.

## Startup order

1. Parse the config. On an error, exit with code 1 before touching anything else.
2. Open the listening sockets. Do it here, in the master, so that workers inherit them.
3. Write the pid file (a file containing the master's process id).
4. Fork `worker_processes` workers. Each creates **its own** poller after the fork; sharing one
   between processes mixes up their events.
5. The master sleeps until a signal arrives.

## Signals

| ID | Signal to the master | Command | Effect |
|----|----------------------|---------|--------|
| C9-R1 | `SIGTERM`, `SIGINT` | `-s stop` | Workers close everything and exit now |
| C9-R2 | `SIGQUIT` | `-s quit` | Graceful: workers stop accepting, close idle connections, finish active requests, exit |
| C9-R3 | `SIGHUP` | `-s reload` | See the next section |
| C9-R4 | `SIGCHLD` | (sent by the OS) | A worker ended: collect it, and start a new one unless it was meant to stop |

`ynginx -s reload` is a separate, short-lived process. It reads the pid file, sends the signal and
exits.

## Reload

| ID | Rule |
|----|------|
| C9-R5 | Parse the new config first. If it is invalid, log the error and **keep serving with the old one**. |
| C9-R6 | Listening sockets used by both configs stay open. Open the new ones, and close the ones no longer needed. |
| C9-R7 | Start the new workers **before** asking the old ones to quit gracefully. |
| C9-R8 | Old workers finish with the old config. Both generations run side by side for a while. |

## Safety

| ID | Rule |
|----|------|
| C9-R9 | A signal handler only sets a flag or writes one byte to a pipe. Allocating memory, locking or logging there can deadlock. |
| C9-R10 | A signal must wake up a sleeping event loop. Register the pipe (or a `signalfd`) with the poller. |
| C9-R11 | Collect every ended child, or it stays as a **zombie** (a dead process that still has an entry in the process table). One `SIGCHLD` can stand for several children. |
| C9-R12 | If workers die immediately after starting, wait a little before restarting them instead of forking in a tight loop. |
| C9-R13 | If the master dies, workers must not run forever unsupervised. |
| C9-R14 | Remove the pid file on exit. |
