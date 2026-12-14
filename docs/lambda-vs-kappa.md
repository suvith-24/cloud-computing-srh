# One table, two ways: Lambda vs Kappa

Session 8, run on 14 Dec 2026 in `cc-suvith-517317`. The table: **carrier reliability per day**, of the ocean shipments that arrived, how many reported a delay. The logic is one file, [`reliability.sql`](reliability.sql): Spark ran it over the raw archive (Lambda), BigQuery ran it over the replayed events (Kappa).

Both paths started from the same events: the Kafka log held **7,596** ocean messages (partitions 2,393 + 2,756 + 2,447, retention 30 days), and the archive held **7,896** messages, the same 7,596 plus 300 air events from session 6's webhook.

## The comparison

| | Lambda: batch job | Kappa: replay |
| --- | --- | --- |
| **How long to rebuild the table?** | Spark job **181 s**; with creating the Dataproc cluster first (3.5 min), about **7 min** | Whole log read in about **7 min** after launch (lag 0 on all three partitions); **19 min** launch to Drained, most of it the drain |
| **What does it cost to run?** | One `e2-standard-4` Dataproc node for about **10 min** (created 08:40, deleted 08:50): a few cents of trial credit. Needs the vCPU quota the live job uses, so the live job had to be drained first | One `e2-standard-2` Dataflow worker for about **16 min**: a few cents. Uses no new resources: the pipeline already exists |
| **How much code to maintain?** | A second code base: `spark/reliability_job.py` (58 lines), `run-batch.sh`, a cluster definition, a second runtime (Spark on Dataproc) to upgrade and secure | **No new pipeline code.** `run-replay.sh` (6 lines) runs the same `pipeline.py` and `transforms.py` as the live job with `--replay`; `build-stream-table.sh` (17 lines) runs the SQL |
| **Do the tables match?** | 13 rows: 12 carrier-days **plus one row with carrier NULL, date NULL, 122 shipments** | 12 rows |

Result of [`compare.sql`](../sessions/08-spark-on-dataproc/starter/compare.sql):

```
+---------+--------------+---------------+----------------+---------------+----------------+
| carrier | arrival_date | batch_arrived | stream_arrived | batch_on_time | stream_on_time |
+---------+--------------+---------------+----------------+---------------+----------------+
| NULL    |         NULL |           122 |           NULL |         0.525 |           NULL |
| ATL     |   2026-12-13 |            97 |             97 |         0.216 |          0.216 |
| BLC     |   2026-12-13 |            99 |             99 |         0.394 |          0.394 |
| HRZ     |   2026-12-13 |            95 |             95 |             1 |            1.0 |
| KST     |   2026-12-13 |            93 |             93 |         0.548 |          0.548 |
| NWL     |   2026-12-13 |            77 |             77 |         0.805 |          0.805 |
| ORS     |   2026-12-13 |            75 |             75 |          0.44 |           0.44 |
| ATL     |   2026-12-14 |            48 |             48 |         0.146 |          0.146 |
| BLC     |   2026-12-14 |            42 |             42 |         0.381 |          0.381 |
| HRZ     |   2026-12-14 |            45 |             45 |             1 |            1.0 |
| KST     |   2026-12-14 |            50 |             50 |          0.62 |           0.62 |
| NWL     |   2026-12-14 |            54 |             54 |         0.815 |          0.815 |
| ORS     |   2026-12-14 |            38 |             38 |         0.368 |          0.368 |
+---------+--------------+---------------+----------------+---------------+----------------+
```

**All 12 carrier-days match exactly**: same shipments arrived, same on-time share. Duplicates did not cause a difference: `COUNT(DISTINCT shipment_id)` in my query counts a duplicated ARRIVED or DELAYED once, so the archive (66 duplicate messages) and the deduplicated replay agree.

## Why they don't match: schema v2

The one difference is the NULL row. Spark's `--explore` showed two columns nobody asked for: `carrier_code` and `occurred_at`. Today's partner feed sends **schema v2**, which renamed `carrier` to `carrier_code` and `event_time` to `occurred_at`. From the archive:

| schema | messages | distinct events | no `event_time` | no `carrier` |
| --- | ---: | ---: | ---: | ---: |
| v1 | 6,485 | 6,485 | 0 | 0 |
| v2 | 1,111 | 1,045 | 1,111 | 1,111 |

- **Batch (Spark):** `spark.read.json` merges both schemas, so v2 rows have `carrier` and `event_time` NULL. They all fall into one row, carrier NULL and date NULL: the **122** v2 shipments that arrived (ATL 18, BLC 16, HRZ 22, KST 23, NWL 21, ORS 22, all on 14 Dec), 58 of them delayed.
- **Replay (Dataflow):** my session 7 `parse_event` requires `event_time`, so every v2 event is **dropped silently**. `replay_events` has 6,485 rows, exactly the 6,485 distinct v1 events in the archive.

So **neither table is right**: the batch one shows the v2 shipments under no carrier, the replay one loses them. 14 Dec's numbers for every carrier are missing about a third of its arrivals. The same query gave the same answer on the same events; the difference came from the path the data took, as the workshop said it would. A schema change is invisible to a streaming job that drops what it can't parse, and visible in the archive, because the archive keeps everything.

**The fix** (stretch, not done yet): in `parse_event`, map v2 to v1 before the checks (`occurred_at` to `event_time`, `carrier_code` to `carrier`), replay again, and compare. Then both paths would show all six carriers complete for 14 Dec.

## My choice for Vertex Auto Parts: Kappa, with the archive kept

- **Kappa** for the table itself. The launch customer needs 2-minute freshness, so the streaming pipeline must exist anyway (session 7 measured 2 to 3 s). Replaying it rebuilds the table with **one code base**, no second runtime and no extra cluster. The batch job is faster on its own (3 minutes vs 7), but it is a second implementation of the same logic that has to be kept in step with the stream.
- **Keep the raw archive** as the safety net. Kafka only keeps 30 days; the archive keeps everything, including what the stream couldn't read. Today it was the archive that showed the v2 problem. If a replay ever needs more than 30 days, Spark on the archive is the fallback, run rarely.
- **Before trusting either:** fix v2 in `parse_event`, and alert when the parse step drops more than a few percent of messages, so a schema change can't remove a third of the data quietly again.

Evidence: `run.log`, `batch.txt` (plan with 4 Exchange lines: 3 hash shuffles for the join and GROUP BY, 1 broadcast of the small `delayed` side), `compare.txt` and `why.txt` in `~/s08-evidence`.
