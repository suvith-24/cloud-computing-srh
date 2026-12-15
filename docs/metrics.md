# Metrics: SHP05 Vertex Auto Parts

Launch customer: **SHP05 Vertex Auto Parts**. It supplies car factories that run just in time: parts go by sea, and by air when a production line is about to stop.

| Target | Value |
|---|---|
| Freshness | 2 minutes |
| Reliability | 65% on time on every ocean lane, 95% on every air lane |
| Budget | $150 per month |

## Latest results from the live platform (December 2026)

Measured on my own platform in `cc-suvith-517317`, against Vertex's three targets. Status on 15 December 2026.

| Target | Promised | Measured | Met? |
|---|---|---|---|
| **Freshness** | 2 minutes | **2–3 seconds** behind real time in `freight.live_events` (session 7, Dataflow system latency 3–7 s). The windowed `departures_by_port` trails by about 15 minutes, because it waits for the watermark | ✅ for the ops view |
| **Reliability** | 65% on every ocean lane, 95% on every air lane | **0 of 4 ocean lanes** reach 65% (50–61%); the 3 air lanes are on time, on 1–2 shipments each | ❌ ocean |
| **Budget** | $150 a month | Spent so far €6.28 before credits; a production month ≈ **€275** ([`cost-estimate.md`](cost-estimate.md)) | ❌ ≈ 80% over |

### Reliability per lane, live events

Source: the platform's raw archive in `gs://cc-suvith-517317-raw/events/` (written by the session 7 pipeline): 7,896 messages, **7,830 unique events** after removing 66 duplicates and mapping the partner feed's schema v2 back to v1 (as in my session 9 silver table), event time 13 Dec 01:21 to 14 Dec 08:28 UTC. One row per shipment that **arrived**. *On time* here means the shipment never reported a `DELAYED` event, the same definition as the carrier reliability table in sessions 8 and 9. (Session 3's batch data below used "at most 24 hours late" instead, from planned arrival dates the live events don't carry.)

| Mode | Lane (SHP05 contract) | Arrived | Reported a delay | On time | Target | Meets target? |
|---|---|---|---|---|---|---|
| Ocean | SGSIN → BEANR | 18 | 7 | 61.1% | 65% | ❌ No |
| Ocean | NLRTM → USHOU | 18 | 8 | 55.6% | 65% | ❌ No |
| Ocean | CNSHA → ITGOA | 14 | 7 | 50.0% | 65% | ❌ No |
| Ocean | CNNGB → DEHAM | 18 | 9 | 50.0% | 65% | ❌ No |
| Air | DXB → FRA | 1 | 0 | 100% | 95% | ✅ (1 shipment) |
| Air | ICN → FRA | 2 | 0 | 100% | 95% | ✅ (2 shipments) |
| Air | HKG → AMS | 2 | 0 | 100% | 95% | ✅ (2 shipments) |

- **The ocean target is missed on every contracted lane.** CNSHA → ITGOA, which met it in October (71.4%), is now at 50%.
- **Air looks fine, but the sample is far too small to prove 95%**: 5 arrived shipments on Vertex's lanes. One late flight would put a lane at 50%. In October (93 shipments) DXB → FRA was at 93.3%, just under the target.
- The generator also sends SHP05 shipments on lanes outside the contract (for example CNSHA → NLRTM at 33.3%, KRPUS → USLGB at 81.2%). They are left out above.

### Carriers on Vertex's ocean shipments, live events

| Carrier | Arrived | On time |
|---|---|---|
| HRZ | 39 | **100%** |
| NWL | 23 | 78.3% |
| KST | 31 | 67.7% |
| ORS | 22 | 50.0% |
| BLC | 32 | 37.5% |
| ATL | 37 | **10.8%** |

The pattern from October holds on the live stream: **HRZ was never late, ATL almost always was.** For Vertex that is the cheapest lever on reliability: book the contracted lanes with HRZ, NWL and KST, and avoid ATL. The platform's job is to show this every day, and to flag a delayed container while there's still time to fly the part. 21 ocean shipments across all shippers (5 of them Vertex's) were still at sea with a delay already reported when the stream stopped: those are the ones the ops view exists for.

### How I'd hear that it stops being fresh

The Cloud Monitoring alert *Air events are waiting too long* emails me when the oldest unread air event is older than **1 minute**, half of Vertex's target (tested on 15 Dec: it fired about 12 minutes after a test event with the threshold at 3 minutes). The budget *Freight platform* emails at 50% and 90% of $150.

## Delay per lane, October 2026 (session 3, batch data)

Source: `sessions/03-batch-streams-and-architecture-patterns/starter/delay_per_lane.sql` with `shipper_id = 'SHP05'`, run in BigQuery on 2026-12-11 against the `freight` dataset from Session 2. "On time" means arriving no more than 24 hours after the planned arrival. Bookings whose sailing departs after October have no schedule yet and drop out of the join (22 of 190 bookings).

| Mode | Lane | Trade lane | Shipments | Avg delay (h) | On time | Target | Meets target? |
|---|---|---|---|---|---|---|---|
| Ocean | SGSIN → BEANR | Asia-North Europe | 18 | 62.3 | 44.4% | 65% | ❌ No |
| Ocean | NLRTM → USHOU | Transatlantic | 18 | 48.7 | 50.0% | 65% | ❌ No |
| Ocean | CNNGB → DEHAM | Asia-North Europe | 25 | 44.6 | 60.0% | 65% | ❌ No |
| Ocean | CNSHA → ITGOA | Asia-Mediterranean | 14 | 25.3 | 71.4% | 65% | ✅ Yes |
| Air | DXB → FRA | Middle East-Europe | 30 | 1.8 | 93.3% | 95% | ❌ No |
| Air | HKG → AMS | Asia-Europe | 31 | 3.3 | 96.8% | 95% | ✅ Yes |
| Air | ICN → FRA | Asia-Europe | 32 | 1.0 | 100.0% | 95% | ✅ Yes |

**Result: 4 of 7 lanes miss the target.** Three of the four ocean lanes miss 65%, and one air lane (DXB → FRA) misses 95% by 1.7 points. The contract says *every* lane, so Vertex's reliability target is not met.

## Which carriers serve the lanes that miss

Ocean shipments with a known arrival, on time / shipments:

| Lane | ATL | BLC | HRZ | KST | NWL | ORS |
|---|---|---|---|---|---|---|
| SGSIN → BEANR (44.4%) | 0/2 | 1/3 | 1/1 | 1/4 | 4/4 | 1/4 |
| NLRTM → USHOU (50.0%) | 0/1 | 1/3 | 4/4 | 0/2 | 3/3 | 1/5 |
| CNNGB → DEHAM (60.0%) | 0/3 | 6/6 | 2/2 | 2/4 | 2/6 | 3/4 |
| CNSHA → ITGOA (71.4%, meets) | 4/5 | – | – | 2/4 | 0/1 | 4/4 |
| **All ocean lanes** | **4/11** | **8/12** | **7/7** | **5/14** | **9/14** | **9/17** |

- **HRZ** was on time on every lane it sailed (7/7). **ATL** was late on every shipment outside the Mediterranean (0/6).
- The best carrier differs by lane: BLC on CNNGB → DEHAM (6/6), NWL on SGSIN → BEANR (4/4), HRZ on NLRTM → USHOU (4/4). A per-lane carrier choice would beat a single preferred carrier.
- The samples are small (1–6 shipments per carrier per lane, one month), so these are signals to watch, not verdicts.

**What this means for the platform:** Vertex cannot wait for a monthly report to learn that a container is late; by then the production line has stopped. It needs to see a delay while there is still time to book the part by air. That is the evidence behind ADR 001.
