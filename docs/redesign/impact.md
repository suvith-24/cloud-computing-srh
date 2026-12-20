# Impact of the evolution brief

Launch customer: **SHP05 Vertex Auto Parts** (freshness 2 minutes; 65% on time per ocean lane, 95% per air lane; budget $150 a month, so **$75 per shipper on average** after the redesign).

## Requirement by requirement

| Requirement | What it touches in today's platform | Keep, change, add or remove | Priority |
|---|---|---|---|
| 1. From one shipper to 25 (isolation, deletion within 30 days, routine onboarding) | BigQuery tables (`live_events`, `departures_by_port`, `carrier_reliability_*`), the raw archive (one flat folder), the dashboard, the alert | **Change:** keep shared tables, enforce `shipper_id` with row-level security and one authorized view set per shipper; **change** the archive layout to one prefix per shipper and day; **add** a deletion runbook and script; **add** onboarding as one config row plus `terraform apply` ([ADR 007](../adr/007-multi-tenancy-shared-tables.md)) | **Now** |
| 2. Cost per shipper ($75 on average, cost of the 26th) | Every always-on part: the GKE node for Kafka (≈ €127/month) and the Dataflow worker (≈ €145) | **Remove** GKE and Kafka (ocean events to Pub/Sub, [ADR 003](../adr/003-ocean-events-kafka-then-pubsub.md)); **keep** one shared Dataflow job; **add** per-shipper cost labels and a cost-per-shipper view | **Now** |
| 3. Staying up (99.5%, survive a zone, lose ≤ 1 hour in a region) | The single-zone GKE cluster, the single-region archive bucket, Terraform state in Cloud Shell | **Remove** the zonal cluster; **keep** only regional managed services (Pub/Sub, Dataflow, BigQuery, Cloud Run, App Engine); **change** the archive to a dual-region bucket; **add** a tested rebuild in a second region from the archive ([ADR 008](../adr/008-staying-up-regional-services.md)) | **Now** |
| 4. A bigger team (environments, every change through a pipeline, anyone on call) | Terraform state files in Cloud Shell, CI that only checks (session 10), one alert | **Add** a `staging` and a `prod` project from the same Terraform; **change** state to a GCS backend; **add** CD (plan on pull request, apply on merge) with Workload Identity Federation; **add** runbooks linked from every alert ([ADR 009](../adr/009-environments-and-delivery-pipeline.md)) | **Now** |
| 5. An API for shippers | Nothing yet: data is only in BigQuery views and the dashboard | **Add later:** Cloud Run API behind API Gateway, one key per shipper mapped to its `shipper_id`, per-key quotas so one shipper can't slow the others | **Later**: the nightly files and dashboards cover the first shippers; API when a shipper signs for it |
| 6. A market benchmark (daily, no shipper can learn about another) | `carrier_reliability_*`, which is per shipper today | **Add** a daily scheduled query: on-time per carrier and lane across shippers, shown only where **at least 3 shippers** use the lane and no single shipper is more than half its shipments | **Now** (daily batch, cheap); safe rows grow as shippers join |
| Vertex 1: daily list of at-risk ocean shipments, with replacement air lanes | Ocean data (Kafka → Dataflow → `live_events`) and air data (Pub/Sub → `air_events_raw`) live apart | **Add** a scheduled BigQuery query at 06:00: open ocean shipments that reported a delay, or that sail with a carrier/lane under 65% on time, joined to air lanes into the destination region with their on-time rate ([ADR 010](../adr/010-vertex-at-risk-list-and-erp-file.md)) | **Now** |
| Vertex 2: nightly file to Vertex's ERP over SFTP | Nothing yet | **Add** a Cloud Run job, triggered by Cloud Scheduler at 02:00: exports open shipments from Vertex's view in the ERP format (a versioned template), uploads by SFTP with credentials in Secret Manager; a failed upload alerts on-call ([ADR 010](../adr/010-vertex-at-risk-list-and-erp-file.md)) | **Now** |

## Where the requirements pull against each other

- **Deleting a shipper within 30 days vs an archive we never change.** Our design depends on the raw archive to rebuild and audit. Decision: the archive stays immutable *except* for legal deletion, and is laid out as `events/shipper=SHPxx/date=YYYY-MM-DD/` so one shipper's data is one prefix to delete. BigQuery rows go with `DELETE … WHERE shipper_id = 'SHPxx'`; time travel and fail-safe keep them for up to 14 more days, still inside 30. Replays skip deleted shippers.
- **Staying up vs half the budget per shipper.** A multi-zone Kafka cluster would triple the most expensive part. Decision: no cluster at all. Pub/Sub and BigQuery don't depend on one zone, but Dataflow does by default, so it needs streaming high availability ([ADR 008](../adr/008-staying-up-regional-services.md)). A region outage is covered by the dual-region archive plus a rebuild, not by a second running copy.
- **A useful benchmark vs no shipper learning about another.** On a lane with 1–2 shippers the "average" reveals a competitor. Decision: only show lanes with at least 3 shippers and no dominant shipper; at launch most lanes will be hidden, which is the honest answer.
- **Kafka's 30-day replay vs cost.** Moving to Pub/Sub (7-day seek) loses the long log. Decision: older history is rebuilt from the archive (proved in session 8).

## Assumptions (things the brief leaves out)

- "Four times today's events": about 25,000–30,000 events a day across all shippers, still a few per second.
- Each new shipper is onboarded by us, not self-service.
- "Delete within 30 days" applies to backups too; we have none beyond BigQuery's built-in time travel and fail-safe.
- Vertex's ERP format is a fixed-width or CSV layout it specifies; we keep one template per version.
