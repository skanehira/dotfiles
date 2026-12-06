#!/bin/sh
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SCRIPT="$HERE/../state-table-check.sh"
# shellcheck source=assert.sh
. "$HERE/assert.sh"

events() {
  mkdir -p "$T/docs/design/features"
  {
    printf '# 出来事の一覧\n\n| 出来事 | 説明 | 既定の結果 |\n| --- | --- | --- |\n'
    printf '| 開く | 部品を開く | |\n'
    printf '| 閉じる | 部品を閉じる | |\n'
    printf '| 削除される | 対象がほかの経路で消える | 閉じて一覧へ戻る |\n'
  } >"$T/docs/design/EVENTS.md"
}

# feature <名前> <手法の表の行> <状態機械の節の本文 (無ければ空文字)>
feature() {
  {
    printf '# %s\n\n## 部品と設計手法\n\n' "$1"
    printf '| 部品 | 選んだ手法 | 選ばなかった手法と理由 |\n| --- | --- | --- |\n%s\n\n' "$2"
    if [ -n "$3" ]; then
      printf '## 状態機械\n\n%s\n\n' "$3"
    fi
    printf '## テスト方針\n\n| 受け入れ基準 | レベル |\n| --- | --- |\n| a | 単体 |\n'
  } >"$T/docs/design/features/$1.md"
}

MODAL='| モーダル | 状態機械 | デシジョンテーブル: 条件の組み合わせが無い |'

full_table() {
  printf '### 状態機械: モーダル\n\n状態: 閉じている, 開いている\n\n'
  printf '| 状態 | 出来事 | 結果 |\n| --- | --- | --- |\n'
  printf '| 閉じている | 開く | 開いている へ移る |\n'
  printf '| 開いている | 開く | 起きない: すでに開いている |\n'
  printf '| 閉じている | 閉じる | 起きない: 閉じている |\n'
  printf '| 開いている | 閉じる | 閉じている へ移る |\n'
  printf '| * | 削除される | 既定: 閉じている |\n'
}

run() {
  CODE=0
  OUT=$(cd "$T" && ${SH:-sh} "$SCRIPT" "$@" 2>&1) || CODE=$?
}

test_passes_when_every_pair_appears_once() {
  events
  feature modal "$MODAL" "$(full_table)"
  run docs/design
  assert_eq "" "$OUT"
  assert_eq 0 "$CODE"
}

test_passes_when_no_method_needs_a_table() {
  events
  feature list '| 一覧 | なし | 状態機械: 状態を 1 つしか持たない |' ""
  run docs/design
  assert_eq "" "$OUT"
  assert_eq 0 "$CODE"
}

test_states_can_be_listed_with_comma() {
  events
  feature modal "$MODAL" "$(full_table | sed 's/^| \* | 削除される | 既定: 閉じている |$/| 閉じている、開いている | 削除される | 既定: 閉じている |/')"
  run docs/design
  assert_eq "" "$OUT"
  assert_eq 0 "$CODE"
}

test_reports_missing_pair() {
  events
  feature modal "$MODAL" "$(full_table | grep -v '^| 開いている | 閉じる ')"
  run docs/design
  assert_eq 'docs/design/features/modal.md: モーダル: 状態「開いている」と出来事「閉じる」の組が無い' "$OUT"
  assert_eq 1 "$CODE"
}

test_reports_pair_written_twice() {
  events
  feature modal "$MODAL" "$(full_table; printf '| 開いている | 削除される | 閉じる |\n')"
  run docs/design
  assert_eq 'docs/design/features/modal.md: モーダル: 状態「開いている」と出来事「削除される」の組が 2 回ある' "$OUT"
  assert_eq 1 "$CODE"
}

test_reports_event_not_in_list() {
  events
  feature modal "$MODAL" "$(full_table; printf '| * | 跳ねる | 起きない: 跳ねない |\n')"
  run docs/design
  assert_eq 'docs/design/features/modal.md:22: モーダル: 出来事「跳ねる」が docs/design/EVENTS.md に無い' "$OUT"
  assert_eq 1 "$CODE"
}

test_reports_state_not_declared() {
  events
  feature modal "$MODAL" "$(full_table; printf '| 送信中 | 開く | 起きない: 送れない |\n')"
  run docs/design
  assert_eq 'docs/design/features/modal.md:22: モーダル: 状態「送信中」が「状態:」の行に無い' "$OUT"
  assert_eq 1 "$CODE"
}

test_reports_empty_result_and_reasonless_never() {
  events
  feature modal "$MODAL" "$(full_table | sed -e 's/^| 閉じている | 開く | .* |$/| 閉じている | 開く |  |/' -e 's/起きない: 閉じている/起きない/')"
  run docs/design
  assert_eq 'docs/design/features/modal.md:17: モーダル: 結果が空
docs/design/features/modal.md:19: モーダル: 「起きない」に理由が無い (「起きない: <理由>」と書く)' "$OUT"
  assert_eq 1 "$CODE"
}

test_reports_default_without_default_result() {
  events
  feature modal "$MODAL" "$(full_table | sed 's/^| 閉じている | 開く | .* |$/| 閉じている | 開く | 既定: 開いている |/')"
  run docs/design
  assert_eq 'docs/design/features/modal.md:17: モーダル: 出来事「開く」に既定の結果が無いのに「既定」と書いている' "$OUT"
  assert_eq 1 "$CODE"
}

test_reports_missing_method_section() {
  events
  printf '# x\n\n## テスト方針\n' >"$T/docs/design/features/x.md"
  run docs/design
  assert_eq 'docs/design/features/x.md: 「部品と設計手法」の表が無い' "$OUT"
  assert_eq 1 "$CODE"
}

test_reports_empty_reason_and_unknown_method() {
  events
  feature x '| 一覧 | 状態図 |  |' ""
  run docs/design
  assert_eq 'docs/design/features/x.md:7: 一覧: 手法「状態図」は design-methods.md の手法に無い
docs/design/features/x.md:7: 一覧: 「選ばなかった手法と理由」が空' "$OUT"
  assert_eq 1 "$CODE"
}

test_reports_state_machine_without_table() {
  events
  feature modal "$MODAL" ""
  run docs/design
  assert_eq 'docs/design/features/modal.md: モーダル: 状態機械を選んだのに「### 状態機械: モーダル」の節が無い' "$OUT"
  assert_eq 1 "$CODE"
}

test_reports_table_of_unlisted_part() {
  events
  feature modal '| 一覧 | なし | 状態機械: 状態を 1 つしか持たない |' "$(full_table)"
  run docs/design
  assert_eq 'docs/design/features/modal.md: モーダル: 「部品と設計手法」の表に無い部品の状態機械がある' "$OUT"
  assert_eq 1 "$CODE"
}

test_checks_only_given_files() {
  events
  feature modal "$MODAL" "$(full_table)"
  printf '# old\n' >"$T/docs/design/features/old.md"
  run docs/design docs/design/features/modal.md
  assert_eq "" "$OUT"
  assert_eq 0 "$CODE"
}

test_reports_missing_events_file_when_table_exists() {
  mkdir -p "$T/docs/design/features"
  feature modal "$MODAL" "$(full_table)"
  run docs/design
  assert_eq 'docs/design/EVENTS.md が無い (状態機械の表があるときは要る)' "$OUT"
  assert_eq 1 "$CODE"
}

test_usage_error() {
  mkdir -p "$T/x"
  run x
  assert_eq 2 "$CODE"
}

test_reports_methods_section_without_table() {
  events
  printf '# x\n\n## 部品と設計手法\n\n部品は 1 つ。\n' >"$T/docs/design/features/x.md"
  run docs/design
  assert_eq 'docs/design/features/x.md: 「部品と設計手法」の表が無い' "$OUT"
  assert_eq 1 "$CODE"
}

test_reports_methods_table_with_wrong_columns() {
  events
  feature x '| 一覧 | 状態機械 | なし |' "" 
  sed -i.bak 's/^| 部品 | 選んだ手法 | 選ばなかった手法と理由 |$/| 部品名 | 手法 | 理由 |/' "$T/docs/design/features/x.md"
  run docs/design
  assert_eq 'docs/design/features/x.md: 「部品と設計手法」の表が無い' "$OUT"
  assert_eq 1 "$CODE"
}

test_reports_empty_chosen_method() {
  events
  feature x '| 一覧 |  | 状態機械: 状態が無い |' ""
  run docs/design
  assert_eq 'docs/design/features/x.md:7: 一覧: 「選んだ手法」が空' "$OUT"
  assert_eq 1 "$CODE"
}

test_ignores_other_tables_in_methods_section() {
  events
  feature x '| 一覧 | なし | 状態機械: 状態を 1 つしか持たない |' ""
  printf '| 部品 | 約束 |\n| --- | --- |\n| パネル | 一意 |\n' >>"$T/docs/design/features/x.md"
  sed -i.bak 's/^## テスト方針$/## テスト方針 (後)/' "$T/docs/design/features/x.md"
  awk '{print} /^\| 一覧 \|/ {print ""; print "| 部品 | 約束 |"; print "| --- | --- |"; print "| パネル | 一意 |"}' "$T/docs/design/features/x.md" >"$T/x.tmp" && mv "$T/x.tmp" "$T/docs/design/features/x.md"
  run docs/design
  assert_eq "" "$OUT"
  assert_eq 0 "$CODE"
}

test_accepts_full_width_colon_and_space() {
  events
  feature modal "$MODAL" "$(full_table | sed -e 's/^状態: 閉じている, 開いている$/状態：　閉じている、開いている/' -e 's/起きない: すでに開いている/起きない：すでに開いている/')"
  run docs/design
  assert_eq "" "$OUT"
  assert_eq 0 "$CODE"
}

test_reports_full_width_reasonless_never() {
  events
  feature modal "$MODAL" "$(full_table | sed 's/起きない: すでに開いている/起きない：　/')"
  run docs/design
  assert_eq 'docs/design/features/modal.md:18: モーダル: 「起きない」に理由が無い (「起きない: <理由>」と書く)' "$OUT"
  assert_eq 1 "$CODE"
}

test_reads_state_machine_right_under_methods_section() {
  events
  {
    printf '# modal\n\n## 部品と設計手法\n\n| 部品 | 選んだ手法 | 選ばなかった手法と理由 |\n| --- | --- | --- |\n%s\n\n' "$MODAL"
    full_table
  } >"$T/docs/design/features/modal.md"
  run docs/design
  assert_eq "" "$OUT"
  assert_eq 0 "$CODE"
}

test_reports_state_line_after_table() {
  events
  feature modal "$MODAL" "$(full_table | grep -v '^状態:'; printf '\n状態: 閉じている, 開いている\n')"
  run docs/design
  assert_eq 'docs/design/features/modal.md:16: モーダル: 「状態:」の行が表より前に無い' "$OUT"
  assert_eq 1 "$CODE"
}

test_reports_bare_default_and_unknown_default_state() {
  events
  feature modal "$MODAL" "$(full_table | grep -v '削除される'; printf '| 閉じている | 削除される | 既定 |\n| 開いている | 削除される | 既定: 消えた |\n')"
  run docs/design
  assert_eq 'docs/design/features/modal.md:21: モーダル: 「既定」の後に移る先の状態を書く (「既定: <状態>」)
docs/design/features/modal.md:22: モーダル: 「既定:」の後の状態「消えた」が「状態:」の行に無い' "$OUT"
  assert_eq 1 "$CODE"
}

run_tests
