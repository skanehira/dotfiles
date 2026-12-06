---
name: dev-spec
description: >-
  設計ループ。ユーザーストーリー → ユースケース → UI スケッチ → 実現可能性検証 → PoC 検証 →
  横断設計 (docs/design/DESIGN.md) → 機能設計 (docs/design/features/) → 設計チェック → issue ドラフトチェック →
  GitHub issue 生成 (親子構造) までを対話的に実行し、人間が issue を確認して実装ループへ引き渡す。
  「設計フェーズを開始」「要件を整理したい」「計画を立てたい」「ユーザーストーリーを書きたい」
  「技術的に実現できるか確認したい」「機能設計を書きたい」「issue に落としたい」などで起動。
  docs/design/ の状態から途中再開・特定フェーズの部分実行も可能。
  `cli` / `webapp` のプロダクトモード指定で CLI ツール開発時は UI スケッチ等を軽量化できる。
  issue 作成後、/dev-impl がそれを依存順に実装する (前提を満たせば着手できる issue を最大 3 並列)。
argument-hint: "[cli|webapp] [タスク説明]"
---

# dev-spec — 設計ループ

## 概要

設計ループを回して docs/design/ 配下に設計成果物を生成し、GitHub issue に落として実装ループ (`/dev-impl`) に引き渡す。成果物は 4 種:

- **docs/design/DESIGN.md** (横断設計 1 枚): 目的・アーキテクチャ・開発検証コマンド・スキーマ・API 一覧・CLI インターフェース (cli モード)・横断規約 (webapp ではアプリシェルの項を含む)・既知の制約
- **docs/design/OVERVIEW.md** (仕様の概要 1 枚): 人が仕様の概要をつかむための文書。利用者・流れ・状態・中心の決まり・機能の一覧
- **docs/design/features/<機能名>.md** (機能設計): 先頭の「何を作るか」が人の読む概要、ほかの節が契約。機能単位の入出力・API・実装配置・エッジケース・テスト方針。**正本は常に docs 側で、issue は参照するだけ** (ローカルで「この機能の設計はどうなっているか」を AI にも人間にも引ける)
- **GitHub issue**: ユースケース単位の親 (`tracking`) + その sub-issue の子 (作業単位) の 2 階層。子は、先頭の「ゴール」だけで人が内容を理解でき、折りたたんだ節と参照 docs で実装に着手できる形にする

フェーズごとに Feedback (検証手段) が異なる:

- 要件・設計の妥当性 → **人間の確認** (選択式でユーザーに聞く) + **fresh context の検査 subagent** (フェーズ 8・9)
- 技術的実現可能性 → **PoC の実行結果** (tech-investigation subagent)。「できるはず」という自己申告のまま設計に進むことを禁止する

### モデルガード

このスキルは賢いモデル (Claude なら Fable / Opus) のセッションで実行する前提。起動時にセッションモデルを確認し、ランタイムの最上位級でないモデル (Claude なら Sonnet / Haiku) なら「設計ループは高知能モデルでの実行を推奨します。このまま続行しますか?」と警告してから進める (強制はしない)。

## プロダクトモード

設計対象がブラウザ操作型か CLI/ターミナル型かを表す横断設定。フェーズ 3 (UI スケッチ) の要否と E2E 検証の中身を左右する。

| モード   | 対象                                             | 判定ヒント                                               |
| -------- | ------------------------------------------------ | -------------------------------------------------------- |
| `webapp` | ブラウザで操作するプロダクト (モバイル Web 含む) | 「画面」「サイト」「Web」「SPA」「ダッシュボード」等の語 |
| `cli`    | ターミナルから実行するプロダクト (TUI 含む)      | 「CLI」「コマンド」「ツール」「TUI」「パイプ」等の語     |

**判定と保持**: モードは docs/design/DESIGN.md の 1 行目に `<!-- product-mode: cli -->` (または `webapp`) の形式でスタンプする (フェーズ 6 が新規生成時に必ず書き込む)。判定コマンド:

```bash
sed -nE 's/.*<!-- product-mode: (cli|webapp) -->.*/\1/p' docs/design/DESIGN.md | head -1
```

dev-impl が起動する implementer (`dev-impl-implementer`) は、このスタンプで UI の実機検証 (Playwright E2E) の要否を切り替える。レビュワー (`review-impl`) は、このスタンプで E2E の有無と中身を確かめるかを切り替える。

**クイックモードとの合成規則**: 各フェーズの有効・無効は「クイックモード列を適用 → cli モード列を適用」の順で決める。どちらか一方でも「スキップ」ならスキップする。フェーズ 4・5 の条件は「フェーズ 0.4 (不確実性の確認) の結果 (あり/なし)」。

## フェーズ一覧

**フェーズを開始するときに該当手順書を Read し、その手順に従う。**

| #  | フェーズ                          | 手順書                              | 出力                               | クイックモード | cli モード |
| -- | --------------------------------- | ----------------------------------- | ---------------------------------- | -------------- | ---------- |
| 1  | ユーザーストーリー                | `references/user-story.md`          | docs/design/USER_STORIES.md               | スキップ       | 実行       |
| 2  | ユースケース記述                  | `references/usecase-description.md` | docs/design/USECASES.md + USER_STORIES.md の「実現するユースケース」行 | スキップ       | 実行       |
| 3  | UI スケッチ                       | `references/ui-sketch.md`           | docs/design/UI_SKETCH.html。動作確認で流れが変わったときは USECASES.md の書き換え | スキップ       | スキップ   |
| 4  | 実現可能性検証                    | `references/feasibility-check.md`   | docs/design/FEASIBILITY.md (PoC 計画)     | 条件付き実行   | 実行       |
| 5  | PoC 検証                          | `references/poc-verification.md`    | FEASIBILITY.md 更新 (設計書のマーカーから足した PoC 計画と PoC 結果)。スコープ縮小を選んだときは USER_STORIES.md・USECASES.md (features/ があればそれも) の書き換え | 条件付き実行   | 実行       |
| 6  | 横断設計                          | `references/design-doc.md`          | docs/design/DESIGN.md                     | 実行           | 実行       |
| 7  | 機能設計と仕様の概要              | `references/feature-doc.md` (部品と設計手法は `references/design-methods.md`)。全機能設計書のあとに `references/overview-doc.md` | docs/design/features/<機能名>.md + docs/design/OVERVIEW.md | 実行           | 実行       |
| 8  | 設計チェック                      | (本ファイル下記)                    | 指摘の反映 (docs 修正)             | 実行           | 実行       |
| 9  | issue ドラフト + ドラフトチェック | `references/issue-template.md`      | ドラフト (scratchpad) + 指摘の反映 | 実行           | 実行       |
| 10 | GitHub issue 生成                 | `references/issue-template.md`      | 親 issue <m> 件 + 子 issue <n> 件  | 実行           | 実行       |

**フェーズ 10 はモードに関係なく常に実行する** (実装ループは issue を入力にとる)。進捗表示の分母は 10。

### ゲート条件 (フェーズ 6 の開始条件)

FEASIBILITY.md に **`blocker=true` の未解決 PoC 計画が残っている間は、フェーズ 6 (設計書生成) に進んではならない**。判定はプロンプト遵守ではなく次の 2 つのコマンドで機械的に行う:

```bash
# 1. 未解決の blocker=true の計画
rg -n 'POC_STATUS:.*blocker=true.*status=unresolved' docs/design/FEASIBILITY.md
# 2. PoC 計画の見出しの数と POC_STATUS 行の数 (0 件のときはどちらも何も出力しない)
rg -c '^### PoC:' docs/design/FEASIBILITY.md
rg -c 'POC_STATUS:' docs/design/FEASIBILITY.md
```

- 1 が 1 件以上ヒット → フェーズ 5 (PoC 検証) へ戻る
- 2 の 2 つの件数が食い違う → POC_STATUS 行の無い計画がある (行の無い計画は 1 に現れず素通りする)。フェーズ 5 へ戻る (poc-verification.md 手順 1 が行を補ってから抽出する)
- 1 が 0 件で 2 の件数が一致 → 通過 (FEASIBILITY.md が「不確実性なし」の記録だけのときも、計画が無いので通過する)
- FEASIBILITY.md 自体が無い → 不確実性を確認した記録が無いので、フェーズ 0.4 (不確実性の確認) に戻る。フルコースでもクイックでも戻り先は同じで、不確実性があれば 0.4 からフェーズ 4 へ進む

`POC_STATUS` 行の書式は `references/poc-verification.md` で定義する (フェーズ 4 が `status=unresolved` で書き、フェーズ 5 が更新する)。「不確実性なし」の記録の形は `references/feasibility-template.md`「ドキュメント構造」で定義し、フェーズ 0.4 またはフェーズ 4 が書く。

## フェーズ 0: ルーティング

### 0.1 タスク説明とプロダクトモードの取得

`$ARGUMENTS` の先頭トークン群のうち、`cli` / `webapp` に完全一致するものは**プロダクトモード**として消費し、残りをタスク説明とする。タスク説明が無ければ事前の会話から推論し、それも不明なら「どのようなタスクの設計を行いますか?」と質問する。

**既存の docs から復元できる項目は質問しない。** `docs/design/DESIGN.md` があればプロダクトモードはスタンプから復元する。トークン指定も復元もできない場合だけ、タスク説明と会話履歴から推論し、推論結果を推奨ラベル (`(推論)` + 根拠 1 行) にして選択式でユーザーに確認する (確定済みなら聞かない)。

### 0.2 既存ドキュメントの確認と開始点の決定

docs/design/ 配下の既存成果物 (USER_STORIES.md / UI_SKETCH.html / USECASES.md / FEASIBILITY.md / DESIGN.md / OVERVIEW.md / features/) と、GitHub 上の親 issue (`tracking` ラベル。ユースケース単位) を確認する (先に `gh auth status` を確認し、未認証なら issue 関連の判定はスキップして「フェーズ 10 までに認証が必要」と伝える)。

旧構成の成果物 (DESIGN_DETAIL_APP.md / DESIGN_DETAIL_INFRA.md / DOMAIN_MODEL.md / TODO.md) を見つけたら、本スキルの対象外であることを伝え、「新構成 (DESIGN.md 1 枚 + features/) で設計し直す / 中止」を確認する。旧成果物は読み取りの参考にはするが更新しない。

成果物が 1 つも無ければ 0.3 (モード選択) へ進む。途中まで存在する場合は「続きから (推奨) / 最初から / 既存を更新」をユーザーに選ばせ、「最初から」を選んだときだけ 0.3 へ進む。「続きから」と「既存を更新」では 0.3 と 0.4 (不確実性の確認) を行わない。回し方は既存の成果物が決めており (USECASES.md があればフルコース、無ければクイック)、不確実性を確認した記録は FEASIBILITY.md にある (無ければ「ゲート条件」がフェーズ 6 の前に 0.4 へ戻す)。

「続きから」の再開フェーズは次の順で決める。

1. FEASIBILITY.md があれば、先に「ゲート条件」の 2 つのコマンドを実行する。未解決の `blocker=true` が 1 件以上あるか、見出しと POC_STATUS 行の件数が食い違えば、下流の成果物 (DESIGN.md など) の有無によらずフェーズ 5 から再開する (フェーズ 6・7 から差し戻したあと、フェーズ 5 の途中で中断した場合がこれに当たる)
2. 1 に当たらなければ、次の表で決める (存在する成果物のうち最も下流のものを見る)。UI_SKETCH.html の行は `rg -q '<!-- ui-sketch: finalized -->' docs/design/UI_SKETCH.html` の終了コード (0 = 印あり / 1 = 印なし) で分ける。下流の順は USER_STORIES.md → USECASES.md → UI_SKETCH.html → FEASIBILITY.md → DESIGN.md である。UI_SKETCH.html があるのに USECASES.md が無いか、被覆チェックが NG を出すときは、UI_SKETCH.html の行ではなく 2 (ユースケース) から再開する。ユースケースを書き終えたら、完了の印があるスケッチは作り直さず、ユースケースのフローと食い違う画面だけを ui-sketch.md 手順 5.4 の修正として直す

| 最も下流の既存成果物                        | 再開フェーズ                                                   |
| ------------------------------------------- | -------------------------------------------------------------- |
| USER_STORIES.md                             | 2 (ユースケース)                                               |
| USECASES.md                                 | webapp では 3 (UI スケッチ)、cli モードでは 4 (実現可能性)。ただし USER_STORIES.md もあり、`~/.claude/scripts/check-ac-coverage.ts docs/design/USER_STORIES.md docs/design/USECASES.md` が NG を出すなら 2 (ユースケースの途中で中断したか、書き戻しと被覆チェックが済んでいない。受け入れ基準を持たない旧形式の docs もここに入る) |
| UI_SKETCH.html (完了の印 `<!-- ui-sketch: finalized -->` なし) | 3 (UI スケッチの途中で中断した)。ui-sketch.md の手順 1 から始め、既存の UI_SKETCH.html から読み取れる決定は確認だけで済ませる。ただし frontend-design の痕跡の行 (`<!-- frontend-design: `) が無ければ、手順 5.3 の作り込みは確認で済ませずに実行する (ui-sketch.md「frontend-design の起動のしかた」) |
| UI_SKETCH.html (完了の印あり)               | 4 (実現可能性)                                                 |
| FEASIBILITY.md                              | 6 (横断設計)。1 を通過しているので未解決の `blocker=true` は無い。`blocker=false` の計画だけが unresolved で残っていても 6 へ進み、design-doc.md「入力と転記」の規則 3 がマーカーにする |
| DESIGN.md                                   | 7 (機能設計)。features/ 各ファイルの「対象 UC」と USECASES.md の UC 一覧を突合し、全 UC がカバー済みで OVERVIEW.md があれば 8 (USECASES.md が無い構成では人間に確認する) |
| GitHub に `tracking` issue が 1 件以上ある   | 9 (ドラフトを docs から再生成) → 10。ドラフトはセッション固有の scratchpad にしか無く、10 単独では突き合わせの比較元が無い。親が一部しか作られていない中断状態でも、10 の突き合わせが未作成分を補完する |

更新モードでは既存ドキュメントを読み取って差分のみ更新する。変更履歴のコメントは書かない (DESIGN.md のスタンプは 1 行目に保つ)。機能設計書を変えたら、「何を作るか」と OVERVIEW.md がいまの仕様を表しているかを確かめ、ずれていれば書き直す。**概念の追加・削除を含む更新では該当節だけの局所 Edit にせず全文を読み直して書き直し、更新後はフェーズ 8 (設計チェック) を再実行する。** フェーズ 2 (ユースケース記述) は、USECASES.md に加えて USER_STORIES.md の「実現するユースケース」行も書き換える。フェーズ 2 だけを部分実行する場合も、両方が更新対象になる。webapp でユースケースのフローを変えたときは、UI_SKETCH.html の該当する画面とフローも直す (スケッチはユースケースのフローを画面に写したものなので、直さないと食い違う)。フェーズ 1 だけを部分実行した場合は、USECASES.md があるときだけ、続けて usecase-description.md の手順 9 (書き戻しと被覆チェック) を実行する (ストーリーの追加・Won't への移動がユースケース側の受け入れ基準と食い違うため。USECASES.md が無ければ照合する相手が無く、被覆チェックのコマンドもファイルが無いことで異常終了する)。

### 0.3 モード選択

「設計ループの回し方を選んでください」と聞き、次の 2 択から 1 つだけ選ばせる。

| 選択肢 | 意味 |
| --- | --- |
| フルコース | ユーザーストーリー〜issue 生成まで全フェーズ (1〜10)。新規プロダクト・大きい機能向け |
| クイック | タスク説明から設計書 + issue を直接生成 (6〜10)。技術的な不確実性がある場合のみ実現可能性検証 + PoC (4〜5) を先に通す |

フルコースを選んだらフェーズ 1 から始める。クイックを選んだら 0.4 へ進む。

0.2 で「続きから」「既存を更新」を選んだときと、部分実行のときは、0.3 を行わない (0.2 を参照)。

### 0.4 不確実性の確認

クイックを選んだときと、「ゲート条件」が FEASIBILITY.md の無いままフェーズ 6 に入ろうとしたときに行う。

まずスキルを実行しているエージェント自身がタスク説明と会話履歴から不確実性候補 (未経験ライブラリ / 外部 API 連携 / 性能・スケール懸念 / 新しいプラットフォーム機能) を走査して列挙し、その候補を提示した上で「これらを含め、成立するか未検証の技術要素はありますか?」とユーザーに確認する (人間の記憶だけに頼らない)。あればフェーズ 4 → 5 を実行してから 6 へ進む。なければ `docs/design/FEASIBILITY.md` に「不確実性なし」の記録 (形は `references/feasibility-template.md`「ドキュメント構造」) を書き出してから 6 を開始する。この記録が、ゲート条件と再開判定が読む「不確実性を確認済み」の根拠になる。

**FEASIBILITY.md が既にあるときは「不確実性なし」の記録で上書きしない。** 既存の PoC 計画・POC_STATUS 行・「PoC 結果」が消え、ゲートが判定の根拠を失うため。既存の FEASIBILITY.md を確認済みの記録として扱い、未解決の計画が残っていればゲートがフェーズ 5 へ戻す。

### 部分実行

依頼が特定フェーズだけを指す場合 (例: 「ユースケースを詳細化したい」「機能設計だけ書き直したい」「issue を作り直したい」) は、全フェーズを回さず該当フェーズの手順書だけを Read して実行する。**ただし対象にフェーズ 6 が含まれる場合は、実行前に必ず「ゲート条件」の判定コマンドを実行する。** docs を修正する部分実行の後は、フェーズ 8 (設計チェック) → 9 (ドラフト再生成 + ドラフトチェック) → 10 の順で issue に反映する (フェーズ 10 の突き合わせが本文差分を検出して貼り直す)。概要だけの移行 (`references/overview-doc.md`「概要の無い既存のプロジェクト」) は契約を変えないので、フェーズ 8 で終わり、9 と 10 を行わない。対象がフェーズ 3 (UI スケッチ) で cli モードなら「cli モードでは UI スケッチは対象外です」と案内して終了する。

## 各フェーズの進め方

1. 進捗を表示する。スキップしたフェーズは `⊘` で表示し番号は振り直さない:

```
📍 設計ループ [n/10]
   ├─ ✓ user-story（完了）
   ├─ ✓ usecase-description（完了）
   ├─ ⊘ ui-sketch（cli モードのためスキップ）
   ├─ ▶ feasibility-check（実行中）
   └─ ○ ...
```

2. 手順書を Read し、手順に従って実行する。手順書の「自由入力で答えてもらう」は、通常のメッセージで質問して返答を待つことを指す (選択式の質問ツールは使わない)
3. フェーズ完了後、「次へ進む / ここで終了」をユーザーに選ばせる
4. ユーザーが修正内容を入力した場合は反映して再承認を取る (承認されるまで繰り返す)
5. フェーズ 6・7 では、プロダクト判断が要る点をその場でユーザーに確認しながら書く (独立したインタビューフェーズは無い。聞き方の基準は各手順書の「記入基準」)

## フェーズ 8: 設計チェック (fresh context)

docs が完成した時点で、書き手と別コンテキストの subagent に全文を突合させる。書き手自身は「定義したつもり」バイアスで漏れ・矛盾を検出できないため。**issue 生成の前に行う** — 設計の穴は issue 化してから見つかるほど手戻りが大きい。

**開始前に、dev-impl の開始ガードと同じコマンドで `blocker=true` のマーカーが残っていないことを確かめる**:

```bash
rg -n 'POC_NEEDED:.*blocker=true' docs/design/DESIGN.md docs/design/features/ 2>/dev/null
```

判定は終了コードではなく出力の行数で行う (渡したパスが無いと rg は終了コード 2 を返すが、`2>/dev/null` で警告を捨てているので、無いファイルは 0 件として読める)。1 件以上ヒットしたら、その id が FEASIBILITY.md の POC_STATUS で解決済み (`verified` / `fallback_adopted` / `scope_reduced`) なら結果を設計へ反映してマーカーを除去し、未解決ならフェーズ 5 (PoC 検証) へ戻る。0 件になってから検査 subagent を起動する (残したまま issue にすると、dev-impl が開始ガードで止まって設計ループへ差し戻される)。

あわせて `sh ~/.claude/skills/dev-spec/scripts/overview-check.sh docs/design` を実行し、何も出力しなくなるまで直す。部分実行と更新モードでは、変えた機能設計書のうち「何を作るか」が新しい形のものを引数に渡し、この実行で変えたファイルの指摘だけを直す (旧い形の節は、概要の移行を頼まれたときだけ書き直す)。

続けて `sh ~/.claude/skills/dev-spec/scripts/state-table-check.sh docs/design` をリポジトリの最上位で実行し、何も出力しなくなるまで直す。部分実行と更新モードでは、変えた機能設計書だけを引数に渡す。docs/design/EVENTS.md を変えたときは、`### 状態機械:` を持つすべての機能設計書を渡す。直し方は `references/design-methods.md` の 1. と 2. にある。

続けて `sh ~/.claude/skills/dev-spec/scripts/placement-check.sh docs/design` をリポジトリの最上位で実行し、何も出力しなくなるまで直す。作り手が 2 本以上あるファイルと、作り手が無いファイルは、`references/feature-doc.md` の記入基準「実装先ファイルの作り手を 1 本に決める」に従って作り手を 1 本に決め、ほかを「足す」にする。「作る / 足す」の列が無い旧い形の表は、部分実行と更新モードでも全機能設計書に列を足す (作り手の検査は全機能設計書を見ないと判定できないため)。

`general-purpose` subagent を**モデル: opus を明示**して 1 本起動し、完了を待ってから結果の分岐へ進む。機能設計書が 8 本を超える場合は分担して並列に起動する (同じ段の複数起動は並列でよい)。観点 3・4 は機能設計書ごとに判定できるので、機能設計書を分けて複数本に持たせる。観点 1・2・5・6・7・8 はセット全体を見ないと判定できないので、全文を読む 1 本に残す。指示文に含める内容:

> docs/design/USECASES.md (あれば)・docs/design/DESIGN.md・docs/design/OVERVIEW.md・docs/design/features/*.md を**全文 Read** し、照合用に docs/design/FEASIBILITY.md と docs/design/UI_SKETCH.html (それぞれあれば) も Read して、次を検査して指摘だけを返せ (修正はしない):
>
> 1. **落とし漏れ**: USECASES.md の各 UC・各規則 (BR) が、いずれかの機能設計書でカバーされているか。各 UC の受け入れ基準の各行が、いずれかの機能設計書「テスト方針」の表に写されて検証レベルを割り当てられているか (レベル `なし (<理由>)` も割り当てに数える。その理由が `~/.claude/guidelines/core/testing.md`「テストを書くかを先に決める」の 2 つの軸に沿っているか、逆に 2 つとも低い行にテストのレベルを割り当てていないかも見る。複数の機能設計書にまたがる二重の割り当ても指摘する。同じ機能設計書の `E2E 対象動線:` 行は表の該当行の再掲であり、二重には当たらない)。逆向きに、テスト方針の表の各行が USECASES.md の受け入れ基準に文面どおり実在するか (受け入れ基準を改訂したあとに古い写しが残っていないか)。「対象 UC」が複数の機能設計書では、行の先頭の `UC-<n>: ` を除いた文面を、その UC の受け入れ基準と比べる。1 列目の見出しが `確かめること` で始まる表 (「対象 UC」がなしの機能設計書と、DESIGN.md「横断規約」のアプリシェルの項) は受け入れ基準の写しではないので、この照合の対象外
> 2. **矛盾**: 機能設計書どうし、および DESIGN.md との食い違い (スキーマと入出力、API 一覧と各機能の API 節)。あわせて、共有の契約 (`~/.claude/skills/dev-spec/references/feature-doc.md`「共有の契約と書く順」) を正本以外の機能設計書が写していないか (節名で参照せずに、同じ決定を自分の言葉で書いている箇所)。写しは正本と一致していても指摘する (medium。食い違っていれば high)
> 3. **未定義・参照切れ**: 使われている用語・テーブル・エンドポイント・節参照に定義があるか。「後述」「別途定義」のまま宙に浮いた参照が無いか
> 4. **エッジケースの妥当性**: 明らかに起こるのに決定が書かれていないエッジケース。状態機械の表 (`~/.claude/skills/dev-spec/references/design-methods.md`) がある部品は、表の結果が UI スケッチ・受け入れ基準・docs/design/EVENTS.md の既定の結果と食い違わないか、起きる組を「起きない」としていないか
> 5. **開発・検証コマンドの実在**: DESIGN.md「開発・検証コマンド」が現リポジトリで実行可能か (可能なら実行して確かめる)
> 6. **転記の漏れ**: FEASIBILITY.md「PoC 結果」の各結果と、未検証で残った `blocker=false` の計画が、DESIGN.md または機能設計書に写っているか (規則は `~/.claude/skills/dev-spec/references/design-doc.md`「入力と転記」)。webapp で UI_SKETCH.html があるとき、そのアプリシェルの決定が DESIGN.md「横断規約」のアプリシェルの項に写り、その項に「テスト方針」の表と `E2E 対象動線:` 行があるか
> 7. **概要の誤り**: OVERVIEW.md の全文と、各機能設計書の「何を作るか」の記述 (表の各行・図の各矢印・箇条書きの各項目) を 1 つずつ裏づける。裏づけの元は、USECASES.md (あれば) のビジネスルール、DESIGN.md「目的とスコープ」、契約の節である。OVERVIEW.md が無い、または「何を作るか」が旧い形のもの (契約の文を含む) は対象にしない。詳細の省略は指摘しない。指摘するのは次の 6 つである (食い違いは high、ほかは medium): 正本と食い違う / 正本に無い / 省略で読み手が誤解する (例外を落とした言い切り、欠けた矢印) / 用語が用語集と違う / 欠かせない利用者・流れ・状態・機能が抜けている / 概要に要らない記述 (文言・エラー・データの持ち方・例外の例外) がある。例外を落とした言い切りの修正案は、まず言い切りを弱めることにし、例外を足すのは 1 項目に 1 つまでにする。要らない記述の修正案は削除か入れ替えにする
> 8. **決まっていない挙動**: 画面や応答に出るものが、いつ・何をきっかけに変わるかが、どこにも書かれていない要素。`~/.claude/skills/dev-spec/references/behavior-policy.md`「挙動の観点」の 6 つの観点で、USECASES.md のビジネスルール、各機能設計書の「エッジケースの決定」、UI_SKETCH.html を突き合わせる。スケッチに出ている挙動 (秒数、自動の動き、表示が消える条件) がビジネスルールにもエッジケースの決定にも無い箇所と、互いに食い違う箇所も挙げる。DESIGN.md「横断規約」の挙動の方針から導ける細部は、修正案に導いた決定を書く
>
> 出力: `[severity] 該当箇所 / 問題の一文 / 修正案の一文` (severity: high = 実装が詰まる / medium = 曖昧さが残る / low = 可読性)

結果の分岐 (**最大 2 周**): high があれば該当 docs を修正して再実行。2 周しても残る high は人間に提示して判断を仰ぐ。high が無ければ (medium/low は反映するか判断してから) フェーズ 9 へ。subagent がエラーの場合は未検査のまま進まず、「再試行 / チェックなしで続行 / 中止」をユーザーに選ばせる。

## フェーズ 9: issue ドラフト + ドラフトチェック

`references/issue-template.md` を Read し、テンプレートに従って**親 <m> 件 + 子 <n> 件のドラフトを scratchpad にファイルとして書き出す** (まだ GitHub に作らない)。**ファイル名は子が `issue-<連番>.md`、親が `parent-<識別子>.md`** (フェーズ 10 の作成手順と同じ規約。子の連番はドラフト段階の依存 `Depends on issue-<連番>` と `dep-depth.sh` の段数の計算が参照する)。タイトルはドラフトのファイルに入らないので、全ドラフトのファイル名とタイトルを `<scratchpad>/titles.tsv` に書き出す (形式は issue-template.md「タイトル一覧ファイル」)。子のタイトルは、GitHub に既存の子 issue があれば issue-template.md「子 issue テンプレート」の引き継ぎ規則で既存のタイトルを使う (docs から作り直したドラフトの言い回しがずれると、フェーズ 10 のタイトル突き合わせが外れて子が二重に作られるため)。親は USECASES.md の UC 1 件につき 1 件。例外 (基盤親・UC 統合親・クイックモードのフォールバック) は issue-template.md「親 issue テンプレート」の表に従う。再実行時 (issue への反映・別セッションからの再開) もドラフトは docs から再生成する — 前セッションの scratchpad は残っていない。子の切り方は issue-template.md「issue の分け方」に従う。既定は親 1 件につき子 1 件で、分けるのは同節の理由に当たるときだけである。**分けたときの依存は、issue-template.md「依存の段数」の書く基準に当たるものだけに絞る** (段数の算出も同じ節にある。依存の段数がそのまま実装ループの所要時間の下限になる)。

全ドラフトが揃ったら、`sh ~/.claude/skills/dev-spec/scripts/issue-check.sh <scratchpad>/issue-*.md` を実行し、何も出力しなくなるまで直す。続けて、依存の段数を計算する。dev-impl の SKILL.md (`~/.claude/skills/dev-impl/SKILL.md`)「2.0 worktree と並列実行」を Read して、対象のリポジトリが並列実行の条件を満たすかを判定し、満たさなければ `--serial` を付ける:

```bash
sh ~/.claude/skills/dev-spec/scripts/dep-depth.sh [--serial] <scratchpad>
```

出力の 1 行目が `依存段数:` の行で、2 行目以降が段ごとの子である (形式と閾値は issue-template.md「依存の段数」)。0 以外で終わったら、issue-template.md「依存の段数」の終了コードの表に従う (2〜4 はドラフトの誤りなので、標準エラーに挙がった行に従ってドラフトを直し、実行し直す)。

続けて、`general-purpose` subagent (**モデル: opus を明示**、fresh context) を **1 本だけ**起動し、親 + 子の全ドラフトを一括で検査させる (issue ごとに個別起動しない — 依存の整合・相互の重複漏れ・UC 帰属はセット全体を見ないと検査できない)。検査観点は、issue-template.md「ドラフトチェックのチェックリスト」の 7 項目を指示文に転記する。観点 3 が参照する「issue の分け方」の節、「依存の段数」の書く基準・閾値、`dep-depth.sh` の出力の全行も一緒に転記する。あわせて `<scratchpad>/titles.tsv`・USECASES.md (あれば)・機能設計書と DESIGN.md のパスを渡して照合させる。完了を待ってから結果の分岐へ進む。出力形式はフェーズ 8 と同じ。`依存段数:` の行は、`dep-depth.sh` の出力をそのまま使う (段数は severity を持たない情報なので findings の形式に載らない)。

分岐も同じ (**最大 2 周**): high は修正して再実行、2 周で残れば人間に提示、無ければフェーズ 10 へ。**`依存段数:` の行と、段数超過の medium は、フェーズ 10 の作成同意を取る前にユーザーへ提示する** (依存をどう削るかは設計判断なので、他の medium と違って自動では反映しない)。

## フェーズ 10: GitHub issue 生成

`references/issue-template.md` の「issue 作成手順」に従う。要点:

1. **docs をコミットする**: docs/design/ 配下の成果物 (DESIGN.md / features/ ほか) の変更を Conventional Commit でコミットする (コミット実行の委譲は `~/.claude/guidelines/core/orchestration.md` に従う)。**/dev-impl は origin のデフォルトブランチから切ったブランチで docs を読むため、実装開始前にこのコミットが origin のデフォルトブランチに入っている必要がある。** デフォルトブランチ上でコミットした場合は push を、デフォルトブランチが保護されていて直接 push できない場合は docs のブランチから PR を作って merge することを、下の 4. の案内に含める

2. **作成前に人間の同意を取る** (GitHub への書き込みなので):

「issue を作成してよいですか? (ドラフトチェック済み)」と聞き、次の 3 択から 1 つだけ選ばせる。

| 選択肢 | 意味 |
| --- | --- |
| 作成 | <owner/name> に親 issue <m> 件 + 子 issue <n> 件を作成し、各子を対応する親の sub-issue として紐付ける (旧構成の単一親があれば、issue-template.md「issue 作成手順」の「スクリプトが行うこと」の手順 7 に従って子を貼り替え、子が残らなければ旧親を close する) |
| ドラフトを見せて | ドラフト全文を表示してから再確認 |
| 中止 | ここで終了 (docs とドラフトは残る。issue は作成しない) |

3. スクリプトで作成する。`<scratchpad>` はフェーズ 9 がドラフトを書いたディレクトリで、対象のリポジトリの中で実行する:

```bash
sh ~/.claude/skills/dev-spec/scripts/create-issues.sh <scratchpad>
```

   人間が `NEEDS_HUMAN:` の行に「旧親のまま残す」などと答えたら、その親の番号を `--keep <番号>` で渡して再実行する (`sh ~/.claude/skills/dev-spec/scripts/create-issues.sh --keep <番号> <scratchpad>`)。

   スクリプトは、既存 issue との突き合わせ (タイトルの完全一致。冪等) → ラベル用意 → 親の用意 → 子を依存の上流から用意 (作る直前に `Depends on issue-<連番>` を番号に置き換える) → 既存 issue の本文の比較と更新 → 旧構成の単一親からの移行 → 親への sub-issue 紐付け、を行う。終了コードごとの扱い (0 最終報告 / 1 途中で止まった / 3 人間の判断が要る / 4 ドラフトの誤り) と、`NEEDS_HUMAN:` の行ごとの操作は issue-template.md「issue 作成手順」にある。最終報告に「どのドラフトとも一致しない open の既存の子」があれば、close するかを人間に聞く
4. 結果を報告し、次を案内する:

```
✓ issue を作成しました:
<create-issues.sh の最終報告をそのまま貼る>

GitHub で issue をざっと確認し、docs のコミットを origin のデフォルトブランチへ入れてください (push。保護ブランチなら PR を merge)。/dev-impl は origin のデフォルトブランチの docs を読みます。問題がなければ実装ループを起動します:

A (推奨): 新しいセッションで起動 — 対象リポジトリで同じランタイムの新しいセッションを開き、dev-impl スキルを起動する
   (設計の対話履歴を持ち込まず、クリーンなコンテキストで実装ループが回る)
B: このセッションで続行 — このセッションのまま、あなたが dev-impl スキルを起動する

修正したい issue があれば、指摘してください (docs を直してフェーズ 8 → 9 → 10 で issue に反映します)。
```

**実装ループ (スキル `dev-impl`) を自動起動しない** — issue を人間が確認して GO を出すことが承認であり、`/dev-impl` はユーザーが起動する。

## 完了条件

- [ ] 対象フェーズがすべて実行された (またはユーザー判断でスキップ)
- [ ] blocker=true の PoC 計画がすべて解決済み (`verified` / `fallback_adopted` / `scope_reduced` のいずれか)
- [ ] docs/design/DESIGN.md と docs/design/features/ に `POC_NEEDED: ... blocker=true` が残っていない (`rg -n 'POC_NEEDED:.*blocker=true' docs/design/DESIGN.md docs/design/features/ 2>/dev/null` の出力が 0 行)
- [ ] docs/design/DESIGN.md・docs/design/OVERVIEW.md・docs/design/features/ が生成され、フェーズ 8 の設計チェックを通過した (high 0 件、または未解消のまま人間判断に提示済み)
- [ ] 全ドラフトがフェーズ 9 のドラフトチェックを通過した (high 0 件、または 2 周で残った high を人間判断に提示済み)
- [ ] 親 issue 全件 + 子 issue 全件が作成され、全子が対応する親に sub-issue として紐付いた。対応 UC 不明で紐付けられなかった子と、どのドラフトとも一致しない open の既存の子は、issue-template.md の最終報告の形式で列挙した

## 参照ルール

設計・タスク分解で以下を参照する:

- TDD ルール: `~/.claude/guidelines/core/tdd.md`
- 設計原則: `~/.claude/guidelines/core/design.md`
- テスト方針: `~/.claude/guidelines/core/testing.md`
- 文書を書く手順: `~/.claude/skills/workflow-doc-write/SKILL.md`。フェーズ 6・7 の設計書は、その手順 1〜7 で書く (監査はフェーズ 8 の設計チェックが行う)

## 関連スキル・エージェント

- **dev-impl**: issue 駆動の実装ループ。issue を依存順に実装する (前提を満たせば着手できる issue を最大 3 並列)。フェーズ 10 が issue を作った後、ユーザーが起動する
- **tech-investigation** (subagent): フェーズ 5 の PoC 検証で並列 fan-out される
- **workflow-debate**: 設計判断の壁打ちが必要なとき
