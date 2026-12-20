# ADR 008: Stay up with regional services and a two-region archive

## Status
Accepted (design, not built)

Date: 2026-12-20

## Context
The evolution brief promises shippers that the ops view is **available 99.5% of every month** (about 3.6 hours of downtime). **One zone going down must not take the platform down**, and **losing a region may cost at most one hour of data**. The average cost per shipper must stay under half of Vertex's $150.

Today's platform does not meet this:
- All three Kafka brokers run on **one GKE node in one zone** (`europe-west3-a`). If it fails, the ocean feed stops.
- The Dataflow job runs with default settings. Google's documentation says such a streaming job keeps some of its state in a single zone and can **lose data in a zone outage**.
- The raw archive is in one region only.

## Options considered
1. **Regional services, one active region:** Pub/Sub instead of Kafka, Dataflow with streaming high availability, and the archive in two regions. Rebuild in the second region if the first is lost.
2. **Keep Kafka on a three-zone GKE cluster:** keeps the 30-day log, but needs about three times the nodes. One node already costs ≈ €114 a month.
3. **Run everything in two regions at once:** the fastest recovery, but it doubles Dataflow, the most expensive part.

## Decision
We chose **option 1**:
- **Zone outage:** remove GKE and Kafka ([ADR 003](003-ocean-events-kafka-then-pubsub.md)). Start Dataflow with Streaming Engine, regional worker placement and `--dataflow_service_options=requires_high_availability`, so its state is copied across zones.
- **Region outage:** keep the raw archive in a dual-region bucket (Frankfurt plus a second EU region) with **turbo replication**, which is designed to copy new files within 15 minutes. With the pipeline's 5-minute archive files, the expected loss is about 20 minutes, inside the one hour. Default replication usually takes an hour or less, but its stated objective is 12 hours, so it can't support the promise.

## Consequences
- **Cost:** no cluster, so ≈ €127 a month less. High availability has no extra charge during Google's preview, and that could change. Turbo replication adds a charge per GB, small at a few GB a month.
- **Freshness:** still seconds for the live table. High availability adds a few seconds to the watermark.
- **Complexity:** the rebuild in a second region needs a runbook and a practice run in staging. Until that has been timed, the recovery time is unknown, and a region outage could break the 99.5%.
- **What gets harder:** streaming high availability is a preview feature, so it must be tested before shippers depend on it. The fallback is to restart the job in another zone, and events wait in Pub/Sub meanwhile.

Sources: [Dataflow streaming high availability](https://docs.cloud.google.com/dataflow/docs/guides/streaming-high-availability), [Cloud Storage availability and durability](https://docs.cloud.google.com/storage/docs/availability-durability).
