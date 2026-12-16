# OpenCode グローバル指示

このファイルは `~/.config/opencode/AGENTS.md` に symlink され、OpenCode の全セッションで読まれる。
ハーネスの正本は `dotfiles/agents/` に 1 セットだけあり、Claude Code / Codex / OpenCode が**同じ実体**を読む。

**OpenCode (V2) がグローバル指示として読むのはこのファイルだけである。** `~/.claude/CLAUDE.md` は自動では読まれない (V2 のグローバル指示の探索先は `~/.config/opencode/AGENTS.md` の 1 本で、`~/.claude/CLAUDE.md` へのフォールバックは無い。opencode v2.0.22 の `packages/core/src/config/plugin/instruction.ts` で確認)。したがって共通の正本は下の指示に従って**自分で Read する**。

## 共通ハーネスの適用

- リポジトリやタスクの内容によらず、すべてのセッションで必ず `~/.claude/CLAUDE.md` を Read し、その内容 (エスカレーション、オーケストレーションとモデル階層、実装時の手順) に従う。
- この Read は、セッションの最初のツール呼び出しで行う。エージェントが plan でも build でも行い、依頼が簡単なときや計画だけを返すときも省かない。
- これは Claude Code 専用の文書ではない。正本は `dotfiles/agents/AGENTS.md` で、`~/.claude/CLAUDE.md` はその symlink である。
- `~/.claude/guidelines/...` も同じ正本 (`dotfiles/agents/guidelines/`) への symlink で、OpenCode 用に別の版は無い。**ルールは Claude 綴りで書かれているので、下の「Claude 綴りの読み替え」に従って読む。**
- `~/.claude/CLAUDE.md` が `@guidelines/core/<name>.md` の形で取り込んでいる 2 本 (`collaboration.md` / `orchestration.md`) は、Claude Code は起動時に展開するが OpenCode は展開しない。`~/.claude/CLAUDE.md` を Read したら、続けてこの 2 本を `~/.claude/guidelines/core/` から Read する。
- スキルも共有である。`~/.agents/skills/<name>` と `~/.claude/skills/<name>` は、どちらも `dotfiles/agents/skills/<name>` と同じ実体を指す。
- 開発の流れのスキル (dev-spec・dev-impl・workflow-* など) と subagent (dev-impl-implementer・review-impl・tech-investigation) は、skanehira/harness にある。`~/.config/opencode/plugins/harness.ts` が、harness の clone の `opencode/plugin.ts` を読み込んで登録する。このファイルは harness の `tools/install.ts` が書く

## 基本方針

- ユーザーが明示しない限り、日本語で回答する。
- コード変更前に関連ファイルを読み、既存の設計・命名・運用パターンに合わせる。
- 検索には `rg` / `rg --files` を優先する。
- auth files、tokens、caches、logs、histories に含まれる秘密情報を露出・commit・要約しない。
- `~/.local/share/opencode/` の sqlite state、logs、caches はローカルマシンに留める。
- `~/dev/github.com/skanehira/dotfiles` で作業する場合、このリポジトリの構成・セットアップ・Nix 運用・sudo の扱い・作業手順は `~/dev/github.com/skanehira/dotfiles/CLAUDE.md` を参照する。

## OpenCode に配られているもの

| 要素 | 配布先 | 正本 | 反映のタイミング |
| --- | --- | --- | --- |
| このグローバル指示 | `~/.config/opencode/AGENTS.md` | `agents/bindings/opencode/AGENTS.md` | 即反映 (symlink) |
| スキル | `~/.agents/skills/<name>` と `~/.claude/skills/<name>` (OpenCode は両方を読む) | `agents/skills/<name>` | 中身の編集は即反映。`~/.agents/skills` 側の追加と削除は `drs` / `hms` が要る (個別 symlink の張り直し) |
| subagent | `~/.config/opencode/agents/*.md` | `agents/subagents/*.md` を書式変換したもの | **変更も追加も `drs` / `hms` が要る** (Markdown の再生成) |
| ルール | `~/.claude/guidelines/` を絶対パスで直接 Read する (OpenCode 側に複製は無い) | `agents/guidelines/` | 即反映 (symlink) |
| Spark の provider 設定 | `~/.config/opencode/opencode.json` | `agents/bindings/opencode/opencode.json` | 即反映 (symlink。常駐サービスが変更を検知して読み直す実装がソースにあるが、反映を実際に確かめてはおらず、読み直しを外から観測する手段も確かめていない。変更が効いていないように見えたら `opencode service restart`) |
| 開発の流れのスキル・subagent・規約 (プラグイン) | `~/.config/opencode/plugins/harness.ts` (harness の `tools/install.ts` が書く) | skanehira/harness の `opencode/plugin.ts` | clone の更新で反映 |
| 配信中モデルの選択 (プラグイン) | `~/.config/opencode/plugins/spark-served.ts` | `agents/bindings/opencode/plugins/spark-served.ts` | 即反映 (symlink。読み直しの確度は上の行と同じ) |
| TUI のキーバインドとテーマ | `~/.config/opencode/cli.json` | `agents/bindings/opencode/cli.json` | 即反映 (symlink)。**TUI でテーマなどを変えると symlink が実ファイルに置き換わり repo との同期が切れる**ので、変えるときは repo 側を編集する |

**hooks はこの表に無い。** OpenCode はシェルコマンドを hook として登録する仕組みを持たない (拡張手段は TypeScript のプラグインだけである)。Claude Code に登録している日本語ガード (`dotfiles/agents/hooks/japanese-guard.py`) も、Claude Code の会話の記録の形式を読むので移植しない (→「hooks は OpenCode では動かない」節)。

**スキルは `~/.claude/skills` と `~/.agents/skills` の両方から読まれる。** 同じ名前のスキルは 1 つにまとまるので二重には並ばない (スキルの識別子は `SKILL.md` の親ディレクトリ名)。その代わり、Codex 向けの除外リスト (`nix/modules/home/codex.nix` の `claude_only_skills`) は OpenCode には効かず、`utility-session-profile` や Claude Code の同期キャッシュ (`~/.claude/skills/synced/` の下のスキル)、`~/.claude/skills/README.md` (スキル置き場の直下にある `*.md` はスキル扱いになる) も見える。Claude Code 専用の前提で書かれたスキル (`utility-session-profile` は Claude Code のセッションログしか読まない) は使わない。

配布されているか自分で確かめる。**常駐サービスの起動直後は一覧が欠けて返る** (スキルが 0 件、subagent が組み込みだけ、のように)。そこで件数ではなく、目当ての名前が現れるまで 2 秒おきに最大 10 回繰り返す。10 回で揃わなければ配布の失敗として扱う。出力が大きいのでパイプに直結せずファイルに落とす (パイプだと途中で切れる)。

```bash
# スキル: dev-impl が現れるまで繰り返す
for i in 1 2 3 4 5 6 7 8 9 10; do
  opencode api skill.list > /tmp/s.json 2>/dev/null
  [ "$(jq -r '.data[].name' /tmp/s.json 2>/dev/null | rg -cx dev-impl)" = 1 ] && { echo "OK $(jq '.data | length' /tmp/s.json) 件"; break; }
  [ "$i" = 10 ] && echo "NG スキルが配られていない"; sleep 2
done

# subagent: 正本 (~/.claude/agents の *.md) の名前が全て揃うまで繰り返す
expected=$(cd ~/.claude/agents && ls *.md | sed 's/\.md$//' | sort)
for i in 1 2 3 4 5 6 7 8 9 10; do
  opencode debug agents > /tmp/a.json 2>/dev/null
  missing=$(jq -r '.[].id' /tmp/a.json 2>/dev/null | sort | comm -13 - <(printf '%s\n' "$expected"))
  [ -n "$expected" ] && [ -z "$missing" ] && { echo OK; break; }
  [ "$i" = 10 ] && printf 'NG 揃わない subagent:\n%s\n' "$missing"; sleep 2
done

ls ~/.config/opencode/agents               # ~/.claude/agents と同じ名前の .md が並ぶ
readlink -f ~/.claude/guidelines                # dotfiles の agents/guidelines に解決する
```

スキルの件数は次の和になる。2026-10-03 のこのマシンでは 61 件だった。

| 内訳 | 件数 |
| --- | --- |
| OpenCode の組み込み (`OpenCode` / `Report`) | 2 |
| `agents/skills/` の git 管理のスキル | 33 |
| harness のプラグインが登録するスキル | 19 |
| Claude Code の同期キャッシュ (`synced` の下) | 10 |
| `~/.claude/skills/README.md` | 1 |
| `~/.agents/skills` に他ツールが入れたもの | マシンによる (このマシンでは 5。Android では 0) |

`opencode debug agents` は組み込みのエージェント (`build` / `plan` / `explore` / `general` など) も出すので、件数ではなく、正本の subagent の名前が全て含まれるかで判定する。

`~/.config/opencode/agents/*.md` は生成物で、frontmatter の先頭に `# generated by ...` が入り `drs` / `hms` のたびに上書きされる。**手で編集しない。**手で流し直すときは次の 1 本。

```bash
~/.claude/scripts/sync-subagents.ts ~/dev/github.com/skanehira/dotfiles/agents/subagents \
  ~/.config/opencode/agents opencode
```

## Claude 綴りの読み替え

スキル・subagent・ルールの本文は Claude Code 向けの語彙で書かれている。OpenCode 上では次のように読み替える。

| Claude Code の記述 | OpenCode での読み替え |
| --- | --- |
| `AskUserQuestion` | `question` |
| `TodoWrite` / `TaskCreate` / `TaskUpdate` | `todowrite` |
| `Agent` ツール | `task` |
| `Skill` ツールでの呼び出し | 対応するスキルをスキル名で呼ぶ |
| `Explore` (subagent 型) | 組み込みの `explore` |
| `general-purpose` (subagent 型) | 組み込みの `general` |
| `WebFetch` | `webfetch` |
| `WebSearch` | web search |
| `run_in_background` | バックグラウンド実行 (結果を受け取らないまま先へ進む起動)。付けない起動は、起動した subagent の完了を待ってから次の手順へ進む (互いに独立な複数の起動は並列でよい) |
| `claude -p` | `opencode run` |
| `CLAUDE.md` (指示ファイル名として) | `AGENTS.md`。ただし共通の正本を指す記述は `~/.claude/CLAUDE.md` をそのまま Read する |
| `~/.claude/guidelines` | 同じパスをそのまま読む (同一実体) |
| `~/.claude/skills` | 同じパスか `~/.agents/skills` (どちらも同一実体) |
| `~/.claude/agents` | `~/.config/opencode/agents` |
| `~/.claude/scripts` | 同じパスをそのまま実行する (同一実体。Claude Code 用のパスに見えても同じマシン上のファイル) |
| `~/.claude/knowledge-profile.md` | 同じパスをそのまま読み書きする (同一実体。`utility-doc-reading` が使う) |
| `plan mode` | `plan` エージェント |
| `$ARGUMENTS` | 起動時にスキルへ渡された引数 (無ければユーザーの依頼文) |
| `scratchpad` (セッション固有の作業ディレクトリ) | git 管理外の一時ディレクトリ。セッションで最初に要ったときに `mktemp -d` で 1 つ作ってパスを報告し、以後はセッションの終わりまで同じパスを使う |

## 読み替えで吸収できないもの

- **ツールの呼び出し方**: 正本はツールの呼び出し例 (引数つき) を載せず、何を聞くか・何を起動するかの意図だけを書く。引数は自分のツールのスキーマで組み立てる。本文に残るツール名は上の表で読み替え、スキルの frontmatter の `allowed-tools` は下の frontmatter の項、subagent の `tools` は「3 者で表現できない subagent の属性」節に従う
- **選択式の質問の形**: `question` が受け付ける選択肢の数と複数選択の可否は確かめていない。Codex の binding と同じ線を引き、4 択以上や複数選択の質問は、選択肢を番号付きでメッセージに並べ、番号で答えてもらう
- **非対話実行 (`opencode run`)**: `question` は使えない。`~/.claude/CLAUDE.md`「エスカレーション」の自律モード規定に従い、前提と選択の根拠を出力に明示して前進する
- **`task` に渡す `model` / `subagent_type`**: subagent の生成物に表現手段が無く落ちるので、**親のモデルを継承する**。定義が無い名前を指している場合は組み込みの `explore` / `general` で代替するか、同一セッション内で逐次実行して報告に明記する
- **スキルの相互呼び出し**: `slide-plugin:*` / `document-skills:*` のような Claude 専用プラグインのスキルが指定されている場合は、その旨を伝えて代替手段を提案する
- **`chrome-devtools` の MCP ツール**: **未配布**。`opencode.json` に MCP の設定が無い。必要になったら報告して指示を仰ぐ
- **skill の frontmatter** (`allowed-tools` / `model` / `argument-hint` 等): OpenCode が読むのは `name` (表示名) / `description` / `metadata` の 3 つだけである。制約として書かれている内容は本文と同じ重みで自分で守る
- **`/model` コマンドと `Fable` / `Mythos` の tier 名**: Claude Code 固有。セッションモデルの切り替え手段と世代名は自分のランタイムのものに読み替える
- **`ScheduleWakeup`**: OpenCode に相当機能が無い。バックグラウンドタスクの追跡は自分から状態を取りに行く運用で代替する

ここに無い Claude 固有の記述に出会ったら、勝手に読み替えず**その旨を報告して指示を仰ぐ**。

## 3 者で表現できない subagent の属性

変換スクリプト (`dotfiles/agents/scripts/sync-subagents.ts`) が Markdown に出すのは `description` と `mode: subagent` の 2 キーだけである。正本の frontmatter にある以下は OpenCode 側に届かない。

- **`name`**: OpenCode は subagent 名を**ファイル名から決める**。正本の `name` がファイル名になるので識別は保たれるが、frontmatter には出さない
- **`tools` (ツールの許可リスト)**: 正本のカンマ区切り文字列は OpenCode の権限設定と形式が違う。制限が要るなら本文に禁止事項として書く
- **`model`**: OpenCode は `provider/model-id` の形を要求し alias が使えない。世代交代に追従できないので生成物に書かない。subagent は**親のモデルを継承する**
- **`context: fork`**: 相当概念が無い

## hooks は OpenCode では動かない

**OpenCode に hooks は配られていない。** 自作の deny する hook は無い。そのうえ OpenCode は、シェルコマンドを hook として登録する仕組みを持たない。拡張手段は TypeScript のプラグインだけで、コマンドの終了コードで操作を拒否するゲートは作れない。

dev-impl の修正の周回の打ち切り (収束の判定とレビューの上限) は**自律遵守**である。
