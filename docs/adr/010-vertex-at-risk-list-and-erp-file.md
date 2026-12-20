# ADR 010: Vertex's at-risk list and nightly ERP file as scheduled jobs

## Status
Accepted (design, not built)

Date: 2026-12-20

## Context
Shipper: **SHP05 Vertex Auto Parts**. The evolution brief adds two requirements:
1. **Every day, a list of ocean shipments at risk of arriving late**, each with the air lanes that could replace it.
2. **Every night, a file of every open shipment's status** for Vertex's ERP system, delivered by SFTP. Vertex gives a month's notice if the format changes.

Evidence from my platform:
- The **carrier** says much more about delays than the lane. In session 9, a model using only the lane reached 54% accuracy, no better than always guessing "on time" (56%). Adding the carrier raised it to 72%.
- On Vertex's ocean shipments, HRZ was on time 39 of 39 times and ATL 4 of 37 ([metrics](../metrics.md)).
- Both requirements are **daily**, so they don't need the streaming path.

## Options considered
1. **A scheduled BigQuery query and a Cloud Run job:** uses tables that already exist; runs for seconds a day.
2. **A machine-learning model for the list:** could rank shipments better, but my model had only 935 synthetic shipments to learn from and be tested on, which is too few to trust with a factory's decision.
3. **Compute both in the streaming Dataflow job:** fresher than needed, and it adds work to the part that must not fail.

## Decision
We chose **option 1**:
- **At-risk list, every morning:** open ocean shipments that have reported a delay, or whose carrier is under 65% on time on that lane (or overall, if the lane has too few shipments). Each is joined to air lanes that reach the same region, with their on-time rate, through a small table that maps ports to airports.
- **ERP file, every night:** Cloud Scheduler starts a Cloud Run job. It reads Vertex's own view ([ADR 007](007-multi-tenancy-shared-tables.md)), writes the file in the agreed format version, and uploads it by SFTP under a temporary name, then renames it, so Vertex never reads half a file. The SFTP login is in Secret Manager.
- A failed job or a missing file alerts whoever is on call.

## Consequences
- **Cost:** under €1 a month, because both run for seconds. If Vertex's SFTP server only accepts a fixed IP address, that adds a networking cost not in my estimate.
- **Freshness:** daily, as the brief asks. The live ops view stays 2–3 s behind.
- **Complexity:** the port-to-airport table must be maintained, and old and new file formats run side by side during Vertex's month of notice.
- **What gets harder:** the rules are simple, so some listed shipments will still arrive on time. I'd compare each list with what really happened, and consider a model once there is enough real data. A container at sea can't be moved to a plane: the list tells Vertex when to send **replacement parts** by air.
