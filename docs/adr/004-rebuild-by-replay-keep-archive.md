# ADR 004: Rebuild tables by replay, and keep the raw archive

## Status
Accepted

Date: 2026-12-15

## Context
Shipper: **SHP05 Vertex Auto Parts**. [ADR 001](001-processing-pattern.md) chose Lambda: a stream for shipment status and a batch layer for the daily rate files. In session 8 I built the same table, **carrier reliability per day**, both ways with one SQL file:

| | Lambda: Spark on Dataproc over the archive | Kappa: replay the log through the streaming code |
|---|---|---|
| Rebuild time | 181 s job, ~7 min with the cluster | log read in ~7 min, 19 min to drained |
| Code | a second code base (Spark job, cluster) | none new: the same pipeline with `--replay` |
| Result | 12 carrier-days equal, plus a NULL row (122 shipments) | 12 carrier-days equal; v2 events dropped |

Both missed the partner feed's schema v2 ([`lambda-vs-kappa.md`](../lambda-vs-kappa.md)); only the raw archive kept those events, which is how I found it.

## Options considered
1. **Lambda for shipment events:** keep a Spark batch job that recomputes from the archive.
2. **Kappa for shipment events:** rebuild by replaying through the one streaming code base; keep the archive as the source of truth.
3. **Kappa without an archive:** rely on the message log only.

## Decision
We chose **option 2**: shipment-event tables are rebuilt by replay through the same pipeline, and every message stays in the raw archive in Cloud Storage. The daily rate files stay batch, as in ADR 001: they arrive once a day and need no stream.

## Consequences
- **Cost:** no Dataproc cluster to keep; a replay costs a Dataflow worker for ~20 minutes (cents). The archive is a few MB a month.
- **Freshness:** live tables stay 2–3 s behind; a full rebuild takes ~20 minutes.
- **Complexity:** one implementation of the event logic, so the ops view and the exec view can't drift apart. The pipeline must stay replayable: deterministic, deduplicated on `event_id`, windowed on event time.
- **What gets harder:** replay is limited by log retention (7 days on Pub/Sub, [ADR 003](003-ocean-events-kafka-then-pubsub.md)); older rebuilds read the archive, which needs a batch read path through the same parsing code. The archive's small-files problem (599 files after 20 minutes) needs compaction or date-partitioned folders.
