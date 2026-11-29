#!/bin/sh
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SCRIPT="$HERE/../mark-owner.sh"
# shellcheck source=../../../dev-spec/scripts/tests/assert.sh
. "$HERE/../../../dev-spec/scripts/tests/assert.sh"

setup() {
  T=$(cd "$T" && pwd -P)
  export PS_FAKE_DIR="$T/ps"
  mkdir -p "$PS_FAKE_DIR" "$T/bin"
  ln -s "$HERE/fake/ps" "$T/bin/ps"
  PATH="$T/bin:$PATH"
  export PATH
  git init -q -b main "$T/repo"
  git -C "$T/repo" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m init
  WT="$T/repo/.claude/worktrees/dev-feat-spec-1"
  git -C "$T/repo" worktree add -q --detach "$WT" main
  OWNER_FILE="$(git -C "$WT" rev-parse --absolute-git-dir)/dev-feat-spec-owner"
}

process() {
  echo "$2" >"$PS_FAKE_DIR/$1"
  [ $# -lt 3 ] || echo "$3" >"$PS_FAKE_DIR/$1.ppid"
}

run() {
  AGENT_PROCESS_FROM=500 ${SH:-sh} "$SCRIPT" "$@" >"$T/out.txt" 2>"$T/err.txt"
  echo $? >"$T/rc.txt"
}

test_writes_nearest_agent_process() {
  setup
  process 500 sh 450
  process 450 /bin/zsh 400
  process 400 codex 300
  process 300 claude 1
  run "$WT"
  assert_eq 0 "$(cat "$T/rc.txt")"
  printf '400\tcodex\n' >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$OWNER_FILE"
}

test_agent_name_is_taken_from_full_path() {
  setup
  process 500 sh 400
  process 400 /opt/homebrew/bin/opencode 1
  run "$WT"
  printf '400\topencode\n' >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$OWNER_FILE"
}

test_without_agent_writes_nothing() {
  setup
  process 500 sh 450
  process 450 /bin/zsh 1
  run "$WT"
  assert_eq 2 "$(cat "$T/rc.txt")"
  printf '%s\n' 'エージェントのプロセス (claude・codex・opencode) が見つからないので、作ったセッションの印を書けない。この worktree は、終わった後に cleanup.sh が消さない' >"$T/exp.txt"
  assert_file_eq "$T/exp.txt" "$T/err.txt"
  [ ! -e "$OWNER_FILE" ] || { echo '    印が書かれた'; CASE_FAILED=1; }
}

test_denied_ps_writes_nothing() {
  setup
  process 500 sh 400
  process 400 codex 1
  touch "$PS_FAKE_DIR/deny"
  run "$WT"
  assert_eq 2 "$(cat "$T/rc.txt")"
  [ ! -e "$OWNER_FILE" ] || { echo '    印が書かれた'; CASE_FAILED=1; }
}

run_tests
