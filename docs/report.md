# Project report: a freight platform for Vertex Auto Parts (SHP05)

Suvith, December 2026. Details and evidence are in the [README](../README.md), the [metrics](metrics.md), the [cost estimate](cost-estimate.md) and my [decision records](adr/).

## 1. Architecture and why

Vertex Auto Parts supplies parts to car factories. These factories keep very little spare stock, so a missing part can stop the entire production line. Vertex mainly ships parts by sea because it is cheaper, but ships are sometimes delayed. In emergencies, they use air freight, which is faster but more expensive. They need my platform to find delayed containers early, so they have enough time to send urgent parts by air.

Ocean updates come from a generator and enter Kafka, which stores messages for 30 days and allows replay. Air updates arrive through a webhook on Google App Engine and are sent to Pub/Sub. Dataflow reads both streams. It saves the original messages in Cloud Storage, removes broken messages and duplicates, and records the actual event time. The cleaned data goes into the `live_events` table in BigQuery, and Vertex's team uses the `live_status` view to see the latest status of every shipment. I use Terraform to manage the infrastructure and GitHub Actions to check code changes.

```mermaid
flowchart LR
  subgraph gke["GKE cluster freight (europe-west3-a)"]
    gen["generator:v3 producers<br/>ocean + partner feed (schema v2)"] --> kafka["Kafka (Strimzi, 3 brokers)<br/>topic ocean-events, 30-day log"]
  end
  airgen["air shipments"] --> app["App Engine webhook<br/>(validates AIR)"] --> ps["Pub/Sub air-events<br/>+ dead letter"]
  ps --> psbq["BigQuery subscription<br/>air_events_raw"]
  kafka --> df["Dataflow freight-live (Beam)<br/>parse · dedupe on event_id · event time"]
  ps --> df
  df --> raw[("Cloud Storage raw archive<br/>every message, as received")]
  df --> live[("BigQuery live_events<br/>+ view live_status")]
  df --> dep[("BigQuery departures_by_port<br/>5-min windows")]
  kafka -. "replay the 30-day log" .-> replay["Rebuild A: replay<br/>(Dataflow --replay)"] --> rel[("carrier_reliability per day<br/>for the exec view")]
  raw -. "read every file" .-> spark["Rebuild B: Spark<br/>on Dataproc"] --> rel
  live --> ops["Ops view:<br/>latest status per shipment"]
  files["daily rate + schedule files"] --> rawf[("Cloud Storage")] --> cur[("BigQuery rates, bookings, schedules")]
  ps -. "oldest unread > 1 min" .-> alert["Cloud Monitoring alert → email"]
```

*Figure 1. The platform as I built it. Solid lines are the normal flow. Dotted lines are rebuilds and the alert.*

I chose this design because it processes shipping updates continuously instead of waiting for a daily batch. I rejected loading everything once a day, because that cannot meet Vertex's 2-minute target. Prices and schedules only change daily, so they stay in daily files ([ADR 001](adr/001-processing-pattern.md)).

With the live view, the operations team can see where each shipment is and which ones have reported a delay. A separate reliability report shows which carriers are often late. Together, they help Vertex decide when urgent parts should be sent by air.

## 2. Service choices and trade-offs

**Kafka or Pub/Sub.** I chose Kafka for ocean updates because it keeps each shipment's messages in order and lets me replay them for 30 days. I used Pub/Sub for air updates. I could have used Pub/Sub for both, but Kafka gave me a longer replay. The problem is that Kafka would cost around €127 per month, because its server runs all the time. In production, I would move ocean updates to Pub/Sub too ([ADR 003](adr/003-ocean-events-kafka-then-pubsub.md)).

**Replay or a separate Spark job.** I chose to replay messages through my Dataflow pipeline instead of keeping a separate Spark job. This uses the same processing logic, so the results stay consistent and I have less code to maintain. The downside is speed: the replay took 19 minutes and Spark took about 3. Neither of them caught the schema problem that affected 1,111 messages. Only the raw archive kept them, so I keep the archive too ([ADR 004](adr/004-rebuild-by-replay-keep-archive.md)).

**BigQuery or Databricks.** I chose BigQuery because Vertex needs quick access to live data, and at this size it costs me almost nothing. I used Databricks to check and repair older data, but I rejected it as the main platform. It would add a second system to manage, a manual export step, and extra cost for a paid version ([ADR 005](adr/005-bigquery-not-databricks.md)).

## 3. What I tried, what failed, what I changed

**The 1,111 lost messages.** I built the same reliability report in two ways, and 12 rows matched exactly. But the Spark report had one extra row with no carrier name and 122 shipments. When I checked the raw archive, I found that one partner had changed the names of two fields in its messages. My parser did not recognise the new names, so it silently dropped 1,111 messages, and about a third of that day's arrivals were missing. The raw archive still had them, so I used Databricks to match the new field names with the old ones. For carrier ATL, the count for 14 December went from 48 to 66. I have decided to update the parser to handle both formats and to alert me when messages cannot be read, but this fix is not built yet ([ADR 006](adr/006-normalise-schema-versions-at-parse.md)).

**The departure counts were 15 minutes late.** I noticed that the live shipment status updated within seconds, but the departure counts were around 15 minutes late. I count departures in 5-minute windows, and Dataflow waits before it finalises each count. My 10-minute memory for removing duplicates holds it back even longer. To improve this, I would reduce the memory to 2 minutes and add an early trigger, so a first count appears sooner. The downside is that a late duplicate could be counted, and early numbers could still change.

## 4. Meeting the targets: freshness, reliability, budget

| Target | Promised | Measured | How I measured it | Met? |
|---|---|---|---|---|
| Freshness | 2 minutes | **2–3 seconds** | Query on `live_events` while the job ran | Yes |
| Reliability, sea | 65% on every route | **50–61%** on the four routes | Arrived shipments in the raw archive, 13–14 December | No |
| Reliability, air | 95% on every route | 100%, but only 5 shipments | Same | Not proven |
| Budget | $150 a month | **≈ €275** for a full month | Unit prices from my own bill | No |

**Freshness.** I ran a query on the live table in BigQuery to see how far it was behind real time. I measured it twice, and it was 2 and 3 seconds behind. I also set up an alert that warns me if an air message waits longer than 1 minute. That is half of Vertex's 2-minute limit, so I should hear about a problem early.

**Reliability.** None of the four ocean routes reached 65%. The carrier seems to make the biggest difference. Across all of Vertex's sea shipments, HRZ was on time 39 out of 39 times, while ATL was on time only 4 out of 37 times. I would advise Vertex to use HRZ, NWL and KST where possible and to avoid ATL. In my live data, "on time" means that a shipment never reported a delay.

**Budget.** The two biggest costs are Dataflow at around €145 per month and Kafka at around €127 per month. Together, they make the platform cost around €275 per month, which is over the budget. I would remove Kafka and move the ocean updates to Pub/Sub as well. That would bring the estimated cost down to around €148 per month, which is right at the limit.

## 5. The redesign

When the platform grows to 25 customers, I need to make some changes. First, every customer must have private data, so they can only see their own shipments ([ADR 007](adr/007-multi-tenancy-shared-tables.md)). Second, I would remove Kafka and use Pub/Sub for both ocean and air updates to reduce costs. Kafka also runs in only one data centre, so removing it helps the platform stay online. Third, I would create a separate testing environment, so I can check changes before putting them into production ([ADR 009](adr/009-environments-and-delivery-pipeline.md)). Vertex also gets a daily list of ocean shipments at risk, with air alternatives, and a nightly file for its own system ([ADR 010](adr/010-vertex-at-risk-list-and-erp-file.md)). None of this is built yet.

```mermaid
flowchart LR
  subgraph sources["Shippers' feeds (25)"]
    ocean["Ocean feeds<br/>(per shipper)"]
    air["Air shipments"]
    files["Daily rate + schedule files"]
  end
  ocean -->|"🟡 Pub/Sub, not Kafka"| psO["Pub/Sub ocean-events<br/>🟢 attribute shipper_id"]
  air --> app["App Engine webhook<br/>(regional)"] --> psA["Pub/Sub air-events"]
  psO --> df["Dataflow freight-live<br/>(high availability, 1–2 workers)<br/>🟡 parse maps schema versions (ADR 006)"]
  psA --> df
  files --> rawf[("Cloud Storage<br/>daily files")] --> cur[("BigQuery rates, bookings,<br/>schedules")]
  cur -->|"air schedules"| risk
  df --> arch[("🟡 Dual-region archive bucket<br/>events/shipper=SHPxx/date=…/")]
  df --> live[("BigQuery shared tables<br/>🟢 shipper_id + row-level security")]
  live --> views["🟢 Authorized views per shipper"]
  views --> dash["Dashboards per shipper"]
  live --> bench["🟢 Daily benchmark query<br/>lanes with ≥ 3 shippers only"]
  live --> risk["🟢 Vertex: daily at-risk list<br/>ocean delays + air alternatives"]
  views --> erp["🟢 Vertex: nightly ERP file<br/>Cloud Run job → SFTP"]
  views -.-> api["⏳ Later: shipper API<br/>Cloud Run + API Gateway, per-key quotas"]
  arch -.->|"replay / rebuild in a 2nd region"| df
  subgraph ops["Operations"]
    ci["🟢 GitHub Actions CD: plan on PR,<br/>apply on merge (Workload Identity)"]
    state[("🟢 Terraform state in GCS")]
    mon["Alerts + 🟢 runbooks<br/>🟢 monthly query allowance per shipper"]
  end
  gone["❌ Removed: GKE cluster + Kafka"]
```

*Figure 2. The redesign. Green is new, yellow is changed.*

**Cost.** The new platform would cost around €234 per month for all 25 customers. That is about €9.40 per customer, which is much lower than the target of around €70. This is possible because all customers share the expensive services instead of running separate systems.

**Migration and the riskiest step.** Before switching, I would send ocean messages to both Kafka and Pub/Sub and compare the results to make sure nothing is missing. The riskiest step is the switch itself, because this is the point where customers might notice a problem. If something goes wrong, I can restart the old Dataflow job using its saved Kafka position. I would only delete Kafka after 30 days, when I am sure everything works correctly ([migration plan](redesign/migration-plan.md)).

**What I changed after the board.** I made three improvements. First, my professor said that the architecture on my slides was incomplete. I had only shown the live path, so this report shows the full data flow, including the daily files and the two ways to rebuild a table. Second, he asked why I limit each customer. A hard limit could stop a customer in the middle of their work. So each customer now gets a monthly allowance with a warning, which controls costs and keeps it fair for everyone, and a daily limit stays only as a safety stop. Third, I checked the Dataflow design again and found a mistake. By default, Dataflow can lose data if one data centre fails, so the redesign now turns on high availability ([ADR 008](adr/008-staying-up-regional-services.md)).
