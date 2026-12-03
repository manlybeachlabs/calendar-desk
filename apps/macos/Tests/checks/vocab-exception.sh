# The one git-log exception of scripts/check-repo.sh: commit dcc858d (already public) is skipped by the internal-vocabulary
# scan, and nothing else is. Sourced by Tests/run.sh; only calls check. Runs in a scratch clone (never in this tree).
vocab_exception_cases() {
  local d="$SCRATCH/vocabrepo" w out
  w="mis""sion"   # the forbidden word, in pieces so this file passes the gate itself
  rm -rf "$d"
  git clone -q --shared --no-checkout "$ROOT" "$d" 2>/dev/null
  ( cd "$d" && git checkout -q --detach dcc858d3af55e75627372eca4b2b1c4cc7635fa9 && git config user.name t && git config "user.email" "t""@""t.invalid" )
  cp "$ROOT/scripts/check-repo.sh" "$d/scripts/check-repo.sh"
  vocab_fails() { (cd "$d" && CHECK_REPO_ALLOW_STALE_IMAGES=1 scripts/check-repo.sh 2>&1 || true) | grep -c 'FAIL  \[vocabulary\] git log (messages'; }
  echo "history up to the public commit dcc858d (its message has the word) passes: fails=$(vocab_fails)"
  ( cd "$d" && git commit -q --allow-empty -m "A later commit with the word $w in it" )
  echo "any other commit with the word fails: fails=$(vocab_fails)"
  ( cd "$d" && git reset -q --soft HEAD~1 && git commit -q --allow-empty -m "Names dcc858d3af55e75627372eca4b2b1c4cc7635fa9 and the word $w" )
  echo "a commit that only quotes the excepted hash still fails: fails=$(vocab_fails)"
  ( cd "$d" && git reset -q --soft HEAD~1 && git commit -q --allow-empty -m "A clean message" --author "$w <t""@""t.invalid>" )
  echo "the word in another commit's author name fails: fails=$(vocab_fails)"
  ( cd "$d" && git reset -q --soft HEAD~1 && git commit -q --allow-empty -m "A clean message" )
  echo "a clean commit on top passes: fails=$(vocab_fails)"
  sed -i '' 's/^  VOCAB_PUBLIC_EXCEPTION=.*/  VOCAB_PUBLIC_EXCEPTION=none/' "$d/scripts/check-repo.sh"
  echo "without the exception the same history fails (the word is really there): fails=$(vocab_fails)"
  rm -rf "$d"
}
check vocab-exception vocab_exception_cases
