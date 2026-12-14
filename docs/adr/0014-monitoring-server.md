# 0014. Prometheus and Grafana on a monitoring server

- **Status:** Accepted
- **Date:** 2026-12-14

## Context

In AWS only CloudWatch watches the game (ADR-0012), and it sees logged errors, not the objectives in `docs/observability.md`. Prometheus and Grafana from ADR-0006 run only on the owner's machine. The load generator marks its runs in Grafana (ADR-0008), and without Grafana every run logs errors that trip the CloudWatch alarm.

## Decision

- **Prometheus and Grafana run on their own EC2 instance**, with the same images and dashboards as locally. The game server is busy under load and the load server lives only during tests, so neither is a good home for them.
- **Prometheus finds its targets through the EC2 API** by Name tag, so the load server is scraped while it exists and dropped when it is destroyed, with no redeploy.
- **Every objective in `docs/observability.md` is an alert rule, provisioned from `ops/grafana/alerting`,** with the dashboard's thresholds over the last 5 minutes. A breach must last a minute before the email; a money mismatch is sent at once. Grafana sends it to the SNS topic of the CloudWatch alarm, so both arrive at the same email address. The file is mounted only in AWS; the local Grafana stays without alert rules.
- **The monitoring role can describe instances, publish to that one topic and write logs.** Its containers reach the role through IMDS with a hop limit of 2; the other servers keep 1.
- **Grafana listens on port 3001 for the allowed address**, and for the load server's annotations. It keeps the anonymous admin access of the local setup.

## Alternatives

- **Amazon Managed Service for Prometheus and Managed Grafana:** no server to run, but Managed Grafana needs IAM Identity Center users and costs per user per month.
- **Prometheus Alertmanager:** the usual alerting path for Prometheus, but one more service to run, while Grafana already evaluates rules and supports SNS.
- **CloudWatch alarms on the game metrics:** one alerting system, but each custom metric is billed and histograms produce many.
- **Static target lists written by the deploy workflow:** no EC2 permissions for the containers, but a new or removed load server would stay unknown until the next deploy.

## Consequences

- Anyone who reaches Grafana is an admin; only the allowed address and the load server can reach it.
- Metrics and Grafana changes made in the UI are lost when the monitoring server is replaced.
- An error in the Grafana–Prometheus link also sends an email, held for the same minute as the rule.
- Containers on the monitoring server can act with its role; the role is limited to reading instance data, one topic and the log group.
