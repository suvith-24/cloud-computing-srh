# ADR 009: Staging and production, changed only through a pipeline

## Status
Accepted (design, not built)

Date: 2026-12-20

## Context
The evolution brief adds **five engineers**. Nobody may try a change on the platform shippers use, **nothing in production changes by hand**, and anyone on call must know what to do when an alert fires.

Today:
- There is **one project**, `cc-suvith-517317`, used for both testing and measuring.
- **Terraform state is in files in my Cloud Shell**, so nobody else can apply a change safely.
- CI checks formatting, validity and tests (session 10), but deployment is by hand. CI already caught a formatting error in my own Terraform before it reached `main`.

## Options considered
1. **Two projects (staging and prod), state in Cloud Storage, GitHub Actions deploys.**
2. **One project with separate datasets for testing:** cheaper, but a mistake in permissions or Terraform can still reach production.
3. **Deploy by hand with a checklist:** no setup, but the brief rules it out, and it depends on one person.

## Decision
We chose **option 1**:
- `freight-staging` and `freight-prod` are built from the **same Terraform**, with different variables.
- State moves to a versioned Cloud Storage bucket per environment, with locking, so two people can't apply at once.
- A pull request shows the Terraform **plan**. A merge applies to staging. Production needs an **approval** from a second person.
- GitHub signs in with **Workload Identity Federation**, so there is no key to leak. I leaked a GitHub token once during session 10, so this matters to me.
- Every alert links to a **runbook**: what it means, what to check first, how to undo.

## Consequences
- **Cost:** ≈ €10 a month for staging, because its Dataflow job only runs during tests ([cost estimate](../cost-estimate.md)).
- **Freshness:** no change.
- **Complexity:** the pipeline gets permission to change production, so its own permissions must be limited and reviewed.
- **What gets harder:** urgent fixes take longer, because they go through the pipeline too. Staging has less data than production, so it won't show every problem.
