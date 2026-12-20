# Cloud Computing and Data Architectures — SRH Hamburg, Winter 2026

Over five weeks you build a freight-analytics data platform on Google Cloud, layer by layer, then redesign it and defend it at an architecture board.

Sessions run 16:30–19:00 in seminar room 1.4.

## My platform: SHP05 Vertex Auto Parts

This fork is my freight-analytics platform for launch customer **SHP05 Vertex Auto Parts**, a just-in-time supplier to car factories: parts go by sea, and by air when a production line is about to stop. Everything runs in my Google Cloud project `cc-suvith-517317` (europe-west3).

| Target | Promised | Measured on my platform | |
|---|---|---|---|
| Freshness | 2 minutes | **2–3 s** behind real time for live shipment status | ✅ |
| Reliability | 65% on time on every ocean lane, 95% on every air lane | ocean lanes 50–61%; air lanes on time on a small sample | ❌ ocean |
| Budget | $150 a month | ≈ €275 a month in production; ≈ €148 after moving ocean events to Pub/Sub | ❌ today; at the limit once ocean moves to Pub/Sub (planned) |

Details: [`docs/metrics.md`](docs/metrics.md) · [`docs/cost-estimate.md`](docs/cost-estimate.md) · decisions in [`docs/adr/`](docs/adr/).

### Hand-in (20 December 2026)

| Part | Where |
|---|---|
| Report, sections 1–5 | [`docs/report.md`](docs/report.md) · [PDF](docs/SHP05-Vertex-project-report.pdf) |
| Architecture today (v1) | [Diagram below](#architecture-as-built) |
| Redesign for 25 shippers (v2) | [`docs/architecture/v2.md`](docs/architecture/v2.md) · [impact of each requirement](docs/redesign/impact.md) |
| Decisions (ADRs 001–010) | [`docs/adr/`](docs/adr/) |
| Cost against the budget | [`docs/cost-estimate.md`](docs/cost-estimate.md) |
| Migration plan | [`docs/redesign/migration-plan.md`](docs/redesign/migration-plan.md) |
| Measured results | [`docs/metrics.md`](docs/metrics.md) |
| Board slides, 18 December | [`docs/board/`](docs/board/SHP05-Vertex-architecture-board-2026-12-18.pptx) |
| AI prompts | [`project/prompts/`](project/prompts/claude-code-sessions.md) |

### What it does for Vertex

- **Ops view, live:** where every shipment is now, and which ocean containers have reported a delay, 2–3 seconds after the event (`freight.live_status`), so the part can be flown in time.
- **Exec view:** on time per lane and carrier reliability per day (`carrier_reliability_*`, sessions 8–9), departures per port (`departures_by_port`), and rates and bookings from the daily files (session 2).
- **The finding so far:** on Vertex's ocean lanes **HRZ was on time on 39 of 39 shipments and ATL on 11%**. Choosing carriers per lane is the cheapest way to raise reliability.

### Architecture, as built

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

Production plan: ocean events move to Pub/Sub ([ADR 003](docs/adr/003-ocean-events-kafka-then-pubsub.md)), tables are rebuilt by replay with the archive kept ([ADR 004](docs/adr/004-rebuild-by-replay-keep-archive.md)), BigQuery stays the serving layer ([ADR 005](docs/adr/005-bigquery-not-databricks.md)), and schema versions are mapped at the parse step ([ADR 006](docs/adr/006-normalise-schema-versions-at-parse.md)).

### Deploy from scratch, in order

Each Terraform folder: copy `terraform.tfvars.example` to `terraform.tfvars` (gitignored), set `project_id`, run `terraform init`, then `terraform plan` and read it before `terraform apply`. Terraform v1.9.8.

1. `sessions/01-cloud-architecture-and-gcp-fundamentals/starter`: the raw bucket `<project>-raw` (the archive).
2. `sessions/02-storing-data-in-the-cloud/starter`: dataset `freight` with rates, bookings and schedules; load the daily files as in session 2.
3. `sessions/04-docker-and-kubernetes-on-gke/starter`: Artifact Registry, the GKE cluster `freight` and its node pool. Build and push the generator: `gcloud builds submit --tag europe-west3-docker.pkg.dev/<project>/freight/generator:v3 event-generator`.
4. `sessions/05-kafka-on-gke/starter`: `./install-strimzi.sh`, then `kubectl apply -f kafka/kafka-cluster.yaml` and `kafka/topic-ocean-events.yaml`; producers from `sessions/08-spark-on-dataproc/starter/kafka/producers.yaml`.
5. `sessions/06-pub-sub-and-app-engine/starter`: Pub/Sub topics and subscriptions, `air_events_raw`; then `gcloud app create --region=europe-west3` (once, permanent) and `gcloud app deploy` from `app/`.
6. `sessions/07-dataflow/starter`: Dataflow service account and bucket, live tables, the `air-events-dataflow` subscription, the Kafka firewall rule. Then `kafka/open-kafka-to-vpc.sh` and `pipeline/run-on-dataflow.sh`.
7. `sessions/08-spark-on-dataproc/starter` (only for rebuilds): Spark service account and bucket, `replay_events`; `run-replay.sh` or `run-batch.sh`.
8. `sessions/10-production-readiness-and-project-lab/starter`: the alert, the dashboard and the budget.

### Switch it off

- Every day: drain the Dataflow job (`gcloud dataflow jobs drain <id> --region europe-west3`), delete any Dataproc cluster, and scale the node pool to zero (`terraform apply -var node_count=0` in step 3's folder). Check with `gcloud dataflow jobs list --status=active`, `gcloud dataproc clusters list` and `gcloud compute instances list`.
- Then only the Kafka disks and the cluster's private endpoint keep billing (≈ €0.33 a day). For good: `terraform destroy` in the reverse order of the list above (the App Engine app can only be stopped, not deleted).

### Not in Terraform, and why

| Created by hand | Why |
|---|---|
| Kafka (Strimzi) and the producers | Kubernetes YAML in the repo, applied with `kubectl`, not Terraform |
| The App Engine app | `gcloud app create` is one-off and permanent; the code deploy is `gcloud app deploy` |
| The Dataflow and Dataproc jobs, the Dataproc cluster | Started by the scripts in sessions 7–8; they run for minutes, not as standing infrastructure |
| The session 1 budget (€50) | Created in the console before Terraform; session 10's budget is in Terraform |
| Databricks Free Edition (session 9) | Outside Google Cloud; the notebook is in [`docs/freight-lakehouse.ipynb`](docs/freight-lakehouse.ipynb) |

**How I'd hear that it stopped being fresh:** the Cloud Monitoring alert *Air events are waiting too long* (Terraform in step 8) emails me when the oldest unread air event in the `air-events-dataflow` subscription is older than **1 minute**, below Vertex's 2-minute target, so I hear before the customer does. The dashboard *Freight platform* shows the backlog, its age and the Dataflow lag. The budget *Freight platform* emails at 50% and 90% of $150, and when the month is forecast to pass it. Tested on 15 Dec 2026: a test event published at 14:17 UTC opened an incident about 12 minutes later (threshold lowered to 3 minutes for the drill); clearing the subscription with `seek` closed it.

**CI:** every push and pull request runs `terraform fmt` and `validate` on every Terraform folder, and the generator's and the session 7 pipeline's tests ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)).

## Start here
1. Read the [course overview](COURSE_OVERVIEW.md)
2. [Set up Google Cloud](setup/gcp.md)
3. [Set up Databricks Free Edition](setup/databricks.md)
4. Fork this repo in session 3: your fork holds your own project, and it's what you hand in.

## Schedule
| # | Date | Session |
|---|---|---|
| 01 | 2026-11-16 | [Cloud architecture and GCP fundamentals](sessions/01-cloud-architecture-and-gcp-fundamentals) |
| 02 | 2026-11-18 | [Storing data in the cloud](sessions/02-storing-data-in-the-cloud) |
| 03 | 2026-11-20 | [Batch, streams and architecture patterns](sessions/03-batch-streams-and-architecture-patterns) |
| 04 | 2026-11-23 | [Docker and Kubernetes on GKE](sessions/04-docker-and-kubernetes-on-gke) |
| 05 | 2026-11-25 | [Kafka on GKE](sessions/05-kafka-on-gke) |
| 06 | 2026-11-30 | [Pub/Sub and App Engine](sessions/06-pub-sub-and-app-engine) |
| 07 | 2026-12-02 | [Dataflow](sessions/07-dataflow) |
| 08 | 2026-12-03 | [Spark on Dataproc](sessions/08-spark-on-dataproc) |
| 09 | 2026-12-04 | [Databricks](sessions/09-databricks) |
| 10 | 2026-12-09 | [Production readiness and project lab](sessions/10-production-readiness-and-project-lab) |
| 11 | 2026-12-10 | [Evolution brief](sessions/11-evolution-brief) |
| 12 | 2026-12-11 | [Redesign lab](sessions/12-redesign-lab) |
| 13 | 2026-12-14 | [AI foundations and project lab](sessions/13-ai-foundations-and-project-lab) |
| 14 | 2026-12-16 | [Architecture board: shippers 1-3](sessions/14-architecture-board-shippers-1-3) |
| 15 | 2026-12-18 | [Architecture board: shippers 4-7](sessions/15-architecture-board-shippers-4-7) |

## Repo layout
- `setup/` — account setup guides
- `sessions/` — one folder per session: slides, workshop, starter code, notes
- `project/` — brief, report template, marking criteria
- `architecture/` — reference architecture
- `event-generator/` — the shipment event generator used from session 2
