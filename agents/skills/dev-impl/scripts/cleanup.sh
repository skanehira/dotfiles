#!/bin/sh
# dev-impl と dev-feat-spec が残した worktree とブランチのうち、作業の終わったものを消す。
# 規則の正本は dev-impl の SKILL.md「Step 3: 終了処理」の後片付け。
#
# 使い方: sh cleanup.sh
#   clone の中 (clone の直下か、セッションが動いている worktree) で実行する。
#   実行した場所の作業ツリーと、そこで checkout しているブランチには触れない
#
# 対象:
#   ブランチ issue-<番号> (dev-impl) と design/issue-<番号> (dev-feat-spec)。手元と origin の両方
#   .claude/worktrees/ の下の worktree のうち、名前が issue-<番号> と dev-feat-spec-<時刻> のもの
#
# 消す条件 (merge 済みのブランチ: 同じ持ち主のリポジトリからの merge 済みの PR があり、open の PR が無いブランチ):
#   ブランチ: merge 済みのブランチで、先頭のコミットが merge 済みの PR の HEAD と同じ (squash merge では
#     デフォルトブランチから辿れないので、PR の HEAD と比べる)。手元と origin を別々に判定する。
#     origin のブランチは、比べた先頭のままのときだけ消す (--force-with-lease)
#   issue-<番号> の worktree: merge 済みのブランチを checkout していて、HEAD が PR の HEAD と同じで、
#     未コミットの変更も追跡していないファイルも無い (--force を使わない)
#   dev-feat-spec-<時刻> の worktree: 作ったセッション (worktree の git ディレクトリの dev-feat-spec-owner に
#     mark-owner.sh が書いた pid と名前) が、動いていないか、実行したセッション自身である。印の無い worktree と、
#     ps を実行できず動いているかを確かめられない worktree は消さない。
#     未コミットの変更も追跡していないファイルも無く、HEAD が merge 済みの PR の HEAD か、
#     origin のどれかのブランチから辿れる
#   動いている別の Claude Code のセッションが担当の印 (claims.sh) を持つ issue-<番号> は、どれも触らない
#
# 標準出力 (1 行に 1 件):
#   REMOVED: worktree <パス> / DELETED: ブランチ <名前> / DELETED: origin/<名前>
#   KEPT: <対象> (<理由>)   消す候補なのに消さなかったもの。候補は、merge 済みのブランチとその worktree と、
#                          動いているセッションのものでない dev-feat-spec の worktree。作業中・駐車中のもの
#                          (open の PR がある・merge 済みの PR が無い) は出さない
#
# 終了コード: 0 (消せなかったものがあっても 0。KEPT の行で知らせる) / 1 引数の誤り・git のリポジトリの外・
#   GitHub のリポジトリを決められない・origin を fetch できない
#
# POSIX の sh で書く (macOS の sh と Ubuntu の dash で動かすため。bash だけの書き方を使わない)。
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SPEC="$HERE/../../dev-spec/scripts"
# shellcheck source=../../dev-spec/scripts/lib.sh
. "$SPEC/lib.sh"
# shellcheck source=claims.sh
. "$HERE/claims.sh"

[ $# -eq 0 ] || die 1 "使い方: sh cleanup.sh (引数は取らない)"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/cleanup.XXXXXX") || die 1 "一時ディレクトリを作れない"
trap 'rm -rf "$TMP"' EXIT
TAB=$(printf '\t')

TOPLEVEL=$(git rev-parse --show-toplevel 2>/dev/null) || die 1 "git のリポジトリの中で実行する"
REPO_DIR=$(cd "$TOPLEVEL" && pwd -P) || die 1 "作業ツリーを決められない"
REPO=$(gh repo view --json nameWithOwner -q .nameWithOwner </dev/null) || die 1 "GitHub のリポジトリを決められない"
OWNER=${REPO%%/*}
git -C "$REPO_DIR" worktree prune
git -C "$REPO_DIR" fetch -q --prune origin || die 1 "origin を fetch できない"
SELF_PID=$(agent_process | cut -f 1)

target_number() {
  n=${1#design/}
  case $n in issue-*) n=${n#issue-} ;; *) return 1 ;; esac
  case $n in '' | *[!0-9]*) return 1 ;; esac
  printf '%s\n' "$n"
}

git -C "$REPO_DIR" for-each-ref --format='%(refname)' refs/heads/ refs/remotes/origin/ |
  sed -n -e 's#^refs/heads/##p' -e 's#^refs/remotes/origin/##p' | sort -u >"$TMP/refs.txt"
: >"$TMP/merged.tsv"
while IFS= read -r name <&3; do
  n=$(target_number "$name") || continue
  if ! gh pr list --repo "$REPO" --head "$name" --state all --limit 100 \
    --json state,headRefOid,headRepositoryOwner \
    --jq '.[] | [.state, .headRefOid, .headRepositoryOwner.login] | @tsv' </dev/null >"$TMP/prs.tsv" 2>/dev/null; then
    echo "KEPT: $name (PR を確かめられない)"
    continue
  fi
  awk -F '\t' -v owner="$OWNER" -v name="$name" '
    $3 != owner { next }
    $1 == "OPEN" { open = 1 }
    $1 == "MERGED" { heads = heads " " $2 }
    END { if (!open && heads != "") print name "\t" heads " " }
  ' "$TMP/prs.tsv" >"$TMP/line.tsv"
  [ -s "$TMP/line.tsv" ] || continue
  if [ "$name" = "issue-$n" ] && dir=$(claims_dir) && [ -n "$dir" ] && held_by_other "$dir/$n"; then
    echo "KEPT: $name (動いている別のセッションが担当している: $CLAIM_SID)"
    continue
  fi
  cat "$TMP/line.tsv" >>"$TMP/merged.tsv"
done 3<"$TMP/refs.txt"

merged_heads() {
  awk -F '\t' -v name="$1" '$1 == name { print $2; found = 1 } END { exit !found }' "$TMP/merged.tsv"
}
is_merged_head() {
  heads=$(merged_heads "$1") || return 1
  case $heads in *" $2 "*) return 0 ;; *) return 1 ;; esac
}

worktrees() {
  git -C "$REPO_DIR" worktree list --porcelain | awk -v OFS='\t' '
    function flush() { if (p != "") print p, h, b; p = ""; h = ""; b = "" }
    /^worktree / { flush(); p = substr($0, 10) }
    /^HEAD / { h = $2 }
    /^branch / { b = substr($2, 12) }
    END { flush() }
  '
}

worktrees >"$TMP/worktrees.tsv"
while IFS=$TAB read -r path head branch <&3; do
  case $path in */.claude/worktrees/*) ;; *) continue ;; esac
  real=$(cd "$path" 2>/dev/null && pwd -P) || continue
  case $REPO_DIR/ in "$real"/*) continue ;; esac
  base=${path##*/}
  case $base in
    issue-*)
      [ "$branch" = "$base" ] || continue
      merged_heads "$branch" >/dev/null || continue
      ;;
    dev-feat-spec-*)
      owner=""
      owner_name=""
      IFS=$TAB read -r owner owner_name <"$(git -C "$path" rev-parse --absolute-git-dir 2>/dev/null)/dev-feat-spec-owner" 2>/dev/null
      case $owner:$owner_name in
        [0-9]*:claude | [0-9]*:codex | [0-9]*:opencode) ;;
        *)
          echo "KEPT: worktree $path (作ったセッションが分からない)"
          continue
          ;;
      esac
      if [ "$owner" != "$SELF_PID" ]; then
        case $(process_state "$owner" "$owner_name") in
          alive) continue ;;
          unknown)
            echo "KEPT: worktree $path (作ったセッションが動いているかを確かめられない)"
            continue
            ;;
        esac
      fi
      ;;
    *) continue ;;
  esac
  if [ -n "$(git -C "$path" status --porcelain 2>/dev/null || echo unknown)" ]; then
    echo "KEPT: worktree $path (未コミットの変更か、追跡していないファイルがある)"
    continue
  fi
  if [ -n "$branch" ] && is_merged_head "$branch" "$head"; then
    :
  elif [ "${base%%-*}" = issue ]; then
    echo "KEPT: worktree $path (PR に無いコミットがある)"
    continue
  elif [ -n "$(git -C "$path" rev-list -n 1 HEAD --not --remotes 2>/dev/null || echo unknown)" ]; then
    echo "KEPT: worktree $path (push していないか、ブランチの消えたコミットがある)"
    continue
  fi
  if git -C "$REPO_DIR" worktree remove "$path" 2>"$TMP/err.txt"; then
    echo "REMOVED: worktree $path"
  else
    echo "KEPT: worktree $path (消せない: $(tail -n 1 "$TMP/err.txt"))"
  fi
done 3<"$TMP/worktrees.tsv"

worktrees >"$TMP/worktrees.tsv"
while IFS=$TAB read -r name heads <&3; do
  if tip=$(git -C "$REPO_DIR" rev-parse -q --verify "refs/heads/$name"); then
    at=$(awk -F '\t' -v b="$name" '$3 == b { print $1; exit }' "$TMP/worktrees.tsv")
    if [ -n "$at" ]; then
      echo "KEPT: ブランチ $name ($at で checkout している)"
    elif ! is_merged_head "$name" "$tip"; then
      echo "KEPT: ブランチ $name (PR に無いコミットがある)"
    elif git -C "$REPO_DIR" branch -q -D "$name" 2>"$TMP/err.txt"; then
      echo "DELETED: ブランチ $name"
    else
      echo "KEPT: ブランチ $name (消せない: $(tail -n 1 "$TMP/err.txt"))"
    fi
  fi
  if tip=$(git -C "$REPO_DIR" rev-parse -q --verify "refs/remotes/origin/$name"); then
    if ! is_merged_head "$name" "$tip"; then
      echo "KEPT: origin/$name (PR に無いコミットがある)"
    elif git -C "$REPO_DIR" push -q --force-with-lease="refs/heads/$name:$tip" origin --delete "$name" 2>"$TMP/err.txt"; then
      echo "DELETED: origin/$name"
    else
      echo "KEPT: origin/$name (消せない: $(tail -n 1 "$TMP/err.txt"))"
    fi
  fi
done 3<"$TMP/merged.tsv"
exit 0
