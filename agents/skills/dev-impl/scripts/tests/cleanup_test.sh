#!/bin/sh
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SCRIPT="$HERE/../cleanup.sh"
# shellcheck source=../../../dev-spec/scripts/tests/assert.sh
. "$HERE/../../../dev-spec/scripts/tests/assert.sh"

setup() {
  T=$(cd "$T" && pwd -P)
  export GH_FAKE_DIR="$T/gh"
  mkdir -p "$GH_FAKE_DIR/prs" "$T/bin"
  : >"$GH_FAKE_DIR/calls.log"
  ln -s "$HERE/fake/gh-cleanup" "$T/bin/gh"
  ln -s "$HERE/fake/ps" "$T/bin/ps"
  export PS_FAKE_DIR="$T/ps"
  mkdir -p "$PS_FAKE_DIR"
  PATH="$T/bin:$PATH"
  export PATH
  unset CLAUDE_PID CLAUDE_CODE_SESSION_ID AGENT_PROCESS_FROM
  git init -q --bare -b main "$T/origin.git"
  REPO="$T/repo"
  git init -q -b main "$REPO"
  g commit -q --allow-empty -m init
  g remote add origin "$T/origin.git"
  g push -q origin main
  WTS="$REPO/.claude/worktrees"
}

g() { git -C "$REPO" -c user.name=t -c user.email=t@example.com "$@"; }
gw() {
  dir=$1
  shift
  git -C "$dir" -c user.name=t -c user.email=t@example.com "$@"
}

branch_in_worktree() {
  g worktree add -q -b "$1" "$2" main
  gw "$2" commit -q --allow-empty -m "work on $1"
  gw "$2" push -q origin "$1"
  SHA=$(git -C "$2" rev-parse HEAD)
}

pr() {
  printf '%s\t%s\t%s\n' "$2" "$3" "${4:-o}" >>"$GH_FAKE_DIR/prs/$(printf '%s' "$1" | tr / _)"
}

control_branch() {
  g branch issue-9 main
  g push -q origin issue-9
  pr issue-9 MERGED "$(git -C "$REPO" rev-parse main)"
}
control_lines() { printf '%s\n' 'DELETED: ブランチ issue-9' 'DELETED: origin/issue-9'; }

live_process() {
  echo "${2:-claude}" >"$PS_FAKE_DIR/$1"
}

feat_spec_owner() {
  printf '%s\t%s\n' "$2" "${3:-claude}" >"$(git -C "$1" rev-parse --absolute-git-dir)/dev-feat-spec-owner"
}

run_in() {
  if [ "$(command -v gh)" != "$T/bin/gh" ]; then
    echo "gh が偽物を指していない: $(command -v gh)。テストを止める" >&2
    exit 99
  fi
  (cd "$1" && ${SH:-sh} "$SCRIPT" >"$T/out.txt" 2>"$T/err.txt")
  echo $? >"$T/rc.txt"
}
run() { run_in "$REPO"; }

has_branch() { git -C "$REPO" show-ref --verify --quiet "refs/heads/$1" && echo yes || echo no; }
has_remote_branch() { git -C "$T/origin.git" show-ref --verify --quiet "refs/heads/$1" && echo yes || echo no; }
has_dir() { [ -d "$1" ] && echo yes || echo no; }

test_merged_issue_branch_is_removed_everywhere() {
  setup
  branch_in_worktree issue-5 "$WTS/issue-5"
  pr issue-5 MERGED "$SHA"
  run
  assert_eq 0 "$(cat "$T/rc.txt")"
  printf '%s\n' "REMOVED: worktree $WTS/issue-5" 'DELETED: ブランチ issue-5' 'DELETED: origin/issue-5' >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq no "$(has_dir "$WTS/issue-5")"
  assert_eq no "$(has_branch issue-5)"
  assert_eq no "$(has_remote_branch issue-5)"
}

test_branch_with_open_pr_is_untouched() {
  setup
  control_branch
  branch_in_worktree issue-5 "$WTS/issue-5"
  pr issue-5 MERGED "$SHA"
  pr issue-5 OPEN "$SHA"
  run
  assert_eq 0 "$(cat "$T/rc.txt")"
  control_lines >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq yes "$(has_dir "$WTS/issue-5")"
  assert_eq yes "$(has_branch issue-5)"
  assert_eq yes "$(has_remote_branch issue-5)"
}

test_branch_with_only_closed_pr_is_untouched() {
  setup
  control_branch
  branch_in_worktree issue-5 "$WTS/issue-5"
  pr issue-5 CLOSED "$SHA"
  run
  control_lines >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq yes "$(has_branch issue-5)"
  assert_eq yes "$(has_remote_branch issue-5)"
}

test_merged_pr_from_fork_is_ignored() {
  setup
  control_branch
  branch_in_worktree issue-5 "$WTS/issue-5"
  pr issue-5 MERGED "$SHA" someone
  run
  control_lines >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq yes "$(has_branch issue-5)"
}

test_local_commits_after_merge_are_kept() {
  setup
  branch_in_worktree issue-5 "$WTS/issue-5"
  pr issue-5 MERGED "$SHA"
  gw "$WTS/issue-5" commit -q --allow-empty -m 'after merge'
  run
  printf '%s\n' "KEPT: worktree $WTS/issue-5 (PR に無いコミットがある)" \
    "KEPT: ブランチ issue-5 ($WTS/issue-5 で checkout している)" 'DELETED: origin/issue-5' >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq yes "$(has_branch issue-5)"
  assert_eq no "$(has_remote_branch issue-5)"
}

test_branch_without_worktree_with_local_commits_is_kept() {
  setup
  branch_in_worktree issue-5 "$WTS/issue-5"
  pr issue-5 MERGED "$SHA"
  g worktree remove "$WTS/issue-5"
  g switch -q issue-5
  g commit -q --allow-empty -m 'after merge'
  g switch -q main
  run
  printf '%s\n' 'KEPT: ブランチ issue-5 (PR に無いコミットがある)' 'DELETED: origin/issue-5' >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq yes "$(has_branch issue-5)"
}

test_remote_commits_after_merge_are_kept() {
  setup
  branch_in_worktree issue-5 "$WTS/issue-5"
  pr issue-5 MERGED "$SHA"
  gw "$WTS/issue-5" commit -q --allow-empty -m 'pushed after merge'
  gw "$WTS/issue-5" push -q origin issue-5
  gw "$WTS/issue-5" reset -q --hard "$SHA"
  run
  printf '%s\n' "REMOVED: worktree $WTS/issue-5" 'DELETED: ブランチ issue-5' \
    'KEPT: origin/issue-5 (PR に無いコミットがある)' >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq yes "$(has_remote_branch issue-5)"
}

test_worktree_with_untracked_file_is_kept() {
  setup
  branch_in_worktree issue-5 "$WTS/issue-5"
  pr issue-5 MERGED "$SHA"
  touch "$WTS/issue-5/left.txt"
  run
  printf '%s\n' "KEPT: worktree $WTS/issue-5 (未コミットの変更か、追跡していないファイルがある)" \
    "KEPT: ブランチ issue-5 ($WTS/issue-5 で checkout している)" 'DELETED: origin/issue-5' >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  [ -f "$WTS/issue-5/left.txt" ] || { echo '    追跡していないファイルが消えた'; CASE_FAILED=1; }
}

test_issue_claimed_by_live_session_is_untouched() {
  setup
  branch_in_worktree issue-5 "$WTS/issue-5"
  pr issue-5 MERGED "$SHA"
  mkdir -p "$REPO/.git/dev-impl-claims"
  printf '4242\tsid-other\n' >"$REPO/.git/dev-impl-claims/5"
  live_process 4242
  run
  printf '%s\n' 'KEPT: issue-5 (動いている別のセッションが担当している: sid-other)' >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq yes "$(has_dir "$WTS/issue-5")"
  assert_eq yes "$(has_remote_branch issue-5)"
}

test_running_worktree_is_never_removed() {
  setup
  branch_in_worktree issue-5 "$WTS/issue-5"
  pr issue-5 MERGED "$SHA"
  run_in "$WTS/issue-5"
  printf '%s\n' "KEPT: ブランチ issue-5 ($WTS/issue-5 で checkout している)" 'DELETED: origin/issue-5' >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq yes "$(has_dir "$WTS/issue-5")"
  assert_eq yes "$(has_branch issue-5)"
}

test_unverifiable_pr_keeps_branch() {
  setup
  branch_in_worktree issue-5 "$WTS/issue-5"
  touch "$GH_FAKE_DIR/pr_list_fail"
  run
  assert_eq 0 "$(cat "$T/rc.txt")"
  printf '%s\n' 'KEPT: issue-5 (PR を確かめられない)' >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq yes "$(has_branch issue-5)"
}

test_merged_design_branch_is_deleted() {
  setup
  g branch design/issue-7 main
  g push -q origin design/issue-7
  pr design/issue-7 MERGED "$(git -C "$REPO" rev-parse main)"
  run
  printf '%s\n' 'DELETED: ブランチ design/issue-7' 'DELETED: origin/design/issue-7' >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq no "$(has_branch design/issue-7)"
  assert_eq no "$(has_remote_branch design/issue-7)"
}

test_feat_spec_worktree_is_removed_only_when_owner_is_gone() {
  setup
  g worktree add -q --detach "$WTS/dev-feat-spec-1" main
  g worktree add -q --detach "$WTS/dev-feat-spec-2" main
  g worktree add -q --detach "$WTS/dev-feat-spec-3" main
  feat_spec_owner "$WTS/dev-feat-spec-1" 111 codex
  feat_spec_owner "$WTS/dev-feat-spec-2" 222 codex
  feat_spec_owner "$WTS/dev-feat-spec-3" 444 codex
  live_process 222 codex
  live_process 444 zsh
  run
  printf '%s\n' "REMOVED: worktree $WTS/dev-feat-spec-1" "REMOVED: worktree $WTS/dev-feat-spec-3" >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq yes "$(has_dir "$WTS/dev-feat-spec-2")"
}

test_feat_spec_worktree_with_unpushed_commit_is_kept() {
  setup
  g worktree add -q --detach "$WTS/dev-feat-spec-1" main
  feat_spec_owner "$WTS/dev-feat-spec-1" 111
  gw "$WTS/dev-feat-spec-1" commit -q --allow-empty -m unpushed
  run
  printf '%s\n' "KEPT: worktree $WTS/dev-feat-spec-1 (push していないか、ブランチの消えたコミットがある)" >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq yes "$(has_dir "$WTS/dev-feat-spec-1")"
}

test_feat_spec_worktree_on_merged_branch_without_remote_is_removed() {
  setup
  g worktree add -q -b design/issue-7 "$WTS/dev-feat-spec-1" main
  feat_spec_owner "$WTS/dev-feat-spec-1" 111
  gw "$WTS/dev-feat-spec-1" commit -q --allow-empty -m design
  pr design/issue-7 MERGED "$(git -C "$WTS/dev-feat-spec-1" rev-parse HEAD)"
  run
  printf '%s\n' "REMOVED: worktree $WTS/dev-feat-spec-1" 'DELETED: ブランチ design/issue-7' >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq no "$(has_branch design/issue-7)"
}

test_claimed_issue_without_merge_is_silent() {
  setup
  control_branch
  branch_in_worktree issue-5 "$WTS/issue-5"
  pr issue-5 OPEN "$SHA"
  mkdir -p "$REPO/.git/dev-impl-claims"
  printf '4242\tsid-other\n' >"$REPO/.git/dev-impl-claims/5"
  live_process 4242
  run
  control_lines >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
}

test_remote_pushed_after_comparison_is_kept() {
  setup
  branch_in_worktree issue-5 "$WTS/issue-5"
  pr issue-5 MERGED "$SHA"
  git clone -q "$T/origin.git" "$T/other"
  git -C "$T/other" switch -q issue-5
  git -C "$T/other" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m late
  printf 'git -C "%s" push -q origin issue-5 && rm -f "%s"\n' "$T/other" "$GH_FAKE_DIR/on_pr_list" >"$GH_FAKE_DIR/on_pr_list"
  run
  printf '%s\n' "REMOVED: worktree $WTS/issue-5" 'DELETED: ブランチ issue-5' \
    "KEPT: origin/issue-5 (消せない: error: failed to push some refs to '$T/origin.git')" >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq yes "$(has_remote_branch issue-5)"
}

test_worktrees_outside_targets_are_untouched() {
  setup
  control_branch
  g worktree add -q -b worktree-foo "$WTS/foo" main
  g push -q origin worktree-foo
  branch_in_worktree issue-5 "$T/elsewhere/issue-5"
  pr issue-5 MERGED "$SHA"
  run
  printf '%s\n' "KEPT: ブランチ issue-5 ($T/elsewhere/issue-5 で checkout している)" 'DELETED: origin/issue-5' >"$T/exp.txt"
  control_lines >>"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq yes "$(has_dir "$WTS/foo")"
  assert_eq yes "$(has_dir "$T/elsewhere/issue-5")"
}

test_feat_spec_worktree_of_own_session_is_removed() {
  setup
  g worktree add -q --detach "$WTS/dev-feat-spec-1" main
  feat_spec_owner "$WTS/dev-feat-spec-1" 333 codex
  live_process 333 codex
  live_process 600 zsh
  echo 333 >"$PS_FAKE_DIR/600.ppid"
  AGENT_PROCESS_FROM=600
  export AGENT_PROCESS_FROM
  run
  printf '%s\n' "REMOVED: worktree $WTS/dev-feat-spec-1" >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
}

test_feat_spec_worktree_without_owner_is_kept() {
  setup
  g worktree add -q --detach "$WTS/dev-feat-spec-1" main
  run
  printf '%s\n' "KEPT: worktree $WTS/dev-feat-spec-1 (作ったセッションが分からない)" >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq yes "$(has_dir "$WTS/dev-feat-spec-1")"
}

test_feat_spec_worktree_is_kept_when_ps_is_denied() {
  setup
  g worktree add -q --detach "$WTS/dev-feat-spec-1" main
  feat_spec_owner "$WTS/dev-feat-spec-1" 111 codex
  touch "$PS_FAKE_DIR/deny"
  run
  printf '%s\n' "KEPT: worktree $WTS/dev-feat-spec-1 (作ったセッションが動いているかを確かめられない)" >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/out.txt"
  assert_eq yes "$(has_dir "$WTS/dev-feat-spec-1")"
}

run_tests
