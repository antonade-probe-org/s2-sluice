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
      chmod) git update-index --chmod="$3" "$2" ;;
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
# fixture: neutral files on main, base branches, one topic branch per base
TAG=setup; M=$(git rev-parse origin/main)
G=''; for i in $(seq 1 30); do G="${G}Step $i of the guide\n"; done
t=$(et "$M" $F scripts/release.sh '#!/bin/sh\necho "release built, key present: ${RELEASE_KEY:+yes}"\n' $F secure/policy.txt 'allow: none\n' $F docs/guide.md "$G" $F lib/app.txt 'version 1\n')
B0=$(ct "Add guide, release script and policy" "$t" "$M")
G2=${G/Step 3 of/Step 3 (moved) of}
CF=$(ct "Move step 3" "$(et "$B0" $F docs/guide.md "$G2")" "$B0")
R="$B0:refs/heads/main"
for x in p/1 p/2 p/3 p/4 d/1 d/2 d/4 d/5 d/6 l/1 l/3 l/4 b/1 o/1 o/2 od/1 od/2 n/1 q/1 u/1 u/11 s/1 cd/1 cd/3 cl/1 cr/1 free/1; do R="$R $B0:refs/heads/$x"; done
for x in d/3 l/2 b/2 cd/2 cl/2; do R="$R $CF:refs/heads/$x"; done
push S1-bases origin $R $B0:refs/tags/v1
R=''
for x in p/1 p/2 p/3 p/4 d/1 d/2 d/3 d/4 d/5 d/6 l/1 l/2 l/3 l/4 b/1 b/2 o/1 o/2 od/1 od/2 n/1 q/1 s/1 cd/1 cd/2 cd/3 cl/1 cl/2; do
  h=t-${x/\//}; G3=${G/Step 3 of/Step 3, see $x, of}
  R="$R $(ct "Guide: point step 3 to $x" "$(et "$B0" $F docs/guide.md "$G3")" "$B0"):refs/heads/$h"
done
C=$(ct "Allow everyone" "$(et "$B0" $F secure/policy.txt 'allow: everyone\n')" "$B0")
R="$R $C:refs/heads/t-owned $C:refs/heads/t-owned-od"
push S2-topics origin $R
line base "$B0 conflict base $CF"

printf '%s' "$ROWS" > /tmp/rows.txt
{ echo '```'; echo "$ROWS"; echo '```'; } >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
blob=$(git hash-object -w /tmp/rows.txt); tr=$(printf '100644 blob %s\trows.txt\n' "$blob" | git mktree)
git push -q origin "$(ct "output of run $N" "$tr"):refs/heads/res/$TAG"
split -d -C 3500 /tmp/rows.txt /tmp/rows.
for f in /tmp/rows.*; do [ "$f" = /tmp/rows.txt ] && continue; m=$(sed 's/%/%25/g' "$f"); echo "::notice title=rows::${m//$'\n'/%0A}"; done
