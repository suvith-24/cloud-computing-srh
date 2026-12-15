# ADR 006: Normalise event schema versions at the parse step

## Status
Accepted

Date: 2026-12-15

## Context
Shipper: **SHP05 Vertex Auto Parts**, reliability measured per lane and per carrier. On 14 Dec the partner feed switched to **schema v2**: `carrier` became `carrier_code` and `event_time` became `occurred_at`. My pipeline's `parse_event` requires `event_time`, so it **dropped all 1,111 v2 messages without an error**; Spark put them under carrier NULL. About a third of 14 Dec's arrivals were missing from every carrier's numbers ([`lambda-vs-kappa.md`](../lambda-vs-kappa.md)). The session 9 silver table, which mapped v2 back, was the only correct one.

## Options considered
1. **Drop what doesn't match** (what the pipeline did): simple, but silent data loss.
2. **Map known versions to one shape at the parse step:** `COALESCE(event_time, occurred_at)`, `COALESCE(carrier, carrier_code)`, keyed on `schema_version`.
3. **A schema registry with versioned schemas:** producers must register changes; strongest, but more to run.

## Decision
We chose **option 2**, plus a **dead-letter path and a metric** for anything that still fails to parse, so a new version shows up as an alert instead of a gap.

## Consequences
- **Cost:** none: a few lines in `parse_event` and one alert condition (cents a month).
- **Freshness:** unchanged.
- **Complexity:** each new schema version is one mapping and one test; the tests run in CI on every pull request.
- **Not built yet:** the mapping exists in the session 9 silver SQL; `parse_event` and the dead-letter alert still have to be changed, with a test for a v2 message.
- **What gets harder:** the mapping lives in code that must know every producer's versions. With many shippers and feeds (the evolution brief), a schema registry (option 3) becomes worth it.
