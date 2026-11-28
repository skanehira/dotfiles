# shellcheck shell=sh
# 担当の印の置き場所。git リポジトリの外では空
claims_dir() {
  common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 0
  printf '%s/dev-impl-claims\n' "$common"
}

# 印の pid のプロセスが動いていて、Claude Code のものか。実行ファイル名 (comm) の先頭の語で見る。
# コマンドライン全体で見ないのは、Claude Code が起動したシェルもコマンドラインに ~/.claude/ を含むため
claim_alive() {
  comm=$(ps -p "$1" -o comm= 2>/dev/null) || return 1
  comm=${comm%% *}
  [ "${comm##*/}" = claude ]
}

# 印のファイルを読み、CLAIM_PID と CLAIM_SID に入れる。読めない・pid が数でなければ失敗
# shellcheck disable=SC2034 # CLAIM_SID は読み込んだ側が使う
read_claim() {
  CLAIM_PID=""
  CLAIM_SID=""
  IFS=$(printf '\t') read -r CLAIM_PID CLAIM_SID <"$1" 2>/dev/null
  case $CLAIM_PID in '' | *[!0-9]*) return 1 ;; esac
}

# 動いている別のセッションの印か (持ち主は CLAIM_SID に入る)
held_by_other() {
  read_claim "$1" || return 1
  [ "$CLAIM_PID" != "${CLAUDE_PID:-}" ] && claim_alive "$CLAIM_PID"
}
