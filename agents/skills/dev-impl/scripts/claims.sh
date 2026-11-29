# shellcheck shell=sh
# 担当の印の置き場所。git リポジトリの外では空
claims_dir() {
  common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 0
  printf '%s/dev-impl-claims\n' "$common"
}

# 印の pid のプロセスが動いていて、Claude Code のものか。実行ファイル名 (comm) の先頭の語で見る。
# コマンドライン全体で見ないのは、Claude Code が起動したシェルもコマンドラインに ~/.claude/ を含むため
claim_alive() {
  [ "$(process_state "$1" claude)" = alive ]
}

process_state() {
  comm=$(ps -p "$1" -o comm= 2>/dev/null)
  case $? in
    0) ;;
    1) echo dead && return 0 ;;
    *) echo unknown && return 0 ;;
  esac
  comm=${comm%% *}
  if [ "${comm##*/}" = "$2" ]; then echo alive; else echo dead; fi
}

# エージェントはツールの呼び出しごとにシェルを起動するので、シェルより上の最初のエージェントがセッションのプロセスになる
agent_process() {
  ap=${AGENT_PROCESS_FROM:-$$}
  ai=0
  while [ "$ai" -lt 32 ]; do
    comm=$(ps -p "$ap" -o comm= 2>/dev/null) || return 1
    comm=${comm%% *}
    case ${comm##*/} in
      claude | codex | opencode)
        printf '%s\t%s\n' "$ap" "${comm##*/}"
        return 0
        ;;
    esac
    ap=$(ps -p "$ap" -o ppid= 2>/dev/null | tr -d ' ')
    case $ap in '' | 0 | 1 | *[!0-9]*) return 1 ;; esac
    ai=$((ai + 1))
  done
  return 1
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
