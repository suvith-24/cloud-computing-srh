# Architecture: SHP05 Vertex Auto Parts platform

Adapted from the course reference platform (`architecture/README.md`) for my launch customer, SHP05 Vertex Auto Parts. Freshness target **2 minutes**, reliability **65% ocean / 95% air on every lane**, budget **$150 per month**.

**Live** boxes must meet the 2-minute freshness target. **Batch** boxes run on a schedule.

```mermaid
flowchart LR
  subgraph speed["Speed layer · LIVE (2 min)"]
    events["Shipment events<br/>(departures, arrivals, delays)<br/>session 4"] --> pubsub["Pub/Sub<br/>session 6"]
    pubsub --> dataflow["Dataflow streaming<br/>event-time windows,<br/>late-data handling<br/>session 7"]
    dataflow --> bqlive[("BigQuery live<br/>shipment status")]
    bqlive --> ops["Ops view: at-risk<br/>ocean shipments"]
    ops --> alert["NEW: alert<br/>'ocean late, book air'"]
  end
  subgraph batch["Batch layer · BATCH (daily)"]
    files["Rate and schedule files<br/>built · session 2"] --> gcs[("Cloud Storage raw<br/>built · sessions 1–2")]
    gcs --> load["bq load / scheduled query<br/>built · session 2"]
    load --> bqcurated[("BigQuery curated<br/>rates, bookings, schedules<br/>built · session 2")]
    bqcurated --> exec["Exec view: on time per lane,<br/>carrier scorecard, overpay<br/>built · session 2 (Data Studio)"]
  end
  pubsub -. "raw events archived<br/>(replay, audit)" .-> gcs
  bqlive -. "nightly reconcile" .-> bqcurated

  classDef live fill:#fde2e1,stroke:#c0392b,color:#000;
  classDef batchc fill:#e1ecfd,stroke:#2c5aa0,color:#000;
  classDef newc fill:#fff3c4,stroke:#b7950b,color:#000;
  class events,pubsub,dataflow,bqlive,ops live;
  class files,gcs,load,bqcurated,exec batchc;
  class alert newc;
```

## Changes from the reference platform

| Change | Why, for Vertex |
|---|---|
| **Added:** an alert from the ops view ("ocean shipment late, book the part by air") | Vertex switches to air "when a production line is about to stop". 3 of 4 ocean lanes miss the 65% target (`docs/metrics.md`), so the live layer must *act*, not only show. |
| **Added:** raw events archived from Pub/Sub to Cloud Storage | Keeps an immutable copy, so the stream can be replayed after a bug and the batch layer can reconcile against it. |
| **Added:** a nightly reconcile from live to curated tables | The batch numbers (on time per lane, carrier scorecard) are the ones the contract is judged on; the live table is for reacting fast. |
| **Crossed out:** Kafka on GKE | Pub/Sub alone does the job for one shipper's event volume. A Kafka cluster on GKE runs (and bills) around the clock, which would use most of a $150 budget by itself. Kafka is still built in session 5 to learn it, then torn down. |
| **Crossed out:** Dataproc for the rate files | The rate files are about 2 MB a month; `bq load` and SQL in BigQuery already handle them (session 2). A Spark cluster is built in session 8 to learn it, not for Vertex. |
| **Kept as batch:** rates, bookings and the exec view | Carriers send rates once a day, and the board reviews carriers monthly. Nothing there needs 2-minute freshness. |

The processing pattern (two layers instead of one stream) is recorded in [ADR 001](../adr/001-processing-pattern.md).
