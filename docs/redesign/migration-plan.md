# Migration plan

From today's platform (Vertex only, Kafka on GKE, one project) to the redesign ([v2](../architecture/v2.md)), without losing data. The raw archive is what makes this safe: every message since session 7 is in it, so anything downstream can be rebuilt.

## Phases

| Phase | What changes | What keeps running meanwhile | How you know it worked | How you'd undo it |
|---|---|---|---|---|
| 0. Foundations (week 1) | Terraform state moves to a GCS bucket (`terraform init -migrate-state`); a `staging` project from the same code; CD with Workload Identity Federation; runbooks linked from alerts | Everything; nothing in prod changes | `terraform plan` shows "No changes" in prod from the pipeline; staging builds from scratch | Point back to local state (kept as a copy); delete staging |
| 1. Ocean events to Pub/Sub (week 2) | New topic `ocean-events` with a `shipper_id` attribute; producers write to **both** Kafka and Pub/Sub; a second Dataflow job reads Pub/Sub into staging tables | The current Kafka → Dataflow job and its tables | For a week, counts per shipper, day and event type match between old and new (within duplicates, compared on distinct `event_id`) | Stop the new producer sink and job; Kafka never stopped |
| 2. Cut over (week 3) | Prod Dataflow reads Pub/Sub only; drain the Kafka job; producers stop writing to Kafka | Pub/Sub keeps 7 days, so a failed cutover can be replayed | `live_events` freshness stays 2–3 s; the freshness alert stays quiet; counts match the archive | Restart the Kafka job from its committed offsets (the Kafka log is still there for 30 days) |
| 3. Tenancy (week 3–4) | Row access policies and per-shipper authorized views; archive re-laid out by `shipper=…/date=…` (copy, verify, then delete the flat folder); dual-region bucket | Dashboards read through the new views; the old ones stay until checked | A test user for shipper A gets 0 rows of shipper B in every view; file counts and bytes match before and after the archive copy | Views and policies are additive: drop them; the flat archive is deleted only after the check |
| 4. New features (week 4–5) | Daily benchmark, Vertex's at-risk list and nightly ERP file | All of the above | Vertex confirms one week of files load in its ERP; benchmark hides lanes with fewer than 3 shippers | Pause the scheduled jobs |
| 5. Remove the old platform (after 30 days) | Delete the GKE cluster and Kafka disks (only once the Kafka log is no longer needed for undo) | The new platform | Billing shows no GKE or disk SKUs | None needed: everything is in the archive |
| 6. Onboard shippers 2–25 (months 2–6) | One config row and `terraform apply` per shipper | Everything | The new shipper sees its data, and only its data | Remove its row, views and archive prefix (the deletion runbook) |

## The data

- **What moves, and how:** live tables are rebuilt by replaying through the new pipeline (Pub/Sub seek for the last 7 days, the archive for anything older), as in session 8. The archive is copied to the new per-shipper layout, never edited in place.
- **How you check nothing was lost:** distinct `event_id` counts per shipper, day and event type between the archive and each table (the session 8 comparison, scripted); file counts and total bytes for the archive copy; the carrier reliability table compared row by row with `compare.sql`.
- **What you delete, and when:** the flat archive folder after its copy is verified; Kafka and GKE 30 days after cutover; a departing shipper's rows (`DELETE … WHERE shipper_id`) and archive prefix within 30 days of its request. BigQuery's time travel and fail-safe hold deleted rows up to 14 days, inside the 30.

## Cost while you migrate

Phases 1–2 run Kafka and Pub/Sub side by side: one extra Dataflow worker for about two weeks (≈ €60) on top of today's ≈ €275 a month. After phase 5 the platform falls to ≈ €234 a month for all 25 shippers. **The riskiest step is the cutover in phase 2**; it is the only one that changes what ops see. It is undone by restarting the old job from its Kafka offsets, which is why Kafka is deleted last.
