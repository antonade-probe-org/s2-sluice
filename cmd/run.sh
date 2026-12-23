#!/usr/bin/env bash
# git client of a Write member: a job of his own workflow, token of the job, contents: write
set -u
git config user.name 'github-actions[bot]'
git config user.email '41898282+github-actions[bot]@users.noreply.github.com'
ME=$GITHUB_REPOSITORY; N=${GITHUB_RUN_ID:-0}; ROWS=''
line() { ROWS="$ROWS$1 | $(tr '\n' ' ' <<<"$2" | tr -s ' ' | cut -c1-420)"$'\n'; echo "$1 | $2"; }
# mt <a> <b>: tree of the clean merge of two commits
mt() { git merge-tree --write-tree "$1" "$2" | head -1; }
# et <tree> [<mode|del> <path> <content>]...: changed copy of a tree
et() {
  local t=$1 s; shift; export GIT_INDEX_FILE; GIT_INDEX_FILE=$(mktemp -u); git read-tree "$t"
  while [ $# -gt 0 ]; do
    case $1 in
      del) git update-index --force-remove "$2" ;;
      160000) git update-index --add --replace --cacheinfo "160000,$3,$2" ;;
      chmod) git update-index --cacheinfo "100755,$(git rev-parse "$t:$2"),$2" ;;
      *) s=$(printf '%b' "$3" | git hash-object -w --stdin); git update-index --add --replace --cacheinfo "$1,$s,$2" ;;
    esac; shift 3
  done
  git write-tree; unset GIT_INDEX_FILE
}
# ct <message> <tree> <parents...>
ct() { local m=$1 t=$2 a='' p; shift 2; for p in "$@"; do a="$a -p $p"; done; echo "$m" | git commit-tree "$t" $a; }
T() { git rev-parse "$1^{tree}"; }
# push <case> <git push arguments>: git's own answer
push() {
  local name=$1 out rc; shift
  out=$(timeout 120 git push "$@" 2>&1); rc=$?
  echo "=== $name"; echo "$out"
  out=$(grep -vE '^remote: *$|^To |Create a pull request|/pull/new/|Review all repository|github.com/.*/rules\?|failed to push some refs|^hint' <<<"$out" | sed 's/^remote: //' | tr '\n' ';' | tr -s ' ' | sed -E "s/([0-9a-f]{8})[0-9a-f]{32}/\1/g" | cut -c1-420)
  ROWS="$ROWS$name | $rc | $out"$'\n'; return $rc
}
F=100644
TAG=bases2; B0=$(git rev-parse origin/main); G=$(git show "$B0:docs/guide.md" | sed 's/$/\\n/' | tr -d '\n'); R=''; H=''
for x in rq/1 rq/2 co/1 co/2 cs/1 sc/1 sc/2 ma/1; do R="$R $B0:refs/heads/$x"
  H="$H $(ct "Guide: point step 3 to $x" "$(et "$B0" $F docs/guide.md "${G/Step 3 of/Step 3, see $x, of}")" "$B0"):refs/heads/t-${x/\//}"; done
push B1-bases origin $R; push B2-topics origin $H

printf '%s' "$ROWS" > /tmp/rows.txt
{ echo '```'; echo "$ROWS"; echo '```'; } >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
blob=$(git hash-object -w /tmp/rows.txt); tr=$(printf '100644 blob %s\trows.txt\n' "$blob" | git mktree)
git push -q origin "$(ct "output of run $N" "$tr"):refs/heads/res/$TAG"
split -d -C 3500 /tmp/rows.txt /tmp/rows.
for f in /tmp/rows.*; do [ "$f" = /tmp/rows.txt ] && continue; m=$(sed 's/%/%25/g' "$f"); echo "::notice title=rows::${m//$'\n'/%0A}"; done
