# AI assistance: prompts and how I used them, Vertex Auto Parts (SHP05)

**Student:** Suvith
**Module:** Cloud Computing and Data Architectures, SRH Hamburg, December 2026

I used two AI tools: **Claude** (Anthropic, in the Claude Code desktop app) and **ChatGPT** (OpenAI). The prompts below are summarised, not copied word for word, and routine commands are left out. The ChatGPT prompts are written from memory, because that chat history is on my other laptop.

## How I worked

- **My rules from the start:** no paid step without my approval, no secrets or personal data in the repository, and the staged files shown before every push.
- **I decided:** the design choices, every paid step, and what went into the hand-in.
- **I ran:** every `git commit` and `git push` (with my own fine-grained token), the Session 1 Terraform, some checks before and after sessions (`gcloud dataflow jobs list`, `gcloud compute instances list`, `gcloud compute disks list`), the token clean-up, and every step that needed my accounts (Cloud Shell authorisation, the GitHub token, the Databricks sign-up).
- **Claude ran, with my approval:** the longer workshop scripts (Terraform applies, Kafka on GKE, the Dataflow and Dataproc jobs, the alert drill), typed into my Cloud Shell through the Claude in Chrome extension. I approved each one first, and saw every Terraform plan before it was applied.
- **Claude wrote** most of the scripts and the first drafts of my documents and slides. **ChatGPT** explained concepts and reviewed my design and documentation.

## A. Claude: building the platform (sessions 1–10)

### 1. Working rules
**Prompt:** Act as my instructor for sessions 1–10. Explain each step before running it, estimate the cost, and wait for my approval before anything billable.

**What I did with it:** I approved each session separately and chose the course route (GKE, Dataflow, Dataproc) from session 6. The whole course used about €1 of trial credit.

### 2. Following the workshops
**Prompt:** Follow the official `workshop.md` for each session.

**What I did with it:** every apply used a plan I had seen, and each session ended by scaling to zero and checking that nothing was still running.

### 3. The reliability query (session 8)
**Prompt:** Write the final `SELECT` of `reliability.sql`.

**What I did with it:** I kept the `LEFT JOIN` with `COUNT(DISTINCT …)`. It gave the same results on Spark and BigQuery, even with 66 duplicate messages.

### 4. Why two reports disagreed (session 8)
**Prompt:** Explain why the batch and replay tables differ.

**What I did with it:** the raw archive showed that a partner had renamed two fields (schema v2), and 1,111 messages were dropped. I made this the main lesson of my project ([ADR 006](../../docs/adr/006-normalise-schema-versions-at-parse.md)).

### 5. Repairing the data in Databricks (session 9)
**Prompt:** Complete the silver-layer TODOs.

**What I did with it:** I chose to map the new field names back to the old ones instead of dropping those messages. That made the gold table the only complete one.

### 6. Cost of a production month (session 10)
**Prompt:** Estimate a production month against the $150 budget.

**What I did with it:** the estimate used prices from my own bill. It showed that Kafka costs about €127 a month, so I decided to move ocean updates to Pub/Sub ([ADR 003](../../docs/adr/003-ocean-events-kafka-then-pubsub.md)).

### 7. Project-lab documents
**Prompt:** Draft the project-lab documents from my measurements.

**What I did with it:** I got first drafts of `metrics.md`, the README sections and ADRs 003–006, based on decisions I had made.

## B. Claude: redesign, board and report (session 11 onwards)

### 8. The redesign for 25 customers
**Prompt:** Help me with the session 11 redesign.

**What I did with it:** Claude asked me four design questions with options. I chose shared tables, removing Kafka, an API later and a daily query for the at-risk list. Claude then drafted the impact table, the v2 diagram, ADR 007, the cost estimate and the migration plan, and later ADRs 008–010.

### 9. The board presentation
**Prompt:** Prepare my board presentation, a script and likely questions.

**What I did with it:** I practised with the questions, presented, and answered the board's questions myself.

### 10. The report
**Prompt:** Help me write the report.

**What I did with it:** Claude asked me questions for each section, and I answered them in my own words. Claude then corrected facts and English, added some sentences, and put the sections together. After the board, I decided to add a monthly allowance for each customer.

## C. ChatGPT: understanding and reviewing

| # | Prompt (from memory) | How I used the answer |
|---|---|---|
| 1 | Explain how Terraform and the GCP resources in my project work together | To understand my Terraform configuration and how it is deployed |
| 2 | Explain the difference between Pub/Sub and Kafka for shipment events | When I reviewed my messaging design |
| 3 | Explain how Dataflow processes streaming messages and updates BigQuery | To understand my live pipeline, windows and delays |
| 4 | Review my architecture for bottlenecks and single points of failure | I compared its suggestions with what I had built and with the course requirements |
| 5 | Explain why duplicate and missing events affect reliability reports | To understand deduplication, event IDs and replay in my reliability analysis |
| 6 | Explain batch versus stream processing in my project | To understand my replay and reporting pipeline |
| 7 | Explain which resources drive my monthly cost | I compared the answer with my real Google Cloud bill |
| 8 | Review my design for 25 customers for scaling problems | As extra input on sharing, isolation and operations |
| 9 | Help me explain my trade-offs in simple language | To prepare for the board |
| 10 | Review my documentation for clarity and English | I made the corrections I agreed with |

## D. Mistakes that were found and corrected

- A script arrived with Windows line endings and failed in Cloud Shell, so it had to be fixed and run again.
- Claude assumed that the empty GKE cluster cost nothing. My bill showed its private endpoint at about €0.009 an hour, so I treat the bill as the source of truth, not an estimate.
- A cost lookup on Google's price catalogue timed out, so the estimate uses the prices from my own bill instead.
- The redesign first said that managed services survive a zone outage by design. Google's documentation showed that Dataflow does not by default, so ADR 008 and the diagram were corrected.
- The README diagram showed the replay reading the archive. It actually reads Kafka; only the Spark job reads the archive.
