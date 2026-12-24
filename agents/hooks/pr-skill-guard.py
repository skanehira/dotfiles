#!/usr/bin/env python3
"""Claude Code の PreToolUse hook。workflow-create-pr スキルを通さない `gh pr create` を止める。

AGENTS.md「実装時」の規則 (PR は最初から /workflow-create-pr で作る) は、文だけでは守られなかった。
PR #294・#299・#377 で gh pr create が直接打たれ、うち 2 件は開発者に指摘された。
そこで、同じセッションの記録を読んで判定する。直前に成功した `gh pr create` より後に
workflow-create-pr スキルの起動 (Skill ツールか /workflow-create-pr のコマンド) が無ければ拒否する。
失敗した `gh pr create` は数えないので、スキルの中で作り直しても止まらない。
subagent からの呼び出しは記録が親と別なので、判定せずに通す。記録を読めないときも通す。
スキルを使えない事情を開発者に示して了承を得たときは、コマンドに ALLOW_DIRECT_PR=1 を含めると通る。

単体で試す: python3 pr-skill-guard.py --check <transcript.jsonl>
"""

import json
import re
import sys

SKILL = "workflow-create-pr"
PR_CREATE = re.compile(r"\bgh\s+pr\s+create\b")
BYPASS = "ALLOW_DIRECT_PR=1"

REASON = (
    "gh pr create を直接打っています。PR は最初から /workflow-create-pr スキルの手順で作ります "
    "(AGENTS.md「実装時」)。スキルを起動してから作り直してください。"
    "スキルを使えない事情があるときは、PR を作る前にその理由を開発者に示して了承を得てください。"
    "了承を得たら、コマンドの先頭に ALLOW_DIRECT_PR=1 を付けると通ります。"
)


def read_entries(path):
    entries = []
    with open(path, encoding="utf-8", errors="ignore") as f:
        for line in f:
            try:
                entries.append(json.loads(line))
            except ValueError:
                continue
    return entries


def is_skill_command(text):
    """開発者が /workflow-create-pr (プラグイン名付きを含む) を打った発言か"""
    return "<command-name>" in text and SKILL in text


def allowed(entries, current_id=None):
    """直前に成功した gh pr create より後に、スキルが起動されているか"""
    invoked = False
    pending = set()
    for entry in entries:
        content = (entry.get("message") or {}).get("content")
        if entry.get("type") == "user":
            if isinstance(content, str):
                invoked = invoked or is_skill_command(content)
                continue
            for block in content or []:
                if not isinstance(block, dict):
                    continue
                if block.get("type") == "text" and is_skill_command(block.get("text") or ""):
                    invoked = True
                elif (
                    block.get("type") == "tool_result"
                    and block.get("tool_use_id") in pending
                    and not block.get("is_error")
                ):
                    invoked = False
        elif entry.get("type") == "assistant":
            for block in content or []:
                if not isinstance(block, dict) or block.get("type") != "tool_use":
                    continue
                if current_id and block.get("id") == current_id:
                    continue
                tool_input = block.get("input") or {}
                if block.get("name") == "Skill" and SKILL in str(tool_input.get("skill") or ""):
                    invoked = True
                elif block.get("name") == "Bash" and PR_CREATE.search(str(tool_input.get("command") or "")):
                    pending.add(block.get("id"))
    return invoked


def main():
    if len(sys.argv) == 3 and sys.argv[1] == "--check":
        print("通す" if allowed(read_entries(sys.argv[2])) else "止める")
        return
    data = json.load(sys.stdin)
    if data.get("tool_name") != "Bash":
        return
    command = (data.get("tool_input") or {}).get("command") or ""
    if not PR_CREATE.search(command) or BYPASS in command:
        return
    if data.get("agent_id"):
        return
    path = data.get("transcript_path")
    if not path:
        return
    try:
        entries = read_entries(path)
    except OSError:
        return
    if allowed(entries, data.get("tool_use_id")):
        return
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "deny",
        "permissionDecisionReason": REASON,
    }}, ensure_ascii=False))


if __name__ == "__main__":
    main()