# ADR 003: Ocean events on Kafka today, Pub/Sub in production

## Status
Accepted

Date: 2026-12-15

## Context
Shipper: **SHP05 Vertex Auto Parts**: freshness 2 minutes, 65% on time on every ocean lane, budget **$150 a month**.

In session 3 I crossed Kafka out of Vertex's design ([architecture](../architecture/README.md)): one shipper's events don't need a cluster that bills all day. The workshops then built the ocean feed on **Kafka on GKE** (sessions 5, 7, 8): Strimzi, 3 brokers, 3 × 10 GiB disks, 30-day retention, and the session 8 replay used that log. Air events went to Pub/Sub from the start ([ADR 002](002-air-events-messaging.md)).

Evidence from my own platform:
- Ocean volume: about 7,600 messages in ~30 hours of generator time, a few per second at most.
- Cost of the Kafka part for a production month (my bill's unit rates, [`cost-estimate.md`](../cost-estimate.md)): **≈ €127** (e2-standard-4 node €114, disks €6, cluster endpoint €7; the cluster fee €66 is covered by GKE's free tier). That alone is most of $150.
- Even with the 0-node cluster kept between sessions, the disks and endpoint cost ≈ €0.33 a day.

## Options considered
1. **Keep Kafka on GKE:** long retention (30 days), replay by consumer group, partition ordering; a node and disks running all month.
2. **Move ocean events to Pub/Sub,** like air: no cluster, pay per message; replay with `seek` (up to 7 days) and from the raw archive beyond that.
3. **Managed Kafka (Google Cloud Managed Service for Apache Kafka):** no cluster to run, but its provisioned vCPUs and memory bill every hour, so it is still an always-on cost (to be priced in the calculator before choosing it).

## Decision
For **production** we choose **Pub/Sub for ocean events (option 2)**. The platform as built keeps Kafka until the hand-in, because the course work (sessions 7–8) runs on it and the board may ask to see it.

## Consequences
- **Cost:** saves ≈ €127 a month: the platform goes from ≈ €275 to ≈ €148, right at the limit (counting euros as dollars, as the workshop suggests; converted exactly it is slightly over). Pub/Sub at Vertex's volume stays in the free tier.
- **Freshness:** unchanged: Dataflow reads Pub/Sub in seconds, as it already does for air (2–3 s measured).
- **Complexity:** less: no brokers, Strimzi operator, disks or `vpc` listener to run; one messaging service for both modes. The pipeline's Kafka read becomes a second Pub/Sub read.
- **Not built yet:** the platform still runs the ocean feed on Kafka; the change is the producers' `SINK` setting, a new topic and subscription in Terraform, and the pipeline's Kafka read.
- **What gets harder:** replay beyond 7 days needs the raw archive (session 8 showed it works, and the archive keeps everything, including schema v2). Per-shipment ordering moves to Pub/Sub ordering keys. If the platform later serves many shippers with heavy replay needs, Kafka could come back as a managed service.
