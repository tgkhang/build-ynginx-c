# ynginx specification

This folder says **what** to build and **how to know it is right**. It contains no
finished code: writing that is your job.

## Reading order

| # | File | Answers | When to read |
|---|------|---------|--------------|
| 1 | [01-concepts.md](01-concepts.md) | What is a socket, an event loop, a state machine? | Once, before any code |
| 2 | [02-architecture.md](02-architecture.md) | What are the parts, and how does a request travel through them? | Once, then as a map |
| 3 | [03-steps.md](03-steps.md) | What do I do next? | Every coding session |
| 4 | [components/](components/) | What exactly must this part do? | When a step points to one |
| 5 | [04-acceptance.md](04-acceptance.md) | Am I finished with this step? | Before and after each step |
| 6 | [toolbox.md](toolbox.md) | Which C function does this? What must I know first? Which C mistakes are waiting for me? | Before step 1, then at the start of each step |

[../NGINX-SOURCE.md](../NGINX-SOURCE.md) lists the nginx source files to study for each step,
[../SETUP.md](../SETUP.md) explains the environment, and [../TESTING.md](../TESTING.md) the test tools.

## How to work through one step

1. Open the step in [03-steps.md](03-steps.md) and read the components it links to.
2. Read its acceptance criteria **before** coding. They are your target.
3. Close everything and explain the mechanism in your own words, on paper. If you can't,
   go back to the concepts.
4. Do the tasks in order. Each ends with something you can check, so you are never more
   than one small task away from working code.
5. Check every criterion, commit, then `git tag step-NN`.

If you use an AI assistant, ask it to explain a concept or to review code you already wrote,
not to write the component. Being stuck for a while is where the learning happens.

## IDs

| ID | Meaning | Example |
|----|---------|---------|
| `C3` | A component | C3 is the request parser |
| `C3-R20` | A rule (requirement) of that component | "HTTP/1.1 without Host is 400" |
| `T3.2` | A task inside step 3 | "parse the request line" |
| `AC-3.4` | An acceptance criterion of step 3 | "the split test passes" |

Use them in commit messages and test names, for example `c3_r20_missing_host_is_400`.

## Scope

| Version | Steps | What you have at the end |
|---------|-------|--------------------------|
| **v1: simple nginx** | 1-7 | A configurable static file server with keep-alive, virtual hosts and locations |
| **v2: real nginx shape** (optional) | 8-13 | Worker processes, zero-downtime reload, logs, reverse proxy, load balancing |
| **Extras** | | gzip, TLS, hardening. [Ideas only](../NGINX-SOURCE.md#extras), not specified here |

**v1 is a complete project.** Stopping there is a success, not a failure.

Deliberately left out: HTTP/2 and HTTP/3, HTTP/0.9, `Range` requests, `rewrite`, variables
such as `$host`, caching, and third-party modules.

## Where the rules come from

Status codes, messages and timings marked **(observed)** were measured on real
**nginx 1.30.6** (the `nginx:stable` image, December 2026). Rules without the mark come
from nginx's documented behaviour or are design decisions for this project. If the spec and
real nginx ever disagree, **nginx wins**: check it, then fix the spec.

Places where ynginx differs from nginx on purpose are marked **Deviation**.
