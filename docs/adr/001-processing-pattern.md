# ADR 001: Lambda architecture, with a lean speed layer

## Status
Accepted; the rebuild path for shipment events is replaced by [ADR 004](004-rebuild-by-replay-keep-archive.md) (rates stay batch, as decided here)

Date: 2026-12-11

## Context
Shipper: **SHP05 Vertex Auto Parts**, a just-in-time supplier to car factories. Parts go by sea, and by air when a production line is about to stop.

Targets:
- **Freshness:** 2 minutes.
- **Reliability:** 65% on time on every ocean lane, 95% on every air lane.
- **Budget:** $150 per month.

Evidence (`docs/metrics.md`, October 2026):
- **4 of 7 lanes miss the target.** Ocean SGSIN → BEANR is 44.4% on time, NLRTM → USHOU 50.0%, CNNGB → DEHAM 60.0%. Air DXB → FRA is 93.3%.
- **Late ocean shipments are very late:** 25 to 62 hours on average, against 1 to 3 hours for air.

So Vertex needs to know **within minutes** that an ocean shipment is slipping, while there is still time to fly the part. Monthly carrier scorecards and overpay analysis, on the other hand, are fine once a day.

The data arrives in two shapes:
- **Shipment events** arrive one at a time, all day (unbounded).
- **Carrier rate files** arrive once a day (bounded).

## Options considered
1. **Lambda:** two paths.
   - A **speed layer** streams shipment events (Pub/Sub → Dataflow → live BigQuery table) for the 2-minute ops view and the "book air" alert.
   - A **batch layer** loads the daily files into curated BigQuery tables for the exec view, and reconciles the day's live numbers.
2. **Kappa:** one streaming path for everything.
   - Rate files are also turned into events and pushed through the stream.
   - History is recomputed by replaying the log from the start.
3. **Batch only:** load everything on a schedule, for example hourly. This is the cheapest and simplest option, but it cannot meet a 2-minute freshness target.

## Decision
We chose **Lambda**, with the smallest speed layer that meets the freshness target:
- **Pub/Sub, not Kafka on GKE.**
- **One Dataflow streaming job.**

Why:
- **Only the shipment events need 2-minute freshness.** Rates come from carriers once a day. Streaming them as in Kappa would add always-on cost and complexity for no business gain.
- **The batch layer already exists and works** (sessions 1–2): the raw bucket, the BigQuery tables, and the dashboard that produced the metrics above.
- **Kappa's main strength, replaying one log to rebuild everything, is still covered.** We archive raw events to Cloud Storage and can reprocess them in batch.
- **Batch only was rejected** because it fails the freshness target, and the evidence says freshness matters: 3 of 4 ocean lanes are late often enough that Vertex must react in time.

## Consequences
- **Cost:**
  - The batch layer costs cents a month (about 2 MB of storage; BigQuery within the free tier).
  - The speed layer is the expensive part: a streaming Dataflow job and a subscription bill every hour, whether or not events arrive. It must stay well inside $150 a month. That is why Kafka on GKE is left out.
  - The real monthly figure is to be checked in the pricing calculator (session 3 stretch).
- **Freshness:**
  - Shipment status: within 2 minutes (meets the target).
  - Rates, carrier scorecards and on time per lane: daily (enough for monthly carrier reviews).
- **Complexity:** two code paths to build, run and monitor. The on-time rule (24 hours or less) must be the same in the Dataflow job and in the SQL, or the ops view and the exec view will disagree.
- **What gets harder:**
  - Keeping the two layers consistent: the nightly reconcile has to explain any difference.
  - Handling late and out-of-order events in the stream: use event time, not processing time.
  - Cost discipline: the speed layer must be stopped whenever it is not being used during the course.
