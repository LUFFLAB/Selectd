"""거절된 문구와 화면 구성, 그리고 정해 둔 한 곳을 거치지 않는 코드를 찾는다.

거절 목록의 원본은 LUFFLAB 작업 공간의 docs/rejected-copy.json이고, scripts/rejected-copy.json은 CI에서 쓰는 사본이다.
원본을 고친 뒤에는 python3 scripts/check_ui_copy.py --sync를 실행한다.
예외가 필요하면 그 줄에 "copy-allow: 이유, 만료일(YYYY-MM-DD), 승인자"를 적는다.
"""
from datetime import date
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "Selectd" / "Selectd"
WIDGET = "SelectdWidget/SortWidget.swift"
SNAPSHOT = Path(__file__).with_name("rejected-copy.json")
SOURCE = ROOT.parents[1] / "docs" / "rejected-copy.json"

# 문장 속에서는 써도 되지만 그것만으로 버튼이나 제목이 되면 안 되는 말
LABELS = [
    (r"나중에|전체기간", "넘기거나 미룬 상태를 글로 설명하지 마세요. 날짜는 달력에서 사진으로 보여 주세요."),
    (r"정리시작|%d개정리", "사진을 바로 보여 주세요. 별도의 시작 버튼은 빼세요."),
    (r"나머지\\\(.+?\)장삭제", "나머지를 한꺼번에 버리는 문구는 빼세요. 격자에서 직접 고른 사진만 버립니다(RollGridView)."),
]

# 한 파일만 할 수 있는 일. 다른 파일에서 하면 그 파일이 맡은 확인을 건너뛰게 된다.
OWNERS = [
    (r'"(?:common\.(?:photo|video)Count|feed\.left(?:Videos)?|grid\.selected(?:Videos)?)"', ["App/Tally.swift"],
     "수와 단위는 Tally의 total, left, selected로 만드세요."),
    (r"\bdeleteAssets\b", ["Core/Services/TrashManager.swift"],
     "원본은 TrashManager.deleteFromLibrary로만 지우세요. 하나라도 없으면 멈추는 확인이 거기 있습니다."),
    (r"\.requestImage\w*", ["Core/Services/PhotoLibraryService.swift", "Core/Services/PhotoSurvey.swift", "Core/Services/Deck.swift"],
     "사진은 ShotImage나 PhotoLibraryService.images로 받으세요. 멈춤과 다시 받기가 거기 있습니다. 위젯은 WidgetPicture.fetch로 받으세요."),
    (r"\bseen\.show\b", ["Features/Feed/ShotImage.swift", "Features/Clips/ClipPlayerView.swift", WIDGET],
     "사진을 본 것으로 치는 일은 실제로 그린 ShotImage와 ClipStage, 위젯만 합니다."),
]


def allowed(line):
    match = re.search(r"copy-allow:\s*[^,]+,\s*(\d{4}-\d{2}-\d{2}),\s*\S+", line)
    return bool(match) and date.fromisoformat(match[1]) >= date.today()


def shared_rules():
    rules = json.loads(SOURCE.read_text(encoding="utf-8"))["copyRules"]
    return [{key: rule[key] for key in ("id", "pattern", "flags", "why", "fix")}
            for rule in rules if rule["id"].startswith("selectd-")]


def sync():
    SNAPSHOT.write_text(json.dumps(shared_rules(), ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"{SNAPSHOT.relative_to(ROOT)}를 {SOURCE}와 맞췄습니다.")


def rejected():
    rules = json.loads(SNAPSHOT.read_text(encoding="utf-8"))
    # 작업 공간 밖이나 CI에는 원본이 없으므로 사본으로만 검사한다.
    if SOURCE.exists() and rules != shared_rules():
        raise SystemExit("거절 목록의 사본이 원본과 다릅니다. python3 scripts/check_ui_copy.py --sync를 실행하고 함께 커밋하세요.")
    return [(rule["id"], re.compile(rule["pattern"], re.I if "i" in rule["flags"] else 0), rule["fix"]) for rule in rules]


def catalog_values(node):
    if isinstance(node, dict):
        if "stringUnit" in node:
            yield node["stringUnit"]["value"]
        else:
            for child in node.values():
                yield from catalog_values(child)


def labels(path, text):
    if path.suffix == ".xcstrings":
        for key, entry in json.loads(text)["strings"].items():
            for value in catalog_values(entry.get("localizations", {}).get("ko", {})):
                yield key, value
    else:
        for number, line in enumerate(text.splitlines(), 1):
            if not line.lstrip().startswith("//") and not allowed(line):
                for value in re.findall(r'"((?:[^"\\]|\\.)*)"', line):
                    yield number, value


def matches(pattern, text):
    lines = text.splitlines()
    for match in pattern.finditer(text):
        first = text.count("\n", 0, match.start())
        last = text.count("\n", 0, max(match.start(), match.end() - 1))
        if not any(allowed(line) for line in lines[first:last + 1]):
            yield first + 1


def unused(swift):
    """만들어 놓고 아무도 쓰지 않는 타입. 남아 있으면 다음 사람이 지금 방식인 줄 알고 베낀다."""
    code = {path: re.sub(r"(?m)^[ \t]*//.*$", "", path.read_text(encoding="utf-8")) for path in swift}
    everything = "\n".join(code.values())
    for path, text in code.items():
        for match in re.finditer(r"(?m)^(@main\s+)?(?:@\w+(?:\([^)]*\))?\s+)*(?:\w+ )*?(?:struct|class|enum|actor|protocol) (\w+)", text):
            if not match[1] and len(re.findall(rf"\b{match[2]}\b", everything)) == 1:
                yield path, text.count("\n", 0, match.start(2)) + 1, match[2]


def check(app):
    swift = sorted(app.rglob("*.swift")) + sorted((app.parent / "SelectdWidget").rglob("*.swift"))
    catalogs = sorted(app.rglob("*.xcstrings"))
    if not swift or not catalogs:
        raise SystemExit(f"{app}에서 앱 Swift 파일과 문자열 카탈로그를 모두 찾을 수 없습니다.")
    rules = [rule for rule in rejected() if not rule[0].startswith("selectd-store-")]
    issues = set()
    for path in swift + catalogs:
        name = path.relative_to(app if path.is_relative_to(app) else app.parent)
        text = path.read_text(encoding="utf-8")
        for location, value in labels(path, text):
            compact = re.sub(r"\s+", "", value).rstrip(".!")
            for pattern, fix in LABELS:
                if re.fullmatch(pattern, compact):
                    issues.add(f"{name}:{location}  {fix}")
        for rule, pattern, fix in rules:
            for line in matches(pattern, text):
                issues.add(f"{name}:{line}  [{rule}] {fix}")
        if path.suffix == ".swift":
            code = re.sub(r"(?m)^[ \t]*//.*$", "", text)
            for pattern, owners, fix in OWNERS:
                if name.as_posix() not in owners:
                    for line in matches(re.compile(pattern), code):
                        issues.add(f"{name}:{line}  {fix}")
    for path, line, name in unused(swift):
        issues.add(f"{path.name}:{line}  {name}을 쓰는 곳이 없습니다. 지우세요.")
    if issues:
        raise SystemExit("\n".join(sorted(issues)))
    print(f"문구 검사 통과  Swift {len(swift)}개, 문자열 카탈로그 {len(catalogs)}개, 거절 목록 {len(rules)}개")


if __name__ == "__main__":
    if sys.argv[1:] == ["--sync"]:
        sync()
    else:
        check(Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else APP)
