> **Final project for CSYE 6225, Fall 2026, Northeastern University.** Project plan, user stories, OKRs and architecture decisions: [docs/PLAN.md](docs/PLAN.md)
# 🔗 WordChain

[![CI/CD](https://github.com/limyooo/wordchain-game/actions/workflows/ci.yml/badge.svg)](https://github.com/limyooo/wordchain-game/actions/workflows/ci.yml)

> **Final project for [Course name], Fall 2026, Northeastern University.**
> Project plan, user stories, OKRs and architecture decisions: [docs/PLAN.md](docs/PLAN.md)

An AI-powered English word chain game for the classroom, running serverless on AWS.
 
**▶ Play now:** https://o0xmdjyec9.execute-api.us-east-2.amazonaws.com
 
Built as a cloud computing course project, following a proof of concept → MVP process, with all infrastructure in Terraform and automatic deployment from GitHub Actions.
 
## Game modes
 
| Mode | How it works | Who wins |
| --- | --- | --- |
| ✨ **Solo** | You and Claude take turns adding words | Survive the set number of rounds |
| 🏁 **Race** | The host creates a room; everyone plays their own chain against the AI | Most rounds survived, then fastest time |
| 🔁 **Relay** | The whole class takes turns on **one shared chain**. One wrong word or running out of time and you are out | Last player standing |
 
### Rules
 
- Letters only, at least 3 letters, a real English word (checked against a 370K-word dictionary)
- Must start with the last letter of the previous word, and cannot repeat a word already in the chain
- Every turn is timed, and the **server** enforces the timer so it cannot be bypassed in the browser
- The AI's words go through exactly the same checks; if Claude invents a word or breaks a rule, it is rejected and asked again
### Classroom features
 
- **4-letter room codes** without look-alike characters (no `0 O 1 I L`)
- **Waiting lobby**, host-only **Start** and **End**, late joiners welcome (marked *Late*)
- **Live leaderboard** page for the projector, plus final results inside the game
- **Works on phones**: drawer menu, keyboard-aware layout, the latest word always visible
- **Anonymous players**: each browser gets a random player ID, so you only see your own games, with no sign-up needed
## Architecture
 
```mermaid
flowchart LR
    B[Browser] -->|HTTPS| G[API Gateway<br/>HTTP API + throttling]
    G --> L[Lambda<br/>FastAPI via Mangum]
    L -->|next word| C[Claude API]
    L --> D1[(DynamoDB<br/>wordchain-sessions)]
    L --> D2[(DynamoDB<br/>wordchain-rooms)]
    L -. API key at startup .-> S[Secrets Manager]
    L -. logs and metrics .-> W[CloudWatch]
    W -->|alarms| N[SNS → email]
    GH[GitHub Actions] -->|OIDC, 1-hour role| AWS[Terraform apply]
```
 
- **API Gateway** gives the game a public URL and throttles abuse (10 req/s, burst 20) before it reaches Lambda or Claude
- **Lambda** runs the FastAPI app and serves the frontend; it only runs when there is a request
- **DynamoDB** stores games and rooms, on-demand billing with TTL cleanup. A sparse index lists all games in a room for the leaderboard
- **Secrets Manager** holds the Claude API key; it never appears in code, Terraform state or the repo
- **CloudWatch + SNS** email an alert on Lambda errors, 5xx responses, p95 latency over 10 s and throttling
- **GitHub Actions** tests every push and deploys `main` using short-lived OIDC credentials, with no stored AWS keys
### How relay mode stays consistent
 
- The whole relay (queue, chain, whose turn, deadline) lives in **one DynamoDB item** with a **version number**
- Every write uses a **conditional put** (`version = :expected`), so two players submitting at the same moment cannot overwrite each other. The loser re-reads and retries (optimistic locking)
- There is no always-running timer in a serverless app, so **timeouts are processed lazily** on the next request. The next deadline is `previous deadline + turn length`, so even if everyone disconnects, players time out one by one in the right order
## Tech stack
 
| Layer | Technology |
| --- | --- |
| Backend | Python 3.12, FastAPI, Mangum, Pydantic |
| AI | Claude API (`claude-haiku-5-5`) via the `anthropic` SDK |
| Frontend | HTML, CSS, vanilla JavaScript (no build step) |
| Cloud | AWS Lambda, API Gateway, DynamoDB, Secrets Manager, CloudWatch, SNS, S3, IAM |
| Infrastructure as code | Terraform with S3 remote state and native locking |
| CI/CD | GitHub Actions with OIDC |
| Tests | pytest, FastAPI `TestClient` |
 
## Project structure
 
```
wordchain-game/
├── main.py                 # FastAPI app: rules, AI, storage, solo, race and relay endpoints
├── words.txt               # English dictionary, one word per line
├── requirements.txt        # Runtime dependencies (packaged into Lambda)
├── requirements-dev.txt    # Development dependencies (pytest)
├── build.sh                # Packages Linux dependencies and code into lambda.zip
├── static/
│   ├── index.html          # Game page
│   ├── app.js              # Game logic, rooms, relay, timers, mobile keyboard handling
│   ├── style.css
│   ├── board.html          # Projector leaderboard
│   └── board.js
├── tests/
│   ├── test_rules.py       # Word rules
│   ├── test_api.py         # Solo and race flows
│   └── test_relay.py       # Relay turns, eliminations, timeouts, optimistic locking
├── terraform/
│   ├── main.tf             # Provider and S3 backend
│   ├── lambda.tf           # Lambda, IAM role and least-privilege policies, log group
│   ├── api.tf              # API Gateway with throttling
│   ├── dynamodb.tf         # Sessions and rooms tables, indexes, TTL
│   ├── secrets.tf          # Secret container (value set separately)
│   ├── monitoring.tf       # SNS, CloudWatch alarms, monthly budget
│   ├── github_oidc.tf      # OIDC provider and deploy role for GitHub Actions
│   ├── variables.tf
│   └── outputs.tf
└── .github/workflows/ci.yml  # Test, Terraform checks, deploy
```
 
## Run locally
 
Requires Python 3.11+. Locally the app stores games in `sessions/` and `rooms/` folders instead of DynamoDB.
 
```bash
git clone https://github.com/limyooo/wordchain-game.git
cd wordchain-game
 
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt -r requirements-dev.txt
 
# Needed for solo and race modes (the AI player). Relay mode works without it.
export ANTHROPIC_API_KEY="your-key-here"
 
python main.py
```
 
Open http://localhost:8000. Interactive API docs are at http://localhost:8000/docs.
 
To test rooms on one computer, use different browsers (for example Chrome, a Chrome incognito window and Safari). Each browser is a different player; multiple incognito windows of the same browser share one player.
 
## Tests
 
```bash
pytest -v
```
 
26 tests run in about 1.5 seconds. They use a fake AI and a fresh temporary folder per test, so they are free, offline and independent.
 
## Deployment
 
### Every change: just push
 
Pushing to `main` runs `.github/workflows/ci.yml`:
 
1. **test**: install dependencies and run `pytest`
2. **terraform-check**: `terraform fmt -check` and `terraform validate`
3. **deploy** (only on `main`, only if both pass): log in to AWS with OIDC, run `build.sh`, `terraform plan -out`, `terraform apply`, then a smoke test that opens the site
Do not run `terraform apply` from a laptop for normal changes. GitHub's version of the code is the source of truth, and a local apply that is not pushed will be overwritten by the next deploy.
 
### First-time setup
 
These steps create the foundations the pipeline depends on, so they are done once from a laptop.
 
1. **Log in to AWS** with the AWS CLI (`aws login`) and install Terraform 1.10+
2. **Create the state bucket** (Terraform cannot create the bucket that stores its own state):
```bash
aws s3api create-bucket --bucket <state-bucket> --region us-east-2 \
  --create-bucket-configuration LocationConstraint=us-east-2
aws s3api put-bucket-versioning --bucket <state-bucket> --versioning-configuration Status=Enabled
aws s3api put-public-access-block --bucket <state-bucket> \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
```
   Then set the bucket name in the `backend "s3"` block of `terraform/main.tf`.
3. **Set your values** in `terraform/github_oidc.tf` (GitHub owner, repository, and their numeric IDs from `https://api.github.com/repos/<owner>/<repo>`) and create `terraform/terraform.tfvars`:
```hcl
alert_email = "you@example.com"
```
4. **Deploy once locally**:
```bash
./build.sh
cd terraform
terraform init
terraform apply
```
5. **Store the Claude API key** without it appearing in your shell history:
```bash
read -s KEY
aws secretsmanager put-secret-value --secret-id wordchain/anthropic-api-key --secret-string "$KEY"
unset KEY
```
6. **Confirm the alert email**: click the link in the "AWS Notification - Subscription Confirmation" email
7. **Add GitHub repository secrets** (Settings → Secrets and variables → Actions):
   - `AWS_DEPLOY_ROLE_ARN`: the `github_deploy_role_arn` Terraform output
   - `ALERT_EMAIL`: the same email as in `terraform.tfvars`
From then on, every push to `main` deploys automatically.
 
## Monitoring and cost
 
| Alarm | Fires when |
| --- | --- |
| Lambda errors | Any Lambda crash, init failure or timeout in 5 minutes |
| API 5xx | 3 or more server errors in 5 minutes |
| Slow responses | p95 Lambda duration over 10 seconds |
| Lambda throttles | Any request rejected for concurrency |
| Monthly budget | AWS spend passes 80% of $5, or is forecast to exceed it |
 
Every request, game event and Claude call is logged in CloudWatch, including Claude latency and token usage. Claude costs about $0.0001 per turn with Haiku. Lambda, API Gateway and DynamoDB are pay-per-request, so an idle game costs almost nothing.
 
## Measurements
 
| What | Result |
| --- | --- |
| Lambda cold start | ~6 s (loading Python packages and the 370K-word dictionary) |
| Warm requests | 1–5 ms |
| Memory | ~231 MB of 512 MB |
| Test suite | 26 tests in ~1.5 s |
| CI checks | ~20 s |
| Full deploy | 1–3 minutes |
 
## Security
 
- The Claude key lives only in Secrets Manager; Terraform creates the secret but never sees its value
- The Lambda role can only write logs, read that one secret, and run four operations on the two tables
- GitHub Actions uses OIDC: no long-lived AWS keys are stored anywhere, and only `main` of this repository can assume the deploy role
- Player IDs are never sent to other players' browsers, and players get a 404 for games that are not theirs
- All user text is rendered with `textContent` to prevent XSS
## Known limitations and next steps
 
- The deploy role currently has administrator access, restricted to this repository's `main` branch; it could be narrowed to least privilege
- Rooms use polling (1–2 s). WebSockets would cut latency and request count
- Anonymous IDs are per browser. Accounts (for example Amazon Cognito) would let players keep history across devices
- The `execute-api` URL may be slow or unreliable from mainland China
- Ideas: hints and word definitions, a vocabulary list after each game, difficulty levels, CI caching for faster deploys
## Credits
 
The original session-management skeleton (list, create, delete and load sessions, and the chat page) was built while following a FastAPI course. The word chain rules, AI integration, rooms and relay mode, cloud architecture, Terraform, monitoring, tests and CI/CD were designed and built for this project.
 
Dictionary: [dwyl/english-words](https://github.com/dwyl/english-words).
 