# Air events through Pub/Sub

Session 6, run on 2026-12-13 in project `cc-suvith-517317`, the course route: App Engine webhook → Pub/Sub topic `air-events` → BigQuery subscription → `freight.air_events_raw`.

```
Generator (airline) --POST /events--> App Engine webhook (europe-west3) --publish, ordering key = shipment_id--> topic air-events (7-day retention)
                                                                   |-- air-events-debug        (pull, ordered, dead letter after 5 deliveries)
                                                                   |-- air-events-to-bigquery  --> freight.air_events_raw
                                                                   `-- (session 7: air-events-dataflow)
```

## Webhook

URL: **https://cc-suvith-517317.ey.r.appspot.com**

My change to `app/main.py`: after the required-field check, any event whose `mode` is not `AIR` is refused **before** it is published, with a `400`. A 400 says the sender's event is wrong, so a carrier should fix it rather than retry, and nothing for the Kafka path ends up in Pub/Sub or BigQuery.

Good request (`mode: AIR`):

```
HTTP/2 202 
{"message_id":"22921905560802586"}
```

Bad request (`mode: OCEAN`):

```
HTTP/2 400 
{"error":"this webhook takes AIR events only; mode 'OCEAN' belongs on the Kafka path"}
```

## Events in BigQuery

After 200 air events from the generator (plus the test event), per event type:

```
+------------+--------+
| event_type | events |
+------------+--------+
| BOOKED     |     56 |
| RECEIVED   |     52 |
| DEPARTED   |     42 |
| ARRIVED    |     32 |
| DELIVERED  |     19 |
+------------+--------+
```

Delay from `event_time` (when it happened) to `publish_time` (when Pub/Sub stored it), over all 200 generated events:

```
+--------+-----------+--------+-----+
| min_ms | median_ms | max_ms |  n  |
+--------+-----------+--------+-----+
|     38 |        90 |    316 | 200 |
+--------+-----------+--------+-----+
```

The ingest path adds about a tenth of a second (median 90 ms). Against Vertex's 2-minute freshness target, that leaves almost all of the budget to whatever processes the stream (session 7).

A pull from `air-events-debug` while the generator ran (ordering key | event type | event ID | delivery attempt):

```
LIVE-SHP05-387d12-000050 | BOOKED | cf516e65-d8e | attempt 1
LIVE-SHP03-387d12-000010 | BOOKED | 4c41748a-26b | attempt 1
```

## Duplicates

200 more events with `--duplicates 0.1`, then the count over the last 15 minutes (it includes step 4's events too):

```
+----------+--------------------+-----------------+
| messages | pubsub_message_ids | distinct_events |
+----------+--------------------+-----------------+
|      401 |                401 |             385 |
+----------+--------------------+-----------------+
```

**16 duplicates**: 401 messages but only 385 distinct `event_id`s. Every duplicate got its **own** Pub/Sub message ID (401 IDs for 401 messages), so Pub/Sub cannot tell that two messages carry the same event; only `event_id` can. Pub/Sub may also redeliver on its own (at-least-once delivery). Whatever reads this stream must therefore deduplicate on `event_id`, which makes it idempotent (session 3).

## Replay with seek

`gcloud pubsub subscriptions seek air-events-debug --time=<10 minutes ago>` brought back messages that had already been acknowledged:

```
LIVE-SHP06-cdd92f-000015 | BOOKED | 55e70785-b4b | attempt 1
LIVE-SHP05-387d12-000030 | BOOKED | fdd0fe59-a9a | attempt 1
LIVE-SHP03-387d12-000060 | BOOKED | 8c6ee45a-491 | attempt 1
LIVE-SHP06-387d12-000045 | BOOKED | a4a858dd-1a3 | attempt 1
LIVE-SHP07-387d12-000025 | BOOKED | 04ca15c9-499 | attempt 1
```

Same idea as Kafka's `--reset-offsets` (session 5), with one difference: in Pub/Sub, replay only works because retention was configured **in advance** (`retain_acked_messages = true`, 7 days on the subscription and topic). In Kafka, keeping the log is the default.

## Stretch: dead letters

One event (`dl-1`) pulled without acknowledging it, every 25 seconds (ack deadline 20 s):

```
DL-1 | BOOKED | dl-1 | attempt 1
DL-1 | BOOKED | dl-1 | attempt 2
DL-1 | BOOKED | dl-1 | attempt 3
DL-1 | BOOKED | dl-1 | attempt 4
DL-1 | BOOKED | dl-1 | attempt 5
```

From the dead-letter subscription afterwards:

```
DL-1 | BOOKED | dl-1 | attempt -
```

The same message came back with `deliveryAttempt` 1 to 5, then stopped and appeared in `air-events-dead-letter-debug`. Keeping undeliverable messages beats both alternatives. Retrying for ever would block that shipment's ordered events behind a message that will never succeed ("poison message"), and dropping it would silently lose an event. In the dead-letter topic someone can inspect it, fix the cause and replay it.

Not run: the canary-release stretch (a second App Engine version with 10% of traffic). It needs a second deploy, which I skipped to keep build storage minimal.

## Pub/Sub or Kafka for Vertex Auto Parts' air events?

**Keep Pub/Sub.** Air is Vertex's emergency mode, a few events a second at most, and Pub/Sub costs nothing at that volume (well inside the 10 GiB free tier), while Kafka needs brokers and disks running around the clock against a $150 budget. There are also no brokers to patch or replace. **Ordering** is kept per shipment through the ordering key, which is all the dashboard needs. **Replay** is weaker than Kafka's (7 days configured here, and only because it was set up in advance), but the BigQuery table keeps every raw event for good, so a longer rebuild can start from there.

## Cost

App Engine scaled to zero after the traffic (`gcloud app instances list`: 0 items), Pub/Sub and BigQuery stayed inside their free tiers, and no VMs exist (`gcloud compute instances list`: 0 items). The only lasting charge is the stored build of the webhook, a fraction of a cent a month.
