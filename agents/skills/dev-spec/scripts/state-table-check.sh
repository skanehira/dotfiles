#!/bin/sh
# 機能設計書の「部品と設計手法」の表と、状態機械の「状態 × 出来事」の表を検査する。
# 書き方の正本は ~/.claude/skills/dev-spec/references/design-methods.md。
#
# 使い方: sh state-table-check.sh <docs/design のディレクトリ> [機能設計書...]
#   機能設計書を渡さなければ、<docs/design>/features/*.md をすべて検査する。
#   出来事の一覧は <docs/design>/EVENTS.md から読む。
#
# 出力: 問題 1 件につき 1 行。問題が無ければ何も出さない
# 終了コード: 0 問題なし / 1 問題あり / 2 使い方の誤り
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

[ $# -ge 1 ] && [ -d "$1/features" ] || die 2 "使い方: sh state-table-check.sh <docs/design のディレクトリ> [機能設計書...]"
DIR=$1
shift
[ $# -gt 0 ] || set -- "$DIR"/features/*.md
EVENTS="$DIR/EVENTS.md"
[ -f "$EVENTS" ] || EVENTS=""

# LC_ALL=C (lib.sh) の下では全角の文字は複数バイトになるので、全角の空白とコロンは
# 文字クラスではなく選択 (|) で書く
check() {
  awk -v evfile="$EVENTS" '
    function trim(s) { sub(/^([ \t]|　)+/, "", s); sub(/([ \t]|　)+$/, "", s); return s }
    function problem(msg) { print msg }
    function at() { return FILENAME ":" FNR ": " }
    function col(name,    i, n, c) {
      n = split($0, c, "|")
      for (i = 2; i < n; i++) if (trim(c[i]) == name) return i
      return 0
    }
    function after_colon(s, head) {
      sub("^" head "([ \t]|　)*(:|：)", "", s)
      return trim(s)
    }
    BEGIN {
      split("状態機械 デシジョンテーブル 不変条件 シーケンス 契約 なし", m, " ")
      for (i in m) method[m[i]] = 1
      nev = 0
      if (evfile != "") {
        ecol = 0; dcol = 0
        while ((getline line < evfile) > 0) {
          if (line !~ /^\|/) { ecol = 0; continue }
          n = split(line, c, "|")
          if (!ecol) {
            for (i = 2; i < n; i++) {
              if (trim(c[i]) == "出来事") ecol = i
              if (trim(c[i]) == "既定の結果") dcol = i
            }
            continue
          }
          if (line ~ /^\|[ \t:|-]+$/) continue
          e = trim(c[ecol])
          if (e == "" || (e in isev)) continue
          isev[e] = 1; evs[++nev] = e
          if (dcol) dflt[e] = trim(c[dcol])
        }
      }
    }
    /^## / { inmeth = ($0 ~ /^## 部品と設計手法([ \t]|　)*$/); cur = ""; intable = 0; next }
    /^### / {
      inmeth = 0; cur = ""; intable = 0
      if ($0 ~ /^### 状態機械([ \t]|　)*(:|：)/) {
        cur = after_colon(substr($0, 5), "状態機械")
        if (!(cur in hastable)) { hastable[cur] = 1; torder[++nt] = cur }
      }
      next
    }
    !/^\|/ { intable = 0 }
    inmeth && /^\|/ {
      if (!intable) {
        intable = 1
        pcol = col("部品"); ccol = col("選んだ手法"); rcol = col("選ばなかった手法と理由")
        active = (pcol && ccol && rcol)
        if (active) hasmeth = 1
        next
      }
      if (!active || $0 ~ /^\|[ \t:|-]+$/) next
      split($0, c, "|")
      part = trim(c[pcol]); chosen = c[ccol]; reason = trim(c[rcol])
      if (part == "") next
      if (!(part in listed)) { listed[part] = 1; porder[++np] = part }
      gsub(/、/, ",", chosen)
      k = split(chosen, ms, ","); nm = 0
      for (i = 1; i <= k; i++) {
        mm = trim(ms[i])
        if (mm == "") continue
        nm++
        if (!(mm in method)) problem(at() part ": 手法「" mm "」は design-methods.md の手法に無い")
        if (mm == "状態機械") sm[part] = 1
      }
      if (!nm) problem(at() part ": 「選んだ手法」が空")
      if (reason == "") problem(at() part ": 「選ばなかった手法と理由」が空")
      next
    }
    cur != "" && /^状態([ \t]|　)*(:|：)/ {
      s = after_colon($0, "状態"); gsub(/、/, ",", s)
      k = split(s, ss, ",")
      for (i = 1; i <= k; i++) {
        x = trim(ss[i])
        if (x != "" && !((cur, x) in isst)) { isst[cur, x] = 1; st[cur, ++ns[cur]] = x }
      }
      next
    }
    cur != "" && /^\|/ {
      if (!intable) { intable = 1; scol = col("状態"); vcol = col("出来事"); xcol = col("結果"); next }
      if ($0 ~ /^\|[ \t:|-]+$/) next
      if (!scol || !vcol || !xcol || (cur in broken)) next
      if (!ns[cur]) { problem(at() cur ": 「状態:」の行が表より前に無い"); broken[cur] = 1; next }
      split($0, c, "|")
      sc = trim(c[scol]); ev = trim(c[vcol]); res = trim(c[xcol])
      ok = 1
      if (evfile != "" && !(ev in isev)) { problem(at() cur ": 出来事「" ev "」が " evfile " に無い"); ok = 0 }
      k = 0
      if (sc == "*") {
        for (i = 1; i <= ns[cur]; i++) targets[++k] = st[cur, i]
      } else {
        s = sc; gsub(/、/, ",", s)
        n = split(s, ss, ",")
        for (i = 1; i <= n; i++) {
          x = trim(ss[i])
          if (!((cur, x) in isst)) { problem(at() cur ": 状態「" x "」が「状態:」の行に無い"); ok = 0 }
          else targets[++k] = x
        }
      }
      if (res == "") problem(at() cur ": 結果が空")
      else if (res ~ /^起きない/) {
        if (res !~ /^起きない([ \t]|　)*(:|：)/ || after_colon(res, "起きない") == "")
          problem(at() cur ": 「起きない」に理由が無い (「起きない: <理由>」と書く)")
      } else if (res ~ /^既定/) {
        if (evfile != "" && (ev in isev) && dflt[ev] == "") problem(at() cur ": 出来事「" ev "」に既定の結果が無いのに「既定」と書いている")
        else if (res !~ /^既定([ \t]|　)*(:|：)/) problem(at() cur ": 「既定」の後に移る先の状態を書く (「既定: <状態>」)")
        else {
          to = after_colon(res, "既定")
          if (to != "そのまま" && !((cur, to) in isst)) problem(at() cur ": 「既定:」の後の状態「" to "」が「状態:」の行に無い")
        }
      }
      if (ok) for (i = 1; i <= k; i++) seen[cur, targets[i], ev]++
      next
    }
    END {
      if (!hasmeth) { problem(FILENAME ": 「部品と設計手法」の表が無い"); exit }
      for (i = 1; i <= np; i++) {
        p = porder[i]
        if ((p in sm) && !(p in hastable)) problem(FILENAME ": " p ": 状態機械を選んだのに「### 状態機械: " p "」の節が無い")
      }
      for (t = 1; t <= nt; t++) {
        p = torder[t]
        if (!(p in listed)) problem(FILENAME ": " p ": 「部品と設計手法」の表に無い部品の状態機械がある")
        if (p in broken) continue
        if (evfile == "") { print "NOEVENTS"; continue }
        if (!ns[p]) { problem(FILENAME ": " p ": 「状態:」の行が無い"); continue }
        for (i = 1; i <= ns[p]; i++) for (j = 1; j <= nev; j++) {
          n = seen[p, st[p, i], evs[j]]
          if (n == 0) problem(FILENAME ": " p ": 状態「" st[p, i] "」と出来事「" evs[j] "」の組が無い")
          else if (n > 1) problem(FILENAME ": " p ": 状態「" st[p, i] "」と出来事「" evs[j] "」の組が " n " 回ある")
        }
      }
    }
  ' "$1"
}

TMP=$(mktemp)
trap 'rm -f "$TMP"' EXIT
for f in "$@"; do
  [ -f "$f" ] || die 2 "$f が無い"
  check "$f" >>"$TMP"
done
if grep -q '^NOEVENTS$' "$TMP"; then
  grep -v '^NOEVENTS$' "$TMP"
  printf '%s が無い (状態機械の表があるときは要る)\n' "$DIR/EVENTS.md"
  exit 1
fi
cat "$TMP"
[ -s "$TMP" ] && exit 1
exit 0
