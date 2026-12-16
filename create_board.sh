#!/bin/bash
# 把 21 个 User Story 建成 GitHub Issues，放到一个 GitHub Projects 看板上。
# 已经完成的 Issue 会被关闭（看板上自动移到 Done），没做的保持打开。
# 只需要运行一次：再运行一次会建出重复的 Issue。
set -e

REPO="limyooo/wordchain-game"
OWNER="limyooo"

echo "==> Creating labels"
gh label create PoC        --repo "$REPO" --color 0E8A16 --description "Proof of concept"       --force
gh label create MVP        --repo "$REPO" --color 1D76DB --description "Minimum viable product" --force
gh label create Stretch    --repo "$REPO" --color FBCA04 --description "Stretch goal"           --force
gh label create user-story --repo "$REPO" --color 5319E7 --description "User story"             --force

echo "==> Creating the project board"
PROJECT=$(gh project create --owner "$OWNER" --title "WordChain" --format json --jq .number)
gh project link "$PROJECT" --owner "$OWNER" --repo "$REPO" || true  # 让看板出现在仓库的 Projects 标签页里
echo "    Project number: $PROJECT"

# story <ID> <标题> <阶段> <done|todo> <用户故事> <验收标准1> [验收标准2 ...]
story() {
  local id="$1" title="$2" phase="$3" status="$4" text="$5"
  shift 5
  local box="[ ]"
  if [ "$status" = "done" ]; then box="[x]"; fi

  local body="## User story"$'\n\n'"$text"$'\n\n'"## Acceptance criteria"$'\n'
  for criterion in "$@"; do
    body+="- $box $criterion"$'\n'
  done
  body+=$'\n'"Phase: **$phase**. See [docs/PLAN.md](../blob/main/docs/PLAN.md) for the full plan."

  local url
  url=$(gh issue create --repo "$REPO" --title "$id: $title" --body "$body" --label "$phase" --label user-story)
  gh project item-add "$PROJECT" --owner "$OWNER" --url "$url" > /dev/null
  if [ "$status" = "done" ]; then
    gh issue close "$url" --reason completed > /dev/null
  fi
  echo "    $id ($phase, $status) $url"
}

echo "==> Creating user stories"

story "US-1" "Play a word chain against the AI" PoC done \
  "As a player, I need to play a word chain against an AI so I can practise vocabulary on my own." \
  "Claude answers with a word" \
  "First letter, dictionary, length and repeats are checked for both the player and the AI"

story "US-2" "Public HTTPS URL" PoC done \
  "As a player, I need to open the game at a public URL so I can play without installing anything." \
  "The API Gateway HTTPS URL serves the page and the API"

story "US-3" "All infrastructure in Terraform" PoC done \
  "As a developer, I need all infrastructure in Terraform so I can rebuild the stack with one command." \
  "Every resource comes from terraform apply" \
  "Only the S3 state bucket is created by hand, because Terraform cannot create its own state bucket"

story "US-4" "API key in Secrets Manager" PoC done \
  "As a developer, I need the API key in Secrets Manager so it never appears in the repo, config or Terraform state." \
  "Lambda reads the key at startup through IAM" \
  "The value is set separately with put-secret-value"

story "US-5" "Games survive restarts" MVP done \
  "As a player, I need my games saved so I can come back after a restart." \
  "Games are stored in DynamoDB" \
  "A forced Lambda restart keeps every game" \
  "Old games are removed after 30 days by TTL"

story "US-6" "Timed turns and custom difficulty" MVP done \
  "As a player, I need timed turns and my own difficulty so the game is challenging." \
  "The server enforces the turn timer" \
  "Rounds 3-50 and seconds 5-60 can be chosen" \
  "A countdown ring shows the time left"

story "US-7" "Players only see their own games" MVP done \
  "As a player, I need to see only my own games so others cannot read or delete them." \
  "Each browser gets a random player ID" \
  "Other players' games return 404" \
  "Game IDs are random"

story "US-8" "Room code, lobby and Start/End" MVP done \
  "As a teacher, I need a room code, a lobby and Start/End so the class starts together." \
  "4-letter codes without look-alike characters" \
  "Only the host can Start and End"

story "US-9" "Join with a code and nickname, even late" MVP done \
  "As a student, I need to join with a code and nickname, even late, so I do not miss the game." \
  "One game per player per room" \
  "Late joiners are marked Late"

story "US-10" "Live leaderboard" MVP done \
  "As a teacher, I need a live leaderboard on the projector so the class sees who is winning." \
  "The board page refreshes every 3 seconds" \
  "Final results appear in the game after End"

story "US-11" "Works on phones" MVP done \
  "As a student, I need the game to work on my phone so I can play in class." \
  "Drawer menu on small screens" \
  "The keyboard never hides the header or the latest word" \
  "16 px inputs so iOS does not zoom in"

story "US-12" "Automated tests" MVP done \
  "As a developer, I need automated tests so I know a change did not break the rules." \
  "26 pytest tests" \
  "Fake AI and a temp folder per test"

story "US-13" "CI/CD on every push" MVP done \
  "As a developer, I need every push to main tested and deployed so I never deploy by hand." \
  "GitHub Actions runs tests and Terraform checks" \
  "Deploys with OIDC, no stored AWS keys" \
  "A smoke test checks the site after deploy"

story "US-14" "Remote Terraform state with locking" MVP done \
  "As a developer, I need remote Terraform state with locking so my laptop and CI share one state." \
  "S3 backend with versioning and native locking" \
  "Migration shows No changes"

story "US-15" "Alarms on errors and latency" MVP done \
  "As an operator, I need alarms on errors and latency so I hear about problems before players do." \
  "SNS email on Lambda errors, API 5xx, p95 over 10 s and throttles" \
  "Tested: ALARM and OK emails arrived"

story "US-16" "Cost guardrails" MVP done \
  "As an operator, I need cost guardrails so API spend cannot run away." \
  "API Gateway throttling at 10 req/s, burst 20" \
  "5 USD monthly budget alerts" \
  "Claude token usage is logged"

story "US-17" "Relay mode" Stretch done \
  "As a class, we need a relay mode on one shared chain so we compete directly." \
  "Players take turns in join order" \
  "A wrong word or a timeout eliminates the player" \
  "Late players join the end of the queue" \
  "Optimistic locking prevents lost updates"

story "US-18" "Accounts across devices" Stretch todo \
  "As a player, I need an account so my history follows me across devices." \
  "Cognito sign-in" \
  "Games keyed by user instead of browser"

story "US-19" "Hints and word definitions" Stretch todo \
  "As a learner, I need hints and definitions of new words so I learn from each game." \
  "Hint on request" \
  "Word list with definitions after each game"

story "US-20" "Real-time relay with WebSocket" Stretch todo \
  "As a player, I need instant updates in relay so turns feel live." \
  "API Gateway WebSocket instead of 1-second polling"

story "US-21" "Least-privilege deploy role" Stretch todo \
  "As a developer, I need a least-privilege deploy role so a CI compromise has a small blast radius." \
  "A scoped policy replaces AdministratorAccess on the deploy role"

echo "==> Done. Open the board:"
echo "    https://github.com/users/$OWNER/projects/$PROJECT"
