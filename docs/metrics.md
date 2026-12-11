# Metrics: SHP05 Vertex Auto Parts

Launch customer: **SHP05 Vertex Auto Parts**. It supplies car factories that run just in time: parts go by sea, and by air when a production line is about to stop.

| Target | Value |
|---|---|
| Freshness | 2 minutes |
| Reliability | 65% on time on every ocean lane, 95% on every air lane |
| Budget | $150 per month |

## Delay per lane, October 2026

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
