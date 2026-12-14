# End of week 3: one table, three platforms

Sessions 7–9, run in `cc-suvith-517317` and Databricks Free Edition (14 Dec 2026). The table throughout: **carrier reliability per day**, from one shared query, [`reliability.sql`](reliability.sql).

## Both versions run

| | Lambda | Kappa |
| --- | --- | --- |
| Runs on | **Speed layer:** Dataflow job `freight-live` (Beam) reading Kafka on GKE and Pub/Sub, writing `live_events` 2–3 s behind real time. **Batch layer:** Spark on a single-node Dataproc cluster over the raw archive in GCS. | One code base: the same Dataflow pipeline, run with `--replay` as a new consumer group from Kafka's first offset, into `replay_events`; BigQuery runs the SQL |
| Rebuild | Spark job 181 s (about 7 min with creating the cluster) | log read in about 7 min; 19 min launch to drained |
| Worked? | Yes: 13 rows in `carrier_reliability_batch` | Yes: 12 rows in `carrier_reliability_stream` |

## What session 8's comparison showed

All 12 carrier-days matched exactly, but both tables were wrong for 14 Dec. The partner feed switched to **schema v2** (`carrier_code`, `occurred_at`): Spark merged the schemas and put 122 shipments under carrier NULL; the replay's parser dropped every v2 event because it had no `event_time`. Neither failed loudly.

## What today's gold table adds

In Databricks the same archive went through **bronze** (7,896 raw messages, as they came), **silver** (7,830 rows = 7,830 distinct events: 66 duplicates removed, and v2 mapped back to v1 with `COALESCE(event_time, occurred_at)` and `COALESCE(carrier, carrier_code)` instead of dropped) and **gold** (the same `SELECT`).

| arrival date | batch | stream | gold |
| --- | --- | --- | --- |
| 13 Dec, all six carriers | same | same | same (ATL 97, BLC 99, HRZ 95, KST 93, NWL 77, ORS 75) |
| 14 Dec ATL / BLC / HRZ / KST / NWL / ORS | 48 / 42 / 45 / 50 / 54 / 38 | same | **66 / 58 / 67 / 73 / 75 / 60** |
| carrier NULL | 122 | – | – |

Gold is the only complete table: it is the one I'd show Vertex's exec. The fix lived in one place, the silver step, and every table downstream inherits it.

Also from the notebook:

- **Time travel:** overwriting silver with one carrier left 1,503 rows; `versionAsOf 0` still had 7,830, and `RESTORE` put them back. The Delta log makes the folder a table with history.
- **A first model** (935 arrived ocean shipments, 44% delayed), logistic regression logged with MLflow: **lane only** 0.541 accuracy, *worse* than always saying "on time" (0.559); **with carrier** 0.719 accuracy, 0.72 balanced. The carrier is what predicts a delay. That helps a shipper **choosing** a carrier at booking time; an ops team watching ships at sea would want live signals (the latest event, the delay hours so far), which this model doesn't use.

## A lakehouse next to BigQuery, for Vertex Auto Parts

- **Where it fits:** a single governed copy of the raw data (bronze) with cleaning that everyone reuses (silver), history and rollback for free (Delta time travel), and notebooks plus MLflow for the delay model in the same place as the data.
- **Where it doesn't:** everything Vertex needs today already runs in Google Cloud: the stream lands in BigQuery within seconds, BigQuery answers the dashboards serverlessly, and moving data to Databricks means an export step (today a manual one) and a second platform to run, secure and pay for. For one launch customer that is more platform than the problem needs.
- **My choice:** keep BigQuery as the serving layer and do the **silver lesson there**: normalise schema versions in one cleaning step (in the pipeline's `parse_event` and a BigQuery view), keep the raw archive as bronze. Revisit a lakehouse when there are data scientists training models across several customers' data.
