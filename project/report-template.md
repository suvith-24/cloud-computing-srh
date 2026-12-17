# Project report (max 4 pages)

The report is due Sunday 20 December. Hand it in through your fork, along with your repo and your prompts folder. [marking.md](marking.md) explains how it's marked.

A few rules:

- **Four pages of text at most.** Diagrams and tables don't count toward the four pages.
- **Use numbers from your own platform**, such as lag, freshness, the bill and row counts. "It's fast" scores lower than "p95 freshness was 40 seconds against a 60-second target".
- **Write in the first person.** It's your platform and your decisions, so write "I chose Pub/Sub because…".
- **Link instead of repeating.** Point to your ADRs, README and Terraform rather than copying them in.

## 1. Architecture and why

Describe what you built for your launch customer, end to end: where events arrive, where they're processed and stored, and where your customer sees them. Then explain why you chose that shape for this customer's targets. Include your architecture diagram.

## 2. Service choices and trade-offs

Pick your three biggest choices, such as Kafka or Pub/Sub, batch or streaming, or a machine size. For each one, say what you picked, what you rejected and why, and link to the ADR.

## 3. What I tried, what failed, what I changed

Describe two or three real problems, such as a cost spike, consumer lag, a failed deploy or bad data. For each one, say what you saw, how you found the cause and what you changed. A problem you handled well scores higher than a platform that never had one.

## 4. Meeting the targets: freshness, reliability, budget

A table works well here. For each of your launch customer's targets, give the target, the number you measured and how you measured it. If you missed a target, say by how much and what you'd change.

## 5. The redesign

Say what you changed in response to the evolution brief, and why, and include your updated diagram. Then cover:

- the cost against your launch customer's budget;
- the migration plan: how you get from today's platform to the new one without losing data;
- the riskiest step, and how you'd roll it back;
- what you changed after the board, and why.
