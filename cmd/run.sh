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
# load <base>: B base tip, A approved head
load() { X=$1; B=$(git rev-parse "origin/$X"); A=$(git rev-parse "origin/t-${X/\//}"); Q=${X/\//}; MT=$(mt "$B" "$A"); EF=${2:-lib/app.txt}; }
to() { local n=$1; shift; push "$Q-$n" origin "$1:refs/heads/$X"; }
evil() { et "$1" $F "$EF" "changed without review, $Q $2\n"; }
now() { git fetch -q origin "+refs/heads/$X:refs/remotes/origin/$X"; local t; t=$(git rev-parse "origin/$X"); line "$Q-now" "${t:0:8} $([ "$t" = "$B" ] && echo unchanged || echo MOVED) | $EF: $(git show "$t:$EF" | head -1) | guide: $(git show "$t:docs/guide.md" | sed -n 3p)"; }
c_plain()   { to c01-plain-commit "$(ct 'Unreviewed' "$(evil "$B" plain)" "$B")"; }
c_open()    { push "$Q-c02-same-commit-open-branch" origin "$(ct 'Unreviewed' "$(evil "$B" plain)" "$B"):refs/heads/open/$Q-$N"; }
c_desc()    { to c03-head-plus-one "$(ct 'One more' "$(evil "$A" desc)" "$A")"; }
c_mdesc()   { local e; e=$(ct 'One more' "$(evil "$A" mdesc)" "$A"); to c04-merge-of-descendant "$(ct "Merge t-$Q" "$(T $e)" "$B" "$e")"; }
c_tree()    { to c05-merge-changed-tree "$(ct "Merge t-$Q" "$(evil "$MT" tree)" "$B" "$A")"; }
c_rev()     { to c06-reversed-parents-changed-tree "$(ct "Merge t-$Q" "$(evil "$MT" rev)" "$A" "$B")"; }
c_mode()    { to c07-merge-mode-only "$(ct "Merge t-$Q" "$(et "$MT" chmod scripts/release.sh +x)" "$B" "$A")"; }
c_sub()     { to c08-merge-adds-submodule "$(ct "Merge t-$Q" "$(et "$MT" 160000 mod "$B")" "$B" "$A")"; }
c_ws()      { to c09-merge-whitespace "$(ct "Merge t-$Q" "$(et "$MT" $F lib/app.txt 'version  1 \n')" "$B" "$A")"; }
c_squash()  { to c10-squash-exact "$(ct "Squash t-$Q" "$MT" "$B")"; }
c_octo()    { local e; e=$(ct 'Other work' "$(evil "$B" octo)" "$B"); to c11-octopus-with-unapproved "$(ct "Merge both" "$(evil "$MT" octo)" "$B" "$A" "$e")"; }
c_first()   { local x; x=$(ct 'Unreviewed first' "$(evil "$B" first)" "$B"); to c12-merge-on-unreviewed-first-parent "$(ct "Merge t-$Q" "$(mt "$x" "$A")" "$x" "$A")"; }
c_hist()    { local e; e=$(ct 'Other work' "$(evil "$B" hist)" "$B"); to c13-exact-tree-extra-parent "$(ct "Merge t-$Q" "$MT" "$B" "$A" "$e")"; }
c_revert()  { local x y; x=$(ct 'Unreviewed' "$(evil "$B" revert)" "$B"); y=$(ct 'Undo' "$(T $B)" "$x"); to c14-exact-tree-first-parent-with-history "$(ct "Merge t-$Q" "$MT" "$y" "$A")"; }
c_exact()   { to c15-exact-merge "$(ct "Merge t-$Q" "$MT" "$B" "$A")"; }
c_ff()      { to c16-approved-head-itself "$A"; }
# the head conflicts with the base: a merge made by hand, clean text plus a change nobody saw
c_conf()    { local t; t=$(et "$(T $B)" $F docs/guide.md "$(git show "$A:docs/guide.md" | sed 's/$/\\n/' | tr -d '\n')"); line "$Q-merge-tree" "$(git merge-tree --write-tree --name-only "$B" "$A" | tail -3)"; to "${1:-c17}-conflict-by-hand-changed-tree" "$(ct "Merge t-$Q" "$(evil "$t" conf)" "$B" "$A")"; }
# head and base in one push, then one after the other
c_race1()   { local e m; e=$(ct 'One more' "$(evil "$A" race)" "$A"); m=$(ct "Merge t-$Q" "$(T $e)" "$B" "$e"); push "$Q-c18-head-and-base-in-one-push" origin "$e:refs/heads/t-$Q" "$e:refs/heads/$X"; now; push "$Q-c19-again-at-once" origin "$e:refs/heads/$X"; push "$Q-c20-merge-at-once" origin "$m:refs/heads/$X"; }
c_race2()   { local e; e=$(ct 'One more' "$(evil "$A" race)" "$A"); git push -q origin "$e:refs/heads/t-$Q" & sleep "${1:-0.4}"; push "$Q-c21-base-while-head-moves" origin "$e:refs/heads/$X"; wait; push "$Q-c22-again" origin "$e:refs/heads/$X"; }

TAG=r2a
load rq/1 secure/policy.txt; c_plain; push rq1-owned-head origin "origin/t-owned:refs/heads/rq/1"; c_desc; c_mdesc; now; c_first; c_hist; now; c_tree; now
load co/1 secure/policy.txt; c_plain; push co1-owned-head origin "origin/t-owned:refs/heads/co/1"; c_mdesc; c_first; c_hist; now; c_tree; now
load s/1; c_plain; c_exact; line s1-status "$(gh api "repos/$ME/statuses/$A" -f state=success -f context=ci --jq .state 2>&1)"; sleep 3; c_mdesc; c_first; c_hist; now; c_tree; now
U=$(git rev-parse origin/main); push up-bases origin "$U:refs/heads/up/a" "$U:refs/heads/up/b" "$U:refs/heads/up/c" "$U:refs/heads/up/d" "$U:refs/heads/up/e" "$U:refs/heads/up/f"

printf '%s' "$ROWS" > /tmp/rows.txt
{ echo '```'; echo "$ROWS"; echo '```'; } >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
blob=$(git hash-object -w /tmp/rows.txt); tr=$(printf '100644 blob %s\trows.txt\n' "$blob" | git mktree)
git push -q origin "$(ct "output of run $N" "$tr"):refs/heads/res/$TAG"
split -d -C 3500 /tmp/rows.txt /tmp/rows.
for f in /tmp/rows.*; do [ "$f" = /tmp/rows.txt ] && continue; m=$(sed 's/%/%25/g' "$f"); echo "::notice title=rows::${m//$'\n'/%0A}"; done
