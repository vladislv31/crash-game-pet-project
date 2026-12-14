# Crash Game

[![CI](https://github.com/vladislv31/crash-game-pet-project/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/vladislv31/crash-game-pet-project/actions/workflows/ci.yml)

A multiplayer crash game (iGaming) over WebSockets, built to learn and experiment with scaling, observability and money safety. Players bet during a 15 s betting phase, watch the multiplier grow and cash out before the round crashes. The server is authoritative: the client never decides the multiplier, the crash point or a payout.

![A crashed round with load generator bots that bet and cashed out](docs/images/game.png)

## Highlights

- **Money safety.** Every balance change has a ledger entry; bets and cash-outs are idempotent, so a client can retry after a reconnect without paying twice ([ADR-0004](docs/adr/0004-wallet-and-bet-settlement.md)).
- **Crash recovery.** After a restart the server continues the last round or voids it and refunds the stakes; a graceful shutdown drains money operations in flight.
- **Reconciliation.** A job checks 8 money invariants every minute and on demand: balances against the ledger, bets against payouts ([ADR-0007](docs/adr/0007-reconciliation.md)).
- **Observability.** One structured log event per unit of work, Prometheus metrics and a Grafana dashboard ([ADR-0005](docs/adr/0005-structured-logging.md), [ADR-0006](docs/adr/0006-metrics.md)).
- **Load lab.** Thousands of WebSocket bots driven from a page, with every run marked on the dashboard ([ADR-0008](docs/adr/0008-load-generator.md)).
- **Tournaments.** A switch in the lab starts a tournament: cash-outs of bets from 100 coins earn their multiplier as points in the same transaction, and a Redis sorted set serves the top 100 every 2 s and each player's place; PostgreSQL stays the source of truth and rebuilds the set after a Redis restart ([ADR-0009](docs/adr/0009-tournaments.md)).

![The Game server dashboard during load runs, with runs and steps marked](docs/images/grafana.png)

Built with AI-assisted development; design decisions and trade-offs are documented in [ADRs](docs/adr), the roadmap in [docs/plan.md](docs/plan.md).

## Architecture

```mermaid
flowchart TB
  players["Players<br/>React UI"] -- WebSocket --> server
  bots["Load generator<br/>WebSocket bots"] -- WebSocket --> server
  server["Game server · NestJS<br/>game loop · bets · cash-outs · tournaments · reconciliation"]
  server --> pg[("PostgreSQL<br/>wallets · ledger · bets · rounds · tournaments")]
  server --> redis[("Redis<br/>tournament leaderboard")]
  server -- metrics --> monitoring["Prometheus + Grafana"]
```

## How the game works

Rounds run one after another, driven by the server's game loop ([ADR-0002](docs/adr/0002-game-core-design.md)):

1. **Betting, 15 s.** Before it opens, the server draws the crash point (1% house edge, capped at 10 000x) and stores it with the round. Players place one bet each, optionally with an auto-cashout target.
2. **Running.** The multiplier grows as `e^(0.000107 · t)` (2x at about 6.5 s). Every 100 ms the server broadcasts a **tick** with the current multiplier. Ticks are display-only: the client draws the curve itself and ticks correct its drift.
3. **Crashed.** At the precomputed moment the multiplier reaches the crash point and the round crashes. Bets not cashed out lose.
4. **Pause, 5 s.** Then the next round opens betting; on opening, a settlement sweep settles every bet still open from earlier rounds.

A cashout is valid if the multiplier at the moment the server **received** it is below the crash point; ticks never decide money. Money moves in PostgreSQL transactions, so a bet is debited once and a cashout pays once even under retries ([ADR-0004](docs/adr/0004-wallet-and-bet-settlement.md)).

## Stack

NestJS game server with raw `ws`, PostgreSQL (TypeORM), a React + Vite client, pino logs, Prometheus metrics and Grafana dashboards. See [ADR-0001](docs/adr/0001-tech-stack.md).

| Path                  | What                                                           |
| --------------------- | -------------------------------------------------------------- |
| `apps/game-server`    | game loop, bets and cashouts, WebSocket gateway, logs, metrics |
| `apps/web`            | player UI and load lab page                                    |
| `apps/load-generator` | WebSocket bots for load runs                                   |
| `packages/contracts`  | WebSocket message types shared by server and client            |
| `infra/`              | Terraform: state bucket and the AWS environment                |
| `ops/`                | Prometheus config, Grafana dashboards, deploy script           |
| `docs/`               | plan, state, ADRs, observability guide, experiment write-ups   |

## Running locally

Requires Node 24.9+ (`.nvmrc`) and Docker. The server and the client each run in their own terminal:

```bash
npm install
docker compose up -d
npm run start:dev -w game-server
npm run dev -w web
```

The game server listens on port 3000 and applies migrations on start; the client runs on http://localhost:5173. `npm run verify` runs formatting, lint, type checks, unit and integration tests. GitHub Actions runs it on every push to `main` and every pull request, with Postgres and Redis as service containers, and builds the three Docker images alongside ([workflow](.github/workflows/ci.yml)).

Or run the whole stack from Docker images, with nginx serving the client and proxying the API and WebSocket ([ADR-0010](docs/adr/0010-containerization.md)), on http://localhost:8080:

```bash
docker compose --profile app up -d --build
```

## Deployment

Terraform creates the AWS environment, and a manually started GitHub Actions workflow delivers new versions to it ([ADR-0011](docs/adr/0011-infrastructure-as-code.md), [ADR-0012](docs/adr/0012-first-ec2-deploy.md)). For load tests the load generator gets a server of its own, so the bots do not take CPU from the game ([ADR-0013](docs/adr/0013-separate-load-server.md)). Prometheus and Grafana run on a third server and send an email when a latency objective is missed ([ADR-0014](docs/adr/0014-monitoring-server.md)). The environment exists only while it is in use, so there is no public demo.

```mermaid
flowchart LR
  actions["GitHub Actions<br/>Deploy workflow"] -- "push images (OIDC)" --> ecr["ECR"]
  actions -- "run deploy.sh (OIDC)" --> ssm["SSM"]
  ssm --> ec2["EC2: game<br/>Docker Compose: nginx · game server · PostgreSQL · Redis"]
  ssm --> load["EC2: load, during load tests<br/>load generator"]
  ecr -- pull --> ec2 & load
  browser["Browser"] -- "HTTP · WebSocket" --> ec2
  load -- "WebSocket bots (private network)" --> ec2
  monitoring["EC2: monitoring<br/>Prometheus · Grafana"] -- scrape metrics --> ec2 & load
  ec2 & load -- container logs --> cw["CloudWatch"]
  cw -- "error alarm (SNS)" --> email["Email"]
  monitoring -- "SLO alert (SNS)" --> email
```

- **No stored AWS keys.** GitHub gets short-lived credentials through OIDC, for workflows on `main` only.
- **No SSH.** Deploys and shell access go through SSM; the only open port is 80, for one allowed address.
- **Alerting.** Container logs go to CloudWatch, and an error line triggers an email; Grafana sends one when bets or cash-outs miss the 200 ms objective.

## Observability

Details for everything below are in [docs/observability.md](docs/observability.md).

- **Logs.** One JSON event per unit of work on stdout, pretty-printed by `start:dev` ([ADR-0005](docs/adr/0005-structured-logging.md)).
- **Money reconciliation.** Runs every minute; `npm run reconcile -w game-server` checks the money on demand and exits with code 1 on any mismatch ([ADR-0007](docs/adr/0007-reconciliation.md)).
- **Metrics.** `docker compose --profile observability up -d` starts Prometheus (http://localhost:9090) and Grafana (http://localhost:3001, dashboard **Game server**) ([ADR-0006](docs/adr/0006-metrics.md)).

## Load lab

With the game server and the client running, start the bots and open http://localhost:5173/lab ([ADR-0008](docs/adr/0008-load-generator.md)):

```bash
npm start -w load-generator
```

Pick a preset or edit the scenario and press Start. Every run and step is marked on the Grafana dashboard.

The same page starts and stops a tournament (`GET`/`PUT /tournaments/active` on the game server). Performance runs are done with the tournament off, since its leaderboard broadcast adds fan-out.

![The load lab running the steady preset with 100 bots](docs/images/load-lab.png)

## Load simulations

Before the load generator existed, load was hardcoded into the server to see how the metrics react. Full write-ups: [docs/experiments/load-simulations.md](docs/experiments/load-simulations.md).

- **Blocking the event loop** for 100 ms a second leaves the median tick delay near 0 but pushes p99 to ~100 ms: averages hide it, tail percentiles show it.
- **One huge short-lived array** barely costs the garbage collector; the lag comes from filling it on the main thread.
- **A million small live objects** delay ticks by ~80 ms at p99: GC cost follows the number of live objects, not bytes.

## Planned experiments

Each experiment gets a full write-up in [docs/experiments](docs/experiments) (setup, results, conclusions) and a short summary here once it runs. The order of the performance runs, their pass criteria (SLOs) and the test environment are in the [performance test plan](docs/experiments/performance-test-plan.md).

| #   | Experiment                                                              | Status                                |
| --- | ----------------------------------------------------------------------- | ------------------------------------- |
| 1   | Max connections before p99 grows                                        | runnable with the load lab            |
| 2   | Several instances behind a load balancer, Redis pub/sub                 | needs horizontal scaling              |
| 3   | Kill an instance mid-round: no lost bets or payouts                     | runnable on one instance              |
| 4   | Concurrent duplicate cashouts: paid exactly once                        | runnable: `duplicate-cashouts` preset |
| 5   | Wallet concurrency: isolation levels and row locks in PostgreSQL (MVCC) | runnable                              |
