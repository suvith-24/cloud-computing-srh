# Cost estimate

Launch customer: **SHP05 Vertex Auto Parts** (budget **$150 per month**; my billing account is in euros, so the figures below are in EUR, which the workshop says is close enough).

## What you've spent so far

From **Billing → Reports**: project `cc-suvith-517317`, 16 November to 15 December 2026, grouped by **Service**, usage cost **before credits** (read on 15 Dec; billing data can lag by up to a day, so the last day's Dataproc and Dataflow minutes may be missing).

| Service | Spent so far | What it was |
|---|---|---|
| Compute Engine | €0.58 | The GKE node (e2-standard-4: 8.3 vCPU-hours €0.21, 33 GiB-hours RAM €0.11), the Kafka and boot disks (pd-balanced, €0.25), Dataproc licence €0.01 |
| Kubernetes Engine | €4.93 | Zonal cluster fee, 54 hours at €0.091/hour while `freight` existed (12 to 15 Dec), even at 0 nodes. Covered by GKE's free tier |
| Dataflow | €0.23 | Streaming jobs (sessions 7 and 8): 2.2 vCPU-hours €0.17, RAM €0.03, Streaming Engine €0.02 |
| Dataproc | €0.01 | Licence fee for the ~10-minute single-node cluster (its VM is in Compute Engine) |
| BigQuery | €0.00 | 13 MiB of streaming inserts, a few MB of queries: free tier |
| Cloud Storage | €0.00 | Raw archive, staging buckets: free tier |
| Pub/Sub | €0.00 | Air events and the BigQuery subscription: free tier |
| App Engine | €0.00 | ~1 instance-hour of the webhook: free tier |
| Networking | €0.52 | Private Service Connect endpoint of the GKE cluster (54 h, €0.49), Network Intelligence Center |
| Cloud Monitoring | €0.02 | Prometheus samples from GKE |
| **Total** | **€6.28** | Paid by savings: GKE free tier and trial credit. Trial credit actually used: €273.17 − €272.32 = **€0.85** |

## What it would cost for a month in production

Every part running all 730 hours of a month, priced from **my own bill's unit rates** (cost ÷ usage per SKU above) and the Cloud Billing Catalog (RAM €0.003429 per GiB-hour, zonal cluster €0.091055 per hour, europe-west3).

| Part of your platform | What runs | Per month |
|---|---|---|
| Kafka on GKE: node | 1 × e2-standard-4 (4 × €0.0254 + 16 GiB × €0.0034 ≈ €0.157/hour) | €114 |
| Kafka on GKE: disks | 30 GB node boot disk + 3 × 10 GiB Kafka volumes, pd-balanced at ≈ €0.107/GiB-month | €6 |
| GKE cluster fee | €0.091/hour × 730 = €66, covered by GKE's free tier for one zonal cluster | €0 |
| GKE private endpoint | Private Service Connect endpoint, ≈ €0.009/hour | €7 |
| Dataflow speed layer | 1 × e2-standard-2 streaming worker (2 vCPU × €0.076 + 8 GiB × €0.0034 ≈ €0.18/hour), Streaming Engine units, worker disk | ≈ €145 |
| Pub/Sub, BigQuery, Cloud Storage, App Engine | Air events, live tables, archive, webhook at SHP05's volume | ≈ €1 (free tiers) |
| Monitoring | 1 alert condition, dashboard | < €1 |
| Batch rebuilds | Dataproc or a replay, ~1 hour a month | ≈ €1 |
| **Total** | | **≈ €275 per month** |

## Against the budget

- **Over budget by about €125 (≈ 80%)**: ≈ €275 a month against $150. The budget alert I created in session 10 will say so: it emails at 50%, 90% and on the forecast for 100%.
- **The most expensive parts** are the two always-on machines: the **Dataflow worker** (≈ €145) and the **GKE node running Kafka** (≈ €127 with its disks and endpoint). Both are needed by the current design: Dataflow gives the 2–3 second freshness (target: 2 minutes), Kafka gives the replayable ocean log behind the Kappa rebuild.
- **What I'd change first:** move the ocean feed from **Kafka to Pub/Sub**, as the air feed already is. That removes the GKE node, its disks and endpoint (≈ €127) and brings the platform to ≈ €148, right at the limit (counting euros as dollars, as the workshop suggests; converted exactly it is slightly over).
- **What Vertex would lose:** the 30-day Kafka log. Pub/Sub keeps acknowledged messages for at most 7 days (seek), so a Kappa rebuild further back than a week would replay from the raw archive in Cloud Storage instead (which session 8 showed works, and which keeps everything). Per-key ordering moves to Pub/Sub ordering keys.
- **Next step if that's still too tight:** replace the Dataflow job for `live_events` with a BigQuery subscription plus a deduplicating view (seconds of freshness, ≈ €0 at this volume), keeping Dataflow only for the windowed departures, or running it on a schedule.

## The redesign: 25 shippers (session 11)

The evolution brief: 25 shippers, about four times today's events, and an average cost of **half Vertex's budget per shipper: $75 (≈ €70) a month**. Design in [`architecture/v2.md`](architecture/v2.md): no GKE or Kafka, shared tables with `shipper_id` ([ADR 007](adr/007-multi-tenancy-shared-tables.md)), a staging and a prod project. Same unit rates as above (my own bill).

| Part | Shared or per shipper | Per month, all 25 | Per shipper |
|---|---|---|---|
| Dataflow streaming job (1 e2-standard-2 worker, autoscaling to 2 at peaks; ≈ €0.18/worker-hour) | Shared | ≈ €200 | €8.00 |
| Pub/Sub (ocean + air, ≈ 30,000 events a day) | Shared | ≈ €1 | €0.04 |
| App Engine webhook (F1, mostly inside the free tier) | Shared | ≈ €5 | €0.20 |
| Staging project (Dataflow ~2 hours a working day for tests, small tables) | Shared | ≈ €10 | €0.40 |
| Monitoring alerts, Cloud Scheduler, Secret Manager, Terraform state bucket | Shared | ≈ €3 | €0.12 |
| BigQuery storage and queries (≈ 1 GB and ≈ 80 GB of queries per shipper; first 1 TB of queries free) | Per shipper | ≈ €10 | €0.40 |
| Dual-region archive (≈ 1 GB per shipper, plus operations) | Per shipper | ≈ €3 | €0.12 |
| Daily benchmark and per-shipper reports and files (scheduled queries, Cloud Run jobs) | Per shipper | ≈ €2 | €0.08 |
| **Total** | | **≈ €234** | **≈ €9.40** |

- **Against the target:** ≈ €9.40 per shipper against ≈ €70: **well inside**. Most of the saving is removing the GKE node (≈ €127) and sharing one Dataflow worker 25 ways instead of one per customer.
- **Vertex's own extras** (daily at-risk list, nightly ERP file by SFTP) are a scheduled query and a Cloud Run job of a few seconds each: under €1 a month, inside "per shipper" above.
- **The 26th shipper adds ≈ €0.60 a month**: its storage, its queries and its share of files and archive. The step change comes only when Pub/Sub throughput needs a third Dataflow worker (+≈ €130): one worker handles thousands of events a second, so that is far beyond 26 shippers at today's rates.
- **Biggest risk to the number:** query volume. A shipper whose dashboards scan full tables can cost more than the rest together, which is why tables are partitioned by day, clustered by `shipper_id`, and each shipper's queries carry a cost label and a per-user quota.

### After the board: a monthly allowance instead of only a hard limit

At the board on 18 December, my professor asked why I limit each shipper. BigQuery charges for the data each query reads, so one heavy shipper could raise the cost for everyone. But a hard limit could also stop a shipper in the middle of their work. So I changed the plan:

- **Monthly allowance:** every shipper gets a fixed amount of query data in its price. I would start from the ≈ 80 GB a month this estimate assumes and adjust it with real usage.
- **Warning:** the shipper and the on-call engineer hear at 80% of the allowance. Queries carry a shipper label, and a daily job adds up what each one used.
- **Extra use is charged,** so a heavy shipper pays for itself and the others don't.
- **A daily limit stays as a safety stop,** set high, only to catch a runaway query.

This doesn't change the totals above. It changes who pays when one shipper uses more than expected.
