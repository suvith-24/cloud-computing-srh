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
- **What I'd change first:** move the ocean feed from **Kafka to Pub/Sub**, as the air feed already is. That removes the GKE node, its disks and endpoint (≈ €127) and brings the platform to ≈ €148, just inside the budget.
- **What Vertex would lose:** the 30-day Kafka log. Pub/Sub keeps acknowledged messages for at most 7 days (seek), so a Kappa rebuild further back than a week would replay from the raw archive in Cloud Storage instead (which session 8 showed works, and which keeps everything). Per-key ordering moves to Pub/Sub ordering keys.
- **Next step if that's still too tight:** replace the Dataflow job for `live_events` with a BigQuery subscription plus a deduplicating view (seconds of freshness, ≈ €0 at this volume), keeping Dataflow only for the windowed departures, or running it on a schedule.
