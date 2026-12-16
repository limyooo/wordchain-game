# WordChain — Project Plan and Architecture

Nov 29, 2026 · @Linyao Han · Final version: plan, user stories and architecture as built

## Overview

WordChain is an AI-powered English word chain game for the classroom, running serverless on AWS with all infrastructure in Terraform and automatic deployment from GitHub Actions. Each word must start with the last letter of the previous one (apple → egg → goat), be a real English word, and not repeat. Code checks every rule against a 370K-word dictionary; Claude only picks the AI's next word, and its words go through the same checks.

It has three modes: **Solo** (you against the AI), **Race** (the class joins a room and everyone plays their own chain against the AI; the leaderboard shows who lasts longest) and **Relay** (the class takes turns on one shared chain; one wrong word or a timeout and you are out, last player standing wins).

**Live:** https://o0xmdjyec9.execute-api.us-east-2.amazonaws.com · **Code:** https://github.com/limyooo/wordchain-game

Real-world value: word chain is a common warm-up in ESL classrooms, but it normally needs a teacher to referee spelling and repeats. WordChain referees automatically, works on students' phones, and lets one student practise alone with the AI. Anyone who reads English can play, so classmates could test it during the semester. The engineering goal: a cheap, observable, reproducible cloud service that deploys itself on every push.

Starting point: a FastAPI session-management skeleton and chat page built while following a course for an earlier Chinese riddle game. The topic changed to English word chain because the instructor and classmates could not play a Chinese game, and because word chain rules can be checked by code and tested.

Language: Python 3.12 (FastAPI) for the backend, vanilla JavaScript for the frontend, HCL for Terraform.

## Epic

**As an English teacher, I need an always-available word chain game that referees itself and works for a whole class on their phones, so my students can build vocabulary through play, alone or together, without installing anything.**

At the start, the game ran only on a laptop, lost every session on restart, kept the API key in a local file, and every player saw everyone's history. The epic is done when the game is reachable at a public HTTPS URL, games survive restarts, a class can play together in one room, secrets never appear in code or Terraform state, I am alerted to errors and runaway cost, and every push to `main` is tested and deployed automatically. **Status: done**, with the Stretch stories below left as next steps.

## User stories

21 stories: 4 PoC, 12 MVP, 5 Stretch; 17 are done. Each story is an issue on the GitHub Projects board, with its phase as a label and its acceptance criteria as a checklist. Two things changed from the first plan: the riddle stories were replaced when the topic became WordChain, and the frontend is served by Lambda instead of S3 + CloudFront (one deploy, no cache invalidation; see the tradeoffs).

| ID | Phase | Status | User story | Acceptance criteria |
| --- | --- | --- | --- | --- |
| US-1 | PoC | Done | As a player, I need to play a word chain against an AI so I can practise vocabulary on my own. | Claude answers with a word; first letter, dictionary, length and repeats are checked for both sides. |
| US-2 | PoC | Done | As a player, I need to open the game at a public URL so I can play without installing anything. | The API Gateway HTTPS URL serves the page and the API. |
| US-3 | PoC | Done | As a developer, I need all infrastructure in Terraform so I can rebuild the stack with one command. | Every resource comes from `terraform apply`, except the state bucket that Terraform cannot create for itself. |
| US-4 | PoC | Done | As a developer, I need the API key in Secrets Manager so it never appears in the repo, config or Terraform state. | Lambda reads it at startup through IAM; the value is set separately with `put-secret-value`. |
| US-5 | MVP | Done | As a player, I need my games saved so I can come back after a restart. | Games in DynamoDB survive a forced Lambda restart; 30-day TTL cleanup. |
| US-6 | MVP | Done | As a player, I need timed turns and my own difficulty so the game is challenging. | The server enforces the timer; rounds 3–50 and seconds 5–60; countdown ring. |
| US-7 | MVP | Done | As a player, I need to see only my own games so others cannot read or delete them. | Random per-browser player ID; other players' games return 404; random game IDs. |
| US-8 | MVP | Done | As a teacher, I need a room code, a lobby and Start/End so the class starts together. | 4-letter code without look-alike characters; host-only Start and End. |
| US-9 | MVP | Done | As a student, I need to join with a code and nickname, even late, so I do not miss the game. | One game per player per room; late joiners are marked Late. |
| US-10 | MVP | Done | As a teacher, I need a live leaderboard on the projector so the class sees who is winning. | Board page refreshes every 3 s; final results appear in the game after End. |
| US-11 | MVP | Done | As a student, I need the game to work on my phone so I can play in class. | Drawer menu; the keyboard never hides the header or the latest word; 16 px inputs. |
| US-12 | MVP | Done | As a developer, I need automated tests so I know a change did not break the rules. | 26 pytest tests with a fake AI and a temp folder per test. |
| US-13 | MVP | Done | As a developer, I need every push to `main` tested and deployed so I never deploy by hand. | GitHub Actions: tests, Terraform checks, OIDC deploy, smoke test. |
| US-14 | MVP | Done | As a developer, I need remote Terraform state with locking so my laptop and CI share one state. | S3 backend with versioning and native locking; migration shows No changes. |
| US-15 | MVP | Done | As an operator, I need alarms on errors and latency so I hear about problems before players do. | SNS email on Lambda errors, API 5xx, p95 over 10 s and throttles; tested ALARM and OK emails. |
| US-16 | MVP | Done | As an operator, I need cost guardrails so API spend cannot run away. | API Gateway throttling (10/s, burst 20); $5 monthly budget alerts; Claude token usage logged. |
| US-17 | Stretch | Done | As a class, we need a relay mode on one shared chain so we compete directly. | Turn order, elimination on a wrong word or timeout, late join, optimistic locking. |
| US-18 | Stretch | Not started | As a player, I need an account so my history follows me across devices. | Cognito sign-in; games keyed by user. |
| US-19 | Stretch | Not started | As a learner, I need hints and definitions of new words so I learn from each game. | Hint on request; word list after each game. |
| US-20 | Stretch | Not started | As a player, I need instant updates in relay so turns feel live. | API Gateway WebSocket instead of 1 s polling. |
| US-21 | Stretch | Not started | As a developer, I need a least-privilege deploy role so a CI compromise has a small blast radius. | A scoped policy replaces AdministratorAccess on the deploy role. |

## OKRs

The plan set three objectives; a fourth (classroom play) was added once the core was done. Results are what was actually measured or verified.

| Objective | Key result | Result | Met? |
| --- | --- | --- | --- |
| Ship a playable game anyone can reach | Public HTTPS URL serves a full round | Live since the PoC deploy on Nov 25 | Met |
|  | Games survive a redeploy | Forced a Lambda restart; history and games were still there | Met |
|  | p95 chat latency under 3 s | Not formally load-tested. Logs show Claude calls around 0.6 s and warm requests at 1–5 ms; the first request after idle has a \~6 s cold start | Partly |
| Make the infrastructure reproducible and safe | All AWS resources from Terraform | Everything except the S3 state bucket, which Terraform cannot create for its own state | Met |
|  | Zero secrets in the repo | GitHub push protection blocked one push with the API key in `.idea/`; fixed before it was published | Met |
|  | Fresh deploy under 15 minutes | CI deploys in 1–3 minutes; a rebuild from an empty account was not timed | Partly |
| Run it cheaply and observably | Monthly cost under $10 | $5 budget set; no budget alert so far | Met |
|  | Alarms fire within 5 minutes | A forced alarm emailed ALARM, then OK, within 1–2 minutes | Met |
|  | Every merge to `main` deploys automatically | GitHub Actions tests and deploys every push | Met |
| Let a whole class play together | Rooms with a code, lobby and leaderboard | Race and Relay rooms, late join, projector board, phone layout | Met |

## Architecture

Everything is serverless and pay-per-request, because classroom traffic comes in bursts with long idle gaps.

```mermaid
flowchart LR
    B[Browser / phone] -->|HTTPS| G[API Gateway<br/>HTTP API + throttling]
    G --> L[Lambda<br/>FastAPI via Mangum]
    L -->|next word| C[Claude API]
    L --> D1[(DynamoDB<br/>wordchain-sessions)]
    L --> D2[(DynamoDB<br/>wordchain-rooms)]
    L -. API key at startup .-> S[Secrets Manager]
    L -. logs and metrics .-> W[CloudWatch]
    W -->|alarms| N[SNS email]
    GH[GitHub Actions] -->|OIDC, 1-hour role| TF[Terraform apply]
    TF -. state .-> S3[(S3 state bucket)]
```

| Component | Role |
| --- | --- |
| API Gateway (HTTP API) | Public URL; `$default` route sends every path to FastAPI; throttles at 10 req/s, burst 20, before anything reaches Lambda or Claude |
| Lambda (Python 3.12, 512 MB) | Runs FastAPI through Mangum and serves the frontend; runs only when a request arrives |
| DynamoDB `wordchain-sessions` | Solo and Race games; a player index for “my games” and a sparse room index for the leaderboard; 30-day TTL |
| DynamoDB `wordchain-rooms` | Rooms, and each Relay game's full state with a version number; 1-day TTL |
| Secrets Manager | The Claude API key; Terraform creates the secret but never sees its value |
| CloudWatch + SNS | Structured logs (requests, game events, Claude latency and tokens) and four alarms emailed through SNS |
| AWS Budgets | $5 a month; alerts at 80% actual and 100% forecast |
| GitHub Actions + OIDC | Tests, Terraform checks and deploy on every push to `main`, with a 1-hour role only this repository's `main` branch can assume |
| S3 state bucket | Shared Terraform state with versioning and native locking |

**IAM, least privilege**: the Lambda role can only write logs, read one secret, and run `GetItem`, `PutItem`, `DeleteItem` and `Query` on the two tables. The deploy role is the exception (AdministratorAccess, limited to this repo's `main` branch) and is listed as a next step.

**Relay consistency**: a relay is one DynamoDB item with a version number. Every write is a conditional put on the version (optimistic locking), so two players submitting at once cannot overwrite each other. Timeouts are processed lazily on the next request, and each next deadline is the previous deadline plus the turn length, so disconnected players time out one by one in order.

## Alternatives and tradeoffs

The deciding factor was the traffic shape: classroom bursts with long idle gaps, so pay-per-request services beat always-on ones. The table shows the final decisions, including two that changed during the project.

| Decision | Chosen | Alternative | Why chosen | What we give up |
| --- | --- | --- | --- | --- |
| Compute | Lambda (FastAPI via Mangum) | ECS Fargate behind an ALB | Pays only per request; no idle cost (an ALB alone is about $16/month) | \~6 s cold start after idle; no long-running processes |
| API front door | API Gateway HTTP API | REST API; Lambda function URL | Cheaper than REST API, built-in throttling | No usage plans or request validation |
| Storage | DynamoDB on-demand | RDS PostgreSQL | Serverless, no VPC or password, near-zero idle cost | Queries must be designed up front as keys and indexes |
| Frontend hosting | Served by FastAPI on Lambda (changed) | S3 + CloudFront (planned) | One package, one deploy, no cache invalidation | Static files go through Lambda; version query strings handle browser caching |
| Rule checking | Code + dictionary | Ask the AI to judge | Deterministic, instant, free, testable; also catches AI mistakes | Dictionary includes some obscure words |
| Turn timer | Enforced by the server | Browser only | Cannot be bypassed by editing the page | Needs a 2 s grace for network delay |
| Player identity | Anonymous per-browser ID | Cognito sign-in | One to two hours instead of 10–15; play instantly | History does not follow you across devices |
| Real-time updates | Polling (Race 2 s, Relay 1 s) | API Gateway WebSocket | Simple, no new service | 1–2 s delay and more requests |
| Relay concurrency | Optimistic locking (version + conditional put) | A lock taken before every change | Conflicts are rare; no lock to clean up | A conflicting write re-reads and retries (up to 3 times) |
| Relay timeouts | Lazy processing on the next request | An always-running timer | Serverless has no long-running process | State only advances when someone polls (every second in practice) |
| Secrets | Secrets Manager | SSM Parameter Store | Standard for API keys, supports rotation | $0.40/month |
| IaC | Terraform, S3 state with native lock | CDK; CloudFormation; DynamoDB lock table | Required by the course; Terraform 1.10+ locks in S3 without a lock table | The state bucket is created once by hand |
| CI/CD | GitHub Actions | AWS CodePipeline; Jenkins | Code already on GitHub; free; ready-made steps | Needs OIDC to reach AWS from outside |
| CI/CD auth | OIDC with a 1-hour role | Long-lived access keys in GitHub | No stored credentials | More setup; hit GitHub's 2026 change to subject claims |
| Deploy policy | Deploys only from CI | `terraform apply` from a laptop | Prevents drift; every deploy is logged | Foundations (OIDC role, state bucket) still need a manual fix if broken |

If cold starts ever hurt classroom play, the fallback is the same app on ECS Fargate: the FastAPI code would not change, only the Terraform compute module.

## Timeline

The work followed the PoC → MVP order: get the core game running, deploy it early, then grow it on the cloud.

| Date | Phase | What was done |
| --- | --- | --- |
| Nov 23 | Plan | Picked the topic (SmartDesk → Chinese riddles → WordChain), wrote the first proposal |
| Nov 24 | Core game | Word chain rules, dictionary, fake AI then Claude, random opening words, first GitHub push |
| Nov 25 | Game and PoC | Turn timer, difficulty settings, countdown ring, logging and error handling, anonymous player IDs, AWS account, Terraform, **PoC live on Lambda + API Gateway** |
| Nov 25 | MVP | DynamoDB storage, Race rooms with lobby and leaderboard, phone layout and keyboard handling |
| Nov 29 | MVP | CloudWatch alarms, SNS email, budget; 17 tests; GitHub Actions CI; S3 remote state; OIDC; automatic deploy |
| Nov 29 | Stretch | Relay mode (backend, optimistic locking, frontend, 9 more tests); README |
| Next | Wrap-up | GitHub Projects board, a class playtest for feedback, slides, final presentation |

## Experiments, risks and cost

**Experiments and what they decided**

| ID | Question | What I measured | Decision |
| --- | --- | --- | --- |
| E1 | Are Lambda cold starts acceptable? | `Init Duration` \~6.1 s (Python packages and the 370K-word dictionary); warm requests 1–5 ms; 231 MB of 512 MB used | Keep Lambda; only the first request after idle is slow. Raising memory is the next thing to try |
| E2 | Can sessions live in Lambda `/tmp`? | One page load already used two Lambda instances with separate `/tmp` folders | Move storage to DynamoDB; verified games survive a forced restart |
| E3 | What does a turn cost? | Claude Haiku at about $0.0001 per turn; tokens logged on every call | $5 monthly AWS budget plus API Gateway throttling |
| E4 | Do the tests catch a broken rule? | Changed the 3-letter minimum to 2; `test_too_short` failed at once | Keep tests as the gate before every deploy |
| E5 | Does an alarm reach me? | Forced an alarm with `set-alarm-state`; ALARM and OK emails arrived in 1–2 minutes | Alarm path verified end to end |

**Risks**

| Risk | What happened | Response |
| --- | --- | --- |
| About 3 weeks to the final presentation | The core, PoC and MVP were done in a few days by deploying early | Stretch work (relay) only after the MVP was solid |
| AI produces invalid or invented words | It happens occasionally | Every AI word is checked by the same rules; retried up to 3 times |
| Secrets leaking into GitHub | PyCharm saved the API key in `.idea/workspace.xml`; GitHub push protection blocked the push | Stopped tracking `.idea` with `git rm --cached`; the key was never published |
| CI cannot log in to AWS | `AssumeRoleWithWebIdentity` was denied: GitHub's 2026 subject format adds numeric owner and repo IDs for renamed repos | Trust policy rewritten with the IDs |
| Drift between laptop and CI | A local fix was overwritten by the next CI deploy, locking CI out again | Deploy only from CI; push any emergency local change immediately |
| Cost spikes from abuse | Not seen | API Gateway throttling, budget alerts, token logging |

**Cost**: Lambda, API Gateway and DynamoDB are pay-per-request, so an idle game costs almost nothing and classroom use stays within or near the free tier. The fixed costs are small: Secrets Manager about $0.40 a month, CloudWatch logs and alarms, and a few cents for the S3 state bucket. Claude is billed separately at about $0.0001 per turn. A $5 monthly AWS budget alerts at 80% actual and 100% forecast.
