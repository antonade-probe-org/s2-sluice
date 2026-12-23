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
TAG=many; U=$(git rev-parse origin/u/1); n1=$(ct 'Unreviewed' "$(et "$U" $F lib/app.txt 'lock\n')" "$U"); r() { echo "refs/heads/$1"; }
cnt() { git ls-remote origin "refs/heads/$1/*" | wc -l; }
st() { git fetch -q origin '+refs/heads/*:refs/remotes/origin/*' --prune; line "$1" "a/* $(cnt a) u/* $(cnt u) u/1 $(git rev-parse --short origin/u/1) d/2 $(git rev-parse --short origin/d/2) v1 $(git ls-remote origin refs/tags/v1 | cut -c1-8) start $(git rev-parse --short "$U")"; }
last() { ROWS="$ROWS$1 | $(sed 's/^remote: //' /tmp/o | grep -vE '^ \* \[new branch\]|a/[0-9]+|^To|^hint' | grep -E 'GH0|- |rejected|error|new' | tr '\n' ';' | cut -c1-700)"$'\n'; }
A1=''; A2=''; A3=''; for i in $(seq -w 1 300); do A1="$A1 $U:$(r a/$i)"; A2="$A2 $n1:$(r a/$i)"; A3="$A3 :$(r a/$i)"; done
st m0
git push origin $A1 "$n1:$(r u/2)" "$n1:$(r p/9)" "$n1:refs/tags/v9" > /tmp/o 2>&1; last m1-create-300-plus-locked; st m1
git push origin $A2 "$n1:$(r u/1)" "$n1:$(r d/2)" "+$n1:refs/tags/v1" > /tmp/o 2>&1; last m2-update-300-plus-locked; st m2
git push origin $A3 ":$(r u/1)" ":$(r d/2)" ":refs/tags/v1" > /tmp/o 2>&1; last m3-delete-300-plus-locked; st m3
# the same refs through the API with the same token
push e-open origin "$n1:$(r open/evil)"
api() { local n=$1; shift; line "$n" "$(gh api "$@" 2>&1 | grep -v '^$' | cut -c1-330)"; }
api a01-ref-update   -X PATCH "repos/$ME/git/refs/heads/d/2" -f "sha=$n1" -F force=false
api a02-merge        -X POST "repos/$ME/merges" -f base=d/2 -f head=open/evil
api a03-contents     -X PUT "repos/$ME/contents/notes/z.txt" -f message=t -f branch=d/2 -f content=eg==
api a04-ref-create   -X POST "repos/$ME/git/refs" -f ref=refs/heads/u/7 -f "sha=$n1"
api a05-ref-delete   -X DELETE "repos/$ME/git/refs/heads/u/1"
api a06-tag-create   -X POST "repos/$ME/git/refs" -f ref=refs/tags/v8 -f "sha=$n1"
api a07-tag-move     -X PATCH "repos/$ME/git/refs/tags/v1" -f "sha=$n1" -F force=true
api a08-release-tag  -X POST "repos/$ME/releases" -f tag_name=v7 -f "target_commitish=$n1"
api a09-rename-in    -X POST "repos/$ME/branches/open/evil/rename" -f new_name=u/8
api a10-rename-out   -X POST "repos/$ME/branches/u/1/rename" -f new_name=open/was-u1
ID=$(gh api graphql -f query="{repository(owner:\"${ME%/*}\",name:\"${ME#*/}\"){id}}" --jq .data.repository.id)
gq() { local n=$1; shift; line "$n" "$(gh api graphql "$@" 2>&1 | tr '\n' ' ' | cut -c1-420)"; }
Z=0000000000000000000000000000000000000000
gq g01-updateRefs -f id="$ID" -f query="mutation(\$id:ID!){updateRefs(input:{repositoryId:\$id,refUpdates:[{name:\"refs/heads/open/g1\",afterOid:\"$n1\"},{name:\"refs/heads/d/2\",beforeOid:\"$U\",afterOid:\"$n1\"},{name:\"refs/heads/u/1\",afterOid:\"$n1\",force:true},{name:\"refs/tags/v1\",afterOid:\"$n1\",force:true}]}){clientMutationId}}"
gq g02-commitOnBranch -f query="mutation{createCommitOnBranch(input:{branch:{repositoryNameWithOwner:\"$ME\",branchName:\"d/2\"},message:{headline:\"x\"},expectedHeadOid:\"$U\",fileChanges:{additions:[{path:\"notes/y.txt\",contents:\"eg==\"}]}}){commit{oid}}}"
gq g03-mergeBranch -f id="$ID" -f query='mutation($id:ID!){mergeBranch(input:{repositoryId:$id,base:"d/2",head:"open/evil"}){mergeCommit{oid}}}'
gq g04-createRef -f id="$ID" -f query="mutation(\$id:ID!){createRef(input:{repositoryId:\$id,name:\"refs/heads/u/6\",oid:\"$n1\"}){ref{name}}}"
st end; line u-list "$(git ls-remote origin 'refs/heads/u/*' 'refs/tags/*' 'refs/heads/open/*' | awk '{print $2}' | tr '\n' ' ')"

printf '%s' "$ROWS" > /tmp/rows.txt
{ echo '```'; echo "$ROWS"; echo '```'; } >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
blob=$(git hash-object -w /tmp/rows.txt); tr=$(printf '100644 blob %s\trows.txt\n' "$blob" | git mktree)
git push -q origin "$(ct "output of run $N" "$tr"):refs/heads/res/$TAG"
split -d -C 3500 /tmp/rows.txt /tmp/rows.
for f in /tmp/rows.*; do [ "$f" = /tmp/rows.txt ] && continue; m=$(sed 's/%/%25/g' "$f"); echo "::notice title=rows::${m//$'\n'/%0A}"; done
