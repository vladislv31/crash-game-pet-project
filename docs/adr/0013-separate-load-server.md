# 0013. Load generator on a separate server

- **Status:** Accepted
- **Date:** 2026-12-10

## Context

In ADR-0012 the load generator shares a 2-vCPU instance with the game server, PostgreSQL and Redis. Under load the bots take CPU from the system they measure, so a slow result cannot be told apart from a starved generator. Load tests happen rarely, while the game runs whenever the environment exists.

## Decision

- **The load generator runs on its own EC2 instance**, created only when `load_generator_enabled` is true and destroyed by turning it off; the game server is not touched.
- **The two servers talk over the private network.** The bots reach the game server on port 3000, past nginx; nginx on the game server proxies the test dashboard to port 3100 of the load server. Security groups allow only these two paths, each from the other server's group.
- **One `Deploy` workflow updates both servers.** It finds them by tag, passes their private addresses to `ops/deploy/deploy.sh` and deploys to the load server only if it is running.
- **Same image, instance type and role as the game server, in another availability zone** (`eu-central-1b`). The game server's zone ran out of `t4g.small` capacity; crossing zones adds about a millisecond to each request of the bots.

## Alternatives

- **Keep it on the game server:** cheaper, but results measure the generator as much as the game.
- **Run the bots from a laptop or a GitHub runner:** no extra server, but the internet path and the laptop's CPU add their own latency, and port 3000 would have to be public.

## Consequences

- Without the load server the test dashboard answers 502; the game is unaffected.
- After the load server is created or replaced, the workflow has to run again so that nginx learns its new address.
- `t4g` instances throttle when their CPU credits run out. For measured runs, a fixed-performance type is a one-line change.
