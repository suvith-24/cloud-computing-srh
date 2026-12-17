# ADR 007: One shared set of tables, separated by `shipper_id`

## Status
Accepted

Date: 2026-12-17

## Context
The evolution brief: the platform serves **25 shippers** within six months, at about four times today's events. **No shipper may ever see another's data**, a departing shipper's data must be **deleted within 30 days, wherever it is** (including the raw archive), onboarding must be routine, and the average cost per shipper must stay under **half Vertex's budget, about $75 a month**.

Today everything is single-tenant: one dataset `freight`, one pipeline, one flat archive folder `events/`, and tables that already carry `shipper_id` because the generator sends it (7 shippers' events share them today).

## Options considered
1. **Shared tables with `shipper_id`:** one pipeline and one set of tables; BigQuery row-level security and one authorized view set per shipper; the archive laid out as `events/shipper=SHPxx/date=…/`.
2. **One dataset (and archive bucket) per shipper:** strong isolation by IAM; deletion is "drop the dataset"; but 25 copies of every table, view and Terraform resource, and the benchmark has to read across 25 datasets.
3. **One Google Cloud project per shipper:** the strongest isolation, but 25 pipelines and Dataflow workers. At ≈ €145 a month per Dataflow worker, that alone is far over $75 per shipper.

## Decision
We chose **option 1**. Isolation is enforced in three places: a row access policy on every shared table (`shipper_id = the caller's shipper`), per-shipper authorized views as the only thing a shipper's dashboard, file export or future API can read, and per-shipper prefixes in the archive. Onboarding a shipper is one row in a `shippers` config table plus `terraform apply`, which creates its views, its IAM group and its archive prefix. It takes under an hour, with no redesign.

## Consequences
- **Cost:** the expensive parts (one Dataflow job, Pub/Sub, BigQuery) are shared 25 ways: ≈ €15 per shipper ([cost estimate](../cost-estimate.md)). The 26th shipper adds only its storage and queries, a few euros.
- **Freshness:** unchanged: one pipeline, 2–3 s behind real time.
- **Complexity:** every query and view must carry the `shipper_id` filter, and a mistake there is a data leak. So tests in CI check every view against a second shipper's rows, and row-level security stays on as the second guard.
- **What gets harder:** deleting a shipper means a `DELETE` on shared tables (BigQuery keeps the rows in time travel and fail-safe for up to 14 more days, inside the 30) and deleting its archive prefix; a shipper wanting a fully separate environment would need an exception (option 2) at extra cost.
