#!/bin/sh
# /dev-feat-spec の worktree に、作ったセッションの印を書く。cleanup.sh は、印のセッションが動いている間は消さない。
#
# 使い方: sh mark-owner.sh <worktree のパス>
#   エージェント (Claude Code・Codex・OpenCode) のツールの呼び出しから実行する。
#   親のプロセスを辿って最初に見つかった claude・codex・opencode のプロセスを、
#   worktree の git ディレクトリの dev-feat-spec-owner に「pid<TAB>名前」で書く
#
# 終了コード: 0 書いた / 1 引数の誤り・worktree ではない /
#   2 エージェントのプロセスが見つからない (ps を実行できない sandbox を含む)。印は書かない
#
# POSIX の sh で書く (macOS の sh と Ubuntu の dash で動かすため。bash だけの書き方を使わない)。
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=../../dev-spec/scripts/lib.sh
. "$HERE/../../dev-spec/scripts/lib.sh"
# shellcheck source=claims.sh
. "$HERE/claims.sh"

[ $# -eq 1 ] || die 1 "使い方: sh mark-owner.sh <worktree のパス>"
git_dir=$(git -C "$1" rev-parse --absolute-git-dir 2>/dev/null) || die 1 "worktree ではない: $1"
agent=$(agent_process) ||
  die 2 "エージェントのプロセス (claude・codex・opencode) が見つからないので、作ったセッションの印を書けない。この worktree は、終わった後に cleanup.sh が消さない"
printf '%s\n' "$agent" >"$git_dir/dev-feat-spec-owner"
