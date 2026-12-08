# 0012. Deploy to a single EC2 instance

- **Status:** Accepted
- **Date:** 2026-12-08

## Context

The stack from ADR-0010 has to run in AWS, created and destroyed by `infra/envs/dev` (ADR-0011), and new versions have to reach it without manual work on the server. The environment lives for hours, has one user and holds no data worth keeping.

The game has fake auth (ADR-0003), and the test dashboard lets anyone who can open it start a load run, so the deployment must not be open to the internet.

## Decision

- **One EC2 instance runs the whole compose profile `app`**, PostgreSQL and Redis included: `t4g.small` (ARM, 2 GB) with Ubuntu 24.04. `docker-compose.deploy.yml` switches the apps to registry images and publishes the game on port 80.
- **Images live in ECR**, tagged with the commit hash.
- **The `Deploy` workflow is started by hand.** It builds the images on an ARM runner, pushes them and runs `ops/deploy/deploy.sh` on the server through SSM.
- **GitHub Actions authenticates through OIDC.** The deploy role trusts only workflows on `main` of this repository; it can push to the three ECR repositories and run commands on this one instance. The role ARN is a repository secret, and the account ID is masked in the public logs.
- **A public subnet with an internet gateway, no NAT Gateway.**
- **Shell access through SSM Session Manager:** no SSH port and no key pair.
- **Inbound traffic: port 80 from one allowed address only**, set in a git-ignored `terraform.tfvars`.
- **Container logs go to CloudWatch Logs** through Docker's `awslogs` driver in non-blocking mode and are kept for 7 days. A metric filter counts lines with `level: error`, and an alarm on it sends an email through SNS.
- **IMDSv2 is required, with a hop limit of 1**, so containers on the bridge network cannot obtain the instance role's credentials.

## Alternatives

- **ECS Fargate with RDS and ElastiCache:** redundancy and managed data, at the cost of a load balancer and several more services for an environment with one user.
- **Private subnet behind a NAT Gateway:** hides the instance, but the gateway costs more per hour than the instance itself. The security group already blocks inbound traffic.
- **SSH for access and deploys:** an open port and a long-lived key to protect, with access managed outside IAM.
- **AWS access keys in GitHub secrets:** simpler to set up, but they do not expire and work from anywhere if leaked.
- **Deploy on every push to `main`:** would fail most of the time, because the environment is usually destroyed.
- **Prometheus and Grafana on the server (ADR-0006):** they would share 2 GB of memory with the game and go down together with the server they watch.

## Consequences

- Replacing or destroying the instance deletes the database. Destroying the environment also deletes the images.
- A deploy restarts the game server, so there is a short downtime.
- Any failure of the instance stops everything; there is no redundancy.
- Traffic is plain HTTP. Nothing sensitive may be entered.
- The deploy role can run any command as root on the instance, so write access to `main` equals root on the server.
- When the allowed address changes, the security group needs another `terraform apply`.
- Log lines can be lost when CloudWatch is slower than the application. The game is never blocked by logging.
- The alarm sees only logged errors: a dead server logs nothing and raises no alarm.
