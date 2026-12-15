# ADR 005: BigQuery serves the data, not a Databricks lakehouse

## Status
Accepted

Date: 2026-12-15

## Context
Shipper: **SHP05 Vertex Auto Parts**, budget $150 a month, ops view 2 minutes fresh, exec view on carrier reliability. In session 9 I loaded the same archive into Databricks Free Edition as bronze, silver and gold Delta tables, used time travel, and trained a first delay model with MLflow ([`week-3.md`](../week-3.md)). The gold table was the only complete one, because silver mapped schema v2 back to v1. The live tables already land in BigQuery seconds after the event.

## Options considered
1. **BigQuery as the serving layer:** live tables from Dataflow, views for ops and exec, a dashboard; serverless and inside the free tier at Vertex's volume.
2. **A Databricks lakehouse:** Delta tables (bronze/silver/gold), notebooks and MLflow in one place, data exported or streamed from Google Cloud.
3. **Both:** BigQuery for serving, Databricks for data science.

## Decision
We chose **BigQuery (option 1)**, and apply the lakehouse lesson inside it: one cleaning step (the pipeline's `parse_event` plus a BigQuery view) normalises schema versions, and the raw archive plays the bronze role.

## Consequences
- **Cost:** BigQuery stays ≈ €0 at this volume (13 MiB of streaming inserts so far). A paid Databricks workspace and the data movement would be a new line in a budget that is already over.
- **Freshness:** BigQuery shows events within seconds; a lakehouse fed by exports would be hours behind unless streamed.
- **Complexity:** one platform to secure and run. No export step; in session 9 it was manual.
- **What gets harder:** BigQuery's own time travel only reaches back 7 days, while Delta keeps every version until it is vacuumed, and model training needs BigQuery ML or Vertex AI instead of MLflow notebooks. Revisit when there are data scientists training models across many shippers' data.
