# Cloud Computing and Data Architectures — SRH Hamburg, Winter 2026

Over five weeks you build a freight-analytics data platform on Google Cloud, layer by layer, then redesign it and defend it at an architecture board.

Sessions run 16:30–19:00 in seminar room 1.4.

## My platform: SHP05 Vertex Auto Parts

This fork is my platform for launch customer **SHP05 Vertex Auto Parts** (ocean and air; freshness target 2 minutes; budget $150 a month). What I built in each session is in [`docs/`](docs/), with the cost picture in [`docs/cost-estimate.md`](docs/cost-estimate.md).

**How I'd hear that it stopped being fresh:** the Cloud Monitoring alert *Air events are waiting too long* (Terraform in [`sessions/10-production-readiness-and-project-lab/starter`](sessions/10-production-readiness-and-project-lab/starter)) emails me when the oldest unread air event in the `air-events-dataflow` subscription is older than **1 minute**, below Vertex's 2-minute target, so I hear before the customer does. The dashboard *Freight platform* shows the backlog, its age and the Dataflow lag. The budget *Freight platform* emails at 50% and 90% of $150, and when the month is forecast to pass it. Tested on 15 Dec 2026: a test event published at 14:17 UTC opened an incident about 12 minutes later (threshold lowered to 3 minutes for the drill); clearing the subscription with `seek` closed it.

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
