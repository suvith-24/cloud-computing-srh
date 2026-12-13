# ADR 002: Pub/Sub, not Kafka, for air events

## Status
Accepted

Date: 2026-12-13

## Context
Shipper: **SHP05 Vertex Auto Parts**. Targets: freshness 2 minutes, 95% on time on every air lane, budget $150 per month.

Air is Vertex's emergency mode: a part goes by air when a production line is about to stop, so air events are few (the generator sends a few per second at most) but each one matters. Airlines push events to us over HTTP (a webhook). Ocean events already run through Kafka (session 5, ADR 001's speed layer).

Evidence from session 6 (`docs/pubsub.md`): event time to Pub/Sub took 38–316 ms, median 90 ms, over 200 events; 16 of 401 messages were duplicates, each with its own message ID; seek replayed acknowledged messages; a message that was never acknowledged went to the dead-letter topic after 5 deliveries.

## Options considered
1. **Pub/Sub:** managed, priced per message, ordering per key, dead-letter topics, BigQuery subscription with no pipeline code; replay only within the retention you configure in advance (7 days here).
2. **Kafka (the same cluster as ocean events):** one messaging system for everything, 30-day replay by default; but brokers and disks run around the clock, the webhook would need a Kafka producer, and we run upgrades and broker failures ourselves.

## Decision
We chose **Pub/Sub** for air events, because at Vertex's air volume it costs nothing and needs no servers, it meets the 2-minute target with almost all of it to spare, and its ordering keys keep each shipment's events in order, which is all the dashboard needs.

## Consequences
- **Cost:** about $0 a month at this volume (inside Pub/Sub's 10 GiB free tier); App Engine scales to zero between events.
- **Freshness:** ingest adds about 0.1 s; the 2-minute budget is left for processing (session 7).
- **Complexity:** two messaging systems to know (Kafka for ocean, Pub/Sub for air), and every consumer must deduplicate on `event_id` because delivery is at-least-once.
- **What gets harder:** replay beyond 7 days must come from the BigQuery raw table rather than from Pub/Sub, and the App Engine app's region (europe-west3) can never be changed.
