# 0011. Infrastructure as code

- **Status:** Accepted
- **Date:** 2026-12-07

## Context

The next steps deploy the images from ADR-0010 to AWS. Paid resources live for hours and are destroyed the same day, so the whole environment must come up and go away with one command. Both the owner's machine and, later, CI will change it.

The repository is public: account IDs, secrets and resource identifiers must stay out of it.

## Decision

- **Terraform 1.10 or newer** with the official AWS provider. Provider versions are pinned by the committed `.terraform.lock.hcl`.
- **State lives in a private S3 bucket**, versioned and encrypted, because it maps code to real resources and can contain secrets. Locking uses the S3 backend's own lock file (`use_lockfile = true`).
- **Two root configurations, each with its own state:**
  - `infra/bootstrap`: the state bucket only. It is first applied with local state, which is then migrated into the bucket it created. It is never destroyed (`prevent_destroy`).
  - `infra/envs/dev`: everything else, safe to destroy at any time.
- **The bucket name has a generated suffix and is not committed.** Backend blocks cannot use variables, so the name comes from a git-ignored `backend.hcl` passed to `terraform init -backend-config`.
- **Credentials come from the environment:** a short-lived SSO session locally, OIDC in CI later. No keys in code or in `*.tfvars`.
- **No modules until something is reused.**

## Alternatives

- **OpenTofu:** open-source licence and almost the same language. Terraform's BSL restricts only competing products, and Terraform is the more widely used of the two.
- **AWS CDK or Pulumi:** infrastructure in TypeScript, but CDK is tied to AWS, and both hide the resource model this track is meant to teach.
- **DynamoDB table for locking:** the usual setup before Terraform 1.10; one more resource for what S3 now does itself.
- **Creating the state bucket by hand:** no bootstrap configuration, but its settings would be neither reviewed nor reproducible.
- **One configuration for everything:** `terraform destroy` would target the bucket that holds its own state.

## Consequences

- A fresh clone needs a `backend.hcl` before `terraform init` works.
- State access equals access to every secret in it, so the bucket's permissions matter as much as the secrets' own.
- A damaged state can be restored from an earlier object version.
- A process killed mid-apply can leave the lock file behind; `terraform force-unlock` removes it.
