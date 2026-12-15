# AI assistance: prompts and how I used the output

**Tool:** Claude (Anthropic), in the Claude Code desktop app, used as a tutor and assistant for workshops 2–10 and the project lab.

**How I worked:** I set the rules at the start: no billable step without my approval, no secrets or personal data in the repository, and staged files shown before every push. I made the design decisions and approved each session's costs. Claude explained the concepts, prepared the scripts, and drafted documents from my platform's results, which I review and edit before the hand-in.

**Who ran what.** Everything ran in my own Cloud Shell and Google Cloud project:
- **I ran myself:** every `git commit` and `git push` (with my own fine-grained token), the Session 1 Terraform, the checks before and after sessions (`gcloud dataflow jobs list`, `gcloud compute instances list`, `gcloud compute disks list`), the token clean-up, and the steps needing my accounts: Cloud Shell authorisation, the GitHub token's permissions, and the Databricks sign-up.
- **Claude ran with my approval:** the longer workshop scripts (Terraform applies, Kafka on GKE, the Dataflow and Dataproc jobs, the alert drill), typed into my Cloud Shell through the Claude in Chrome extension. I approved each one first, and Terraform plans were shown before every apply.

## Key prompts

| # | Prompt (summarised) | Output | What I kept, changed or decided |
|---|---|---|---|
| 1 | Act as my instructor for sessions 1–10: explain each step before running it, estimate the cost, and wait for my approval before anything billable | A cost check per session, step-by-step scripts, a study handbook | I approved each session separately and chose the course route (GKE, Dataflow, Dataproc) from session 6, at about €1 of trial credit in total |
| 2 | Follow the official `workshop.md` for each session | Workshop steps run as reviewed scripts | Every apply used a reviewed plan, each session ended with scale-to-zero, and I re-ran the checks myself before leaving |
| 3 | Write the final `SELECT` of `reliability.sql` (session 8) | `LEFT JOIN` with `COUNT(DISTINCT …)`, tested locally first | Kept: it gave identical results on Spark and BigQuery despite 66 duplicates |
| 4 | Explain why the batch and replay tables differ | Analysis of the raw archive: the partner feed's schema v2 | I made this the central lesson of the project (ADR 006) |
| 5 | Complete the silver TODOs (session 9) | Filters plus a mapping of v2 fields back to v1 | I chose to keep the v2 events instead of dropping them, which made the gold table the only complete one |
| 6 | Estimate a production month against the budget (session 10) | Unit rates taken from my own Billing Reports | I used it to decide on Pub/Sub for ocean events in production (ADR 003) |
| 7 | Draft the project-lab documents from my measurements | Drafts of `metrics.md`, the README sections, ADRs 003–006 and report sections 1–4 | I review them and rewrite the wording in my own words before the hand-in; the decisions and recommendations are mine |

## Where I corrected the assistant

- A script arrived with Windows line endings and failed in Cloud Shell; I now check scripts before running them.
- An assumption that the empty GKE cluster cost nothing was wrong: the bill showed its private endpoint at about €0.009 an hour. I treat the bill, not an estimate, as the source of truth.
- A cost lookup timed out on Google's price catalogue; the estimate uses my own bill's rates instead.
