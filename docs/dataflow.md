# The speed layer on Dataflow

Session 7, run on 2026-12-13 in `cc-suvith-517317`: job `freight-live` on Dataflow (one `e2-standard-2` worker, europe-west3), reading ocean events from Kafka on my GKE cluster and air events from Pub/Sub. My finished `transforms.py` is next to this file.

## What the pipeline does, box by box

1. **Read Kafka** (topic `ocean-events`, through Kafka's `vpc` listener on the node's internal IP) and **Read Pub/Sub** (subscription `air-events-dataflow`, its own copy of session 6's topic), then **Flatten** them into one stream.
2. **Archive:** every message exactly as it arrived, bad and duplicate ones too, written to `gs://cc-suvith-517317-raw/events/` in 5-minute windows of arrival. This is the lake: whatever the next boxes get wrong, the originals are still there.
3. **Parse:** my TODO 1. Broken JSON, non-objects, missing or empty required fields and unknown event types become `None` and are dropped, instead of crashing. A streaming job that raises on one message retries it for ever.
4. **Deduplicate** on `event_id`, my TODO 3 (not `shipment_id`, which would merge a shipment's BOOKED and DEPARTED). Each ID is remembered for 10 minutes.
5. **Event time:** my TODO 2. Each event is stamped with its own `event_time`, so windows follow when the ship left, not when we heard about it.
6. **live_events:** every unique event, straight into BigQuery. The view `live_status` picks each shipment's latest event: the ops answer to "where is my container now?".
7. **departures_by_port:** DEPARTED events, 5-minute fixed windows of event time, counted per port. A window is written once the watermark passes its end.

On the sample file first: 403 lines, 3 bad, 17 duplicates, so **383 rows**, and all 403 lines archived. Tests: 13 passed.

## Freshness: target 2 minutes, measured 3 seconds

Vertex Auto Parts' target is **2 minutes**. Measured from `freight.live_events` while the job ran:

```
+----------------+---------------------+-----+-------+
| seconds_behind | rows_in_live_events | air | ocean |
+----------------+---------------------+-----+-------+
|              3 |                3071 | 300 |  2771 |
+----------------+---------------------+-----+-------+
```

**seconds_behind = 2 s** at the first check and **3 s** about 20 minutes after launch: far inside the target. 3072 rows, 3072 distinct event IDs, so no duplicate reached the table; 300 air and 2771 ocean.

Job metrics, read from Cloud Monitoring (seconds, one point a minute):

```
job/data_watermark_age points: 4 | latest: [('01:35:00', 813.0), ('01:36:00', 874.0), ('01:37:00', 934.0), ('01:38:00', 994.0)]
job/system_lag points: 5 | latest: [('01:35:00', 7.0), ('01:36:00', 4.0), ('01:37:00', 5.0), ('01:38:00', 3.0), ('01:39:00', 6.0)]
```

- **System latency** (time an event spends inside the pipeline) stayed at **3 to 7 s**. That is what `seconds_behind` measures, because `live_events` is written straight after deduplication, without waiting for anything.
- **Data freshness** (how far the watermark is behind real time) **kept growing, to about 16 minutes**. The 10-minute duplicate memory holds the watermark back, and only the windowed count waits for the watermark. So `departures_by_port` is roughly 15 minutes behind while `live_events` is seconds behind.

Departures per port, per 5 minutes of event time (first windows, about 20 minutes after launch):

```
+---------------------+-------+------------+
|    window_start     | port  | departures |
+---------------------+-------+------------+
| 2026-12-13 01:25:00 | CNSHA |         21 |
| 2026-12-13 01:25:00 | PVG   |         16 |
| 2026-12-13 01:25:00 | HKG   |         13 |
| 2026-12-13 01:25:00 | CNNGB |         12 |
| 2026-12-13 01:25:00 | SGSIN |         12 |
| 2026-12-13 01:25:00 | SIN   |         11 |
| 2026-12-13 01:25:00 | DEHAM |         11 |
| 2026-12-13 01:25:00 | ICN   |          9 |
| 2026-12-13 01:25:00 | FRA   |          8 |
| 2026-12-13 01:25:00 | NLRTM |          7 |
| 2026-12-13 01:25:00 | DXB   |          7 |
| 2026-12-13 01:25:00 | CNYTN |          5 |
| 2026-12-13 01:25:00 | GBFXT |          5 |
| 2026-12-13 01:25:00 | KRPUS |          4 |
| 2026-12-13 01:20:00 | CNSHA |         12 |
| 2026-12-13 01:20:00 | GBFXT |         10 |
| 2026-12-13 01:20:00 | KRPUS |         10 |
| 2026-12-13 01:20:00 | DEHAM |          7 |
| 2026-12-13 01:20:00 | CNYTN |          6 |
| 2026-12-13 01:20:00 | NLRTM |          5 |
+---------------------+-------+------------+
```

The ops view, shipments whose latest event is a delay:

```
+--------------------------+-------+---------+----------+-------------+---------------------+
|       shipment_id        | mode  | carrier | location | delay_hours |     event_time      |
+--------------------------+-------+---------+----------+-------------+---------------------+
| LIVE-SHP04-affc01-000208 | OCEAN | BLC     | DEHAM    |          29 | 2026-12-13 01:33:57 |
| LIVE-SHP06-affc01-000193 | OCEAN | BLC     | CNSHA    |          14 | 2026-12-13 01:33:37 |
+--------------------------+-------+---------+----------+-------------+---------------------+
```

The archive: **599 files** after about 20 minutes, a few messages each. That is Dataflow writing one file per bundle of work, the classic small-files problem that session 8's Spark job reads anyway.

## One change for Vertex

**Shorten the duplicate memory from 10 minutes to 2, and give the departures count an early trigger.** Vertex's promise is 2-minute freshness. `live_events` already meets it, but the windowed counts trail by about 15 minutes, purely because the watermark waits for the 10-minute duplicate check. Resends from carriers and Pub/Sub redeliveries arrive within seconds, so 2 minutes still catches them. That would bring the counts close to the target without dropping the archive or the dedupe. Every duplicate older than 2 minutes would still be in the archive, and the session 8 batch job deduplicates the whole day anyway.

## Cost

One `e2-standard-2` worker for about 30 minutes (01:26 to 01:56 UTC, the 12-minute drain included), and the GKE node (e2-standard-4) for about 45 minutes. Then the job was drained and the node pool scaled to 0. The cluster, Kafka's three 10 GiB disks, the tables, the subscription and the archive stay for session 8.
