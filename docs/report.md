# Project report: a freight-analytics platform for SHP05 Vertex Auto Parts

*Draft of sections 1–4, 15 December 2026. Section 5 follows the evolution brief and the board.*

## 1. Architecture and why

Vertex supplies car factories that run just in time. Parts go by sea, and by air when a production line is about to stop. So the platform's first job is to tell ops, within **2 minutes**, that an ocean container is slipping, while there's still time to fly the part. Its second job is to show the execs which carriers and lanes keep the promise of **65% on time on every ocean lane and 95% on every air lane**, within **$150 a month**.

The platform, as built in my project `cc-suvith-517317` (diagram in the [README](../README.md)):

- **Ingest:** ocean events from a generator on **GKE** into **Kafka** (Strimzi, 3 brokers, 30-day log); air events through an **App Engine** webhook into **Pub/Sub**, with a dead-letter topic and a BigQuery subscription.
- **Speed layer:** one **Dataflow** (Beam) job reads both, writes every message unchanged to a **raw archive in Cloud Storage**, then parses, deduplicates on `event_id`, stamps event time and writes `live_events` (with the view `live_status`) and 5-minute `departures_by_port` windows to **BigQuery**.
- **Rebuilds:** carrier reliability per day, built from one shared SQL file, either by **replaying** the log through the same pipeline or with **Spark on Dataproc** over the archive.
- **Batch data:** daily rate and schedule files in Cloud Storage and BigQuery (session 2).
- **Operations:** Terraform for every Google Cloud resource, **CI** on GitHub Actions, a **freshness alert**, a dashboard and a **budget**.

The shape follows the targets: only shipment events need minutes, so only they are streamed; rates arrive once a day and stay batch ([ADR 001](adr/001-processing-pattern.md)). The raw archive is there because a stream that drops or misreads data must be replayable. Session 8 proved why ([section 3](#3-what-i-tried-what-failed-what-i-changed)).

## 2. Service choices and tradeoffs

| Choice | Instead of | Why, for Vertex | What it costs me |
|---|---|---|---|
| **Pub/Sub** for air events ([ADR 002](adr/002-air-events-messaging.md)) | Kafka | Serverless, pay per message, retries and dead letters built in; air volume is small | 7-day replay window, at-least-once delivery (16 duplicates in 401 messages in session 6, removed downstream) |
| **Kafka on GKE** for ocean events, **Pub/Sub in production** ([ADR 003](adr/003-ocean-events-kafka-then-pubsub.md)) | Pub/Sub now | The course built the ocean feed on Kafka, and its 30-day log made the session 8 replay possible | ≈ €127 a month for the node, disks and endpoint: most of the budget, so it goes |
| **Dataflow** for the speed layer | Spark Structured Streaming, BigQuery subscriptions only | Event time, windows, dedupe and an archive in one managed job; measured 2–3 s behind real time | ≈ €145 a month for one always-on worker |
| **Replay + archive** to rebuild ([ADR 004](adr/004-rebuild-by-replay-keep-archive.md)) | a Spark batch layer | One code base: the batch job was faster (181 s vs 19 min) but is a second implementation to keep in step | Replay limited by log retention; the archive covers older history |
| **BigQuery** to serve ([ADR 005](adr/005-bigquery-not-databricks.md)) | a Databricks lakehouse | Seconds-fresh, serverless, free at this volume, no export step | No Delta-style version history beyond 7 days; ML through BigQuery ML or Vertex AI |
| **Map schema versions at parse** ([ADR 006](adr/006-normalise-schema-versions-at-parse.md)) | drop what doesn't match | Silent loss of a third of a day's data is worse than a few lines of mapping | Every new producer version needs a mapping and a test |

What I rejected and why: **batch only** (fails the 2-minute target), **Kappa for the rate files** (always-on cost for data that changes daily), **Dataproc for the rates** (2 MB a month fits in BigQuery), and a **lakehouse** (a second platform and an export step for one customer).

## 3. What I tried, what failed, what I changed

- **Sessions 4–5 on minikube, then on GKE.** To keep my credit, I first ran Kubernetes and Kafka on minikube in Cloud Shell. Kafka's brokers crash-looped until I switched minikube to the `kindnet` network, because Cloud Shell's kernel lacks `br_netfilter`. For sessions 7–8 I built the same thing on GKE, exactly as the workshops do.
- **My parser dropped bad events, as it should, but also good ones.** In session 7, `parse_event` returns `None` for broken or incomplete messages instead of crashing the job (13 tests pass). In session 8 the partner feed switched to **schema v2** (`carrier_code`, `occurred_at`). My parser dropped all **1,111 v2 messages** without an error, while Spark put them under carrier NULL: 122 shipments. Both tables agreed on all 12 carrier-days and were both wrong for 14 Dec. Only the raw archive still had the data. In session 9 the Databricks silver table mapped v2 back, and its gold table was the only complete one (ATL 66 arrivals on 14 Dec, not 48). Change: [ADR 006](adr/006-normalise-schema-versions-at-parse.md).
- **Duplicates.** Pub/Sub delivered 401 messages for 385 events (session 6) and the archive holds 66 duplicates. Deduplicating on `event_id` and counting `DISTINCT` shipments made every path agree.
- **Freshness has two clocks.** `live_events` was 2–3 s behind, but the watermark, held back by the 10-minute duplicate memory, kept `departures_by_port` about 15 minutes behind. Per-event status meets the target; windowed counts don't. I'd shorten the duplicate memory to 2 minutes and add an early trigger.
- **Operations.** `docker push` from Cloud Shell was refused 13 times in session 8, so I built the image with Cloud Build. CI caught a formatting error in my session 1 Terraform before it reached `main`. A pull request went red on a badly formatted line, then green after `terraform fmt`. And I pasted a GitHub token at the shell prompt once, then regenerated it and cleaned the history.

## 4. Meeting the targets: freshness, reliability, budget

| Target | Promised | Measured | Met? |
|---|---|---|---|
| Freshness | 2 minutes | **2–3 s** for live status (Dataflow system latency 3–7 s); windowed departures ~15 min | ✅ ops view |
| Reliability | 65% ocean, 95% air, every lane | Ocean lanes **50–61%** (live, Dec) and 44–71% (batch, Oct); air 100% on 5 shipments (Dec), 93–100% (Oct) | ❌ ocean |
| Budget | $150 a month | Spent €6.28 before credits; **≈ €275** for a production month | ❌ now, ✅ planned |

**Freshness** is met, and watched: an alert emails me when the oldest unread air event is older than **1 minute**, half the target. In a drill it fired about 12 minutes after a test event (threshold at 3 minutes), most of that being Monitoring's reporting delay. That delay is the honest limit of this kind of alert.

**Reliability is not met on any of Vertex's four ocean lanes** (SGSIN → BEANR 61%, NLRTM → USHOU 56%, CNSHA → ITGOA 50%, CNNGB → DEHAM 50%), and the platform can't change how ships sail. What it can do is show where the problem is. Across Vertex's ocean shipments **HRZ was on time on 39 of 39 and ATL on 4 of 37**, the same pattern as October's batch data (HRZ 7/7, ATL 4/11). Booking the contracted lanes with HRZ, NWL and KST, and flagging the containers already delayed at sea (5 of Vertex's when the stream stopped), is the recommendation. Air looks fine but rests on too few shipments to prove 95%.

**The budget is missed today**: two always-on machines, the Dataflow worker (≈ €145) and the Kafka node (≈ €127), make up almost all of ≈ €275. Moving ocean events to Pub/Sub ([ADR 003](adr/003-ocean-events-kafka-then-pubsub.md)) brings it to **≈ €148**, just inside $150. Replacing Dataflow for `live_events` with a BigQuery subscription and a deduplicating view would take it close to zero, at the cost of the event-time windows. A budget alert at 50%, 90% and the 100% forecast tells me when it drifts. Costs so far are from Billing Reports, and the production month uses my bill's own unit rates ([`cost-estimate.md`](cost-estimate.md)).
