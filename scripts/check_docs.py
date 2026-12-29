"""작업 문서가 가리키는 파일, 함수, 테스트가 실제로 있는지, 커밋하자마자 틀려질 말이 없는지 확인한다.

예외가 필요하면 그 줄에 "doc-allow: 이유, 만료일(YYYY-MM-DD), 승인자"를 적는다.
"""
from datetime import date
from pathlib import Path
import re
import sys
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]
DOCS = ["AGENTS.md", "HANDOFF.md", "README.md"]

STALE = [
    (r"아직 커밋하지|커밋하지 않(?:은|았)|푸시하지 않(?:은|았)|커밋에서 (?:분리|제외)|커밋 기준|로컬 수정본|기준 커밋 `",
     "커밋과 푸시 상태는 문서에 적지 마세요. git status -sb와 git log가 알려 줍니다."),
    (r"(?:테스트|Testing)\s*\d+개|\d+개\s*(?:테스트(?:가|를|로|와|\b)|모음)", "테스트 수는 문서에 적지 마세요. scripts/check.py가 셉니다."),
]


def allowed(line):
    match = re.search(r"doc-allow:\s*[^,]+,\s*(\d{4}-\d{2}-\d{2}),\s*\S+", line)
    return bool(match) and date.fromisoformat(match[1]) >= date.today()


def problems(root, line):
    for pattern, fix in STALE:
        if match := re.search(pattern, line):
            yield f"'{match[0]}'  {fix}"
    for target in re.findall(r"\]\(([^)#\s]+)[^)]*\)", line):
        if not re.match(r"\w+:", target) and not (root / unquote(target)).exists():
            yield f"{target}가 없습니다. 옮긴 곳으로 고치거나 링크를 지우세요."
    # [파일](경로.swift)의 `이름`, `이름`
    for target, names in re.findall(r"\]\(([^)\s]+\.swift)\)의 ((?:`[^`]+`(?:, |와 |과 )?)+)", line):
        path = root / unquote(target)
        if not path.exists():
            continue
        code = path.read_text(encoding="utf-8")
        for name in re.findall(r"`([^`(]+)[^`]*`", names):
            declared = rf"func {re.escape(name)}\("
            wanted = rf"@Test\((?:(?!\bfunc )[\s\S])*{declared}" if "Tests/" in target else (
                rf"\b(?:func|var|let|case|struct|class|enum)\s+{re.escape(name)}\b")
            if not re.search(wanted, code):
                yield f"{path.name}에 {name}이 없습니다. 지금 이름으로 고치거나, 지킬 동작이 사라졌으면 그 줄을 지우세요."


def check(root):
    issues = []
    for name in DOCS:
        for number, line in enumerate((root / name).read_text(encoding="utf-8").splitlines(), 1):
            if not allowed(line):
                issues += [f"{name}:{number}  {problem}" for problem in problems(root, line)]
    if issues:
        raise SystemExit("\n".join(issues))
    print(f"문서 검사 통과  {', '.join(DOCS)}")


if __name__ == "__main__":
    check(Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else ROOT)
