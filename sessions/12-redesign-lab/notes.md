# Session 12 notes

## Planned
- What changes: the new deadline, and the board as a proposal.
- A mock architecture board: Shyam presents a redesign for Harbour Coffee, a made-up shipper, as if at the board.
- What the board looks for, and the questions to expect.
- Redesign lab.

## What we covered

### What changes
- **The hand-in moves to Sunday 20 December.** Hand in your fork by then: code, README, report, redesign and prompts.
- **The board comes first, as a proposal.** Present your redesign at the board as a proposal, not a finished piece. Take the questions and feedback, and use them to finish your report. It gives you more time, and the board should feel lighter.
- **The board is on Wednesday 16 and Friday 18 December:** shippers 1 to 3 on Wednesday, 4 to 7 on Friday.
- **Monday 14 December:** the class chose an hour on AI, then project lab.

### The mock board: Harbour Coffee
The slides are in [slides/](slides/). They show the level expected, and a bit more than you need.

- **Today:** 1,800 containers, 6 carriers, about 64 events a second. Targets: under 5 minutes behind, no events lost, $400 a month. Achieved: 70 seconds, no events lost in 30 days, about $280.
- **The stack:** a Cloud Run gateway, Pub/Sub, a raw archive in Cloud Storage partitioned by carrier and date, dead letters, one Dataflow worker (the biggest cost), BigQuery and a Looker dashboard. Terraform and GitHub Actions, an alert when lag is over 3 minutes, and budget alerts. Kafka was ruled out at about $250 a month before it carries an event.
- **Eight changes:** 10× the containers, a v2 carrier format, EU-only data, late events up to 24 hours, a CO2 report, delay prediction, ETAs every 15 minutes into the customer's system, and a live vessel map within 10 seconds. The budget rises to $1,000.
- **Now:** scale, the v2 format, EU only, late events and ETA updates. **Later:** the CO2 report, in month 3. **Push back:** the 10-second map needs Firestore and breaks the budget, so offer 60 seconds or ask the customer to pay. **Not doing:** delay prediction (too little data yet), Kafka, a second region.
- **Assumptions:** the same team of two data engineers, the same tools, gradual growth, only the biggest carriers move to v2, and the customer's system takes HTTPS.
- **What changes in the architecture:** Dataflow autoscales and writes with the BigQuery Storage Write API; a new summary table (raw, silver, gold) means queries stop scanning every raw event; a Cloud Run job every 15 minutes pushes ETAs; the EU region is enforced. About $940 a month, and the cost per container goes down.
- **Three big decisions:** autoscaling Dataflow, not one big worker that runs all night (one worker struggled past about 400 events a second); a scheduled job for ETAs, not a stream (cheaper, and a stall in the stream can't corrupt it); Dataflow accepting events up to 24 hours late, not clean-up jobs afterwards that leave ETAs wrong.
- **Three risks:** moving to the new table loses or doubles events (run both side by side, compare them, and point the view back to roll back); a wrong ETA reaches the customer (pause the scheduler and debug); a deploy breaks the pipeline (tests with v1 and v2 carrier samples in CI, every image tested before it's pushed, revert a bad one).

### What the board looks for
- Slides are prompts: talk around them, don't read them.
- Show only the biggest risks: the most likely and the highest-impact ones. Shyam had about 15 and showed 3. Think about the error paths: what can go wrong as data moves through your system.
- Most questions will be about your risks and what you considered and rejected. Before and after diagrams matter too.
- If you chose Kafka, expect "why not Pub/Sub?", and the other way round.
- You don't need a cost breakdown like the mock board's. A total is fine.
- There's no right answer. What counts is your reasoning: what you thought about, and why you chose what you did. It's not meant to be hell.
- Use the free tier. It's fine with one customer, and real companies do it.

## Questions from the room
- **The launch budgets are too low: Pub/Sub and BigQuery alone go over $50.** Agreed, that was unfair. The launch budgets are now $40 to $200 a month, and the redesign's average per shipper is half your launch budget. See [project/shippers.md](../../project/shippers.md) and the [evolution brief](../11-evolution-brief/brief.md).
- **BigQuery comes out at almost zero in my estimate.** That's right at small volumes: BigQuery's free tier covers the first 10 GB of storage and the first 1 TB of queries each month.
