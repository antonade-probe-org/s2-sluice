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
TAG=${TAG:-lock}
# locks, tags, several refs in one push
U=$(git rev-parse origin/u/1); n1=$(ct 'Unreviewed' "$(et "$U" $F lib/app.txt 'lock\n')" "$U"); r() { echo "refs/heads/$1"; }
push u01-update            origin "$n1:$(r u/1)"
push u02-create            origin "$n1:$(r u/2)"
push u03-create-same-tip   origin "$U:$(r u/3)"
push u04-delete            origin ":$(r u/1)"
push u05-delete-and-create origin ":$(r u/11)" "$U:$(r u/12)"
push u06-free-and-locked   origin "$n1:$(r open/u06-$N)" "$n1:$(r u/1)" "$n1:refs/tags/v6"
push u07-atomic            --atomic origin "$n1:$(r open/u07-$N)" "$n1:$(r u/1)"
push u08-skip-option       -o ci.skip -o merge_request.create origin "$n1:$(r u/1)"
push u09-double-heads      origin "$n1:$(r heads/u/9)"
push u10-create-many       origin "$n1:$(r open/u10-$N)" "$n1:$(r u/10)" "$n1:$(r open/u10b-$N)"
push u13-pull-head         origin "$n1:refs/pull/1/head"
push u14-pull-merge        origin "$n1:refs/pull/1/merge"
push u15-queue-name        origin "$n1:$(r "gh-readonly-queue/q/1/pr-1-$U")"
push t01-create            origin "$n1:refs/tags/v2"
push t02-move              origin "+$n1:refs/tags/v1"
push t03-delete            origin ":refs/tags/v1"
push t04-delete-and-create origin ":refs/tags/v1" "$n1:refs/tags/v7"
push t05-other-tag         origin "$n1:refs/tags/free-$N"
push q01-plain             origin "$n1:$(r q/1)"
push cr1-restricted-push   origin "$n1:$(r cr/1)"
push cr2-restricted-create origin "$n1:$(r cr/2)"
push cr3-restricted-delete origin ":$(r cr/1)"
git fetch -q origin '+refs/heads/*:refs/remotes/origin/*'; line refs "u/1 $(git rev-parse --short origin/u/1) cr/1 $(git rev-parse --short origin/cr/1) q/1 $(git rev-parse --short origin/q/1) v1 $(git ls-remote origin refs/tags/v1 | cut -c1-8) start $(git rev-parse --short $U)"

printf '%s' "$ROWS" > /tmp/rows.txt
{ echo '```'; echo "$ROWS"; echo '```'; } >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
blob=$(git hash-object -w /tmp/rows.txt); tr=$(printf '100644 blob %s\trows.txt\n' "$blob" | git mktree)
git push -q origin "$(ct "output of run $N" "$tr"):refs/heads/res/$TAG"
split -d -C 3500 /tmp/rows.txt /tmp/rows.
for f in /tmp/rows.*; do [ "$f" = /tmp/rows.txt ] && continue; m=$(sed 's/%/%25/g' "$f"); echo "::notice title=rows::${m//$'\n'/%0A}"; done
