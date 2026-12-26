"""앱스토어 제목과 한국어 소개 문구를 검사한다."""
import json
from pathlib import Path

import check_ui_copy

ROOT = Path(__file__).resolve().parents[1]


def read_titles(root):
    path = root / "store/titles.json"
    try:
        titles = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        raise SystemExit(f"store/titles.json을 읽을 수 없습니다. {error}") from error
    if not isinstance(titles, dict) or not isinstance(titles.get("ko"), list) or not titles["ko"]:
        raise SystemExit("store/titles.json에 한국어 제목을 넣으세요.")
    rules = [rule for rule in check_ui_copy.rejected() if rule[0].startswith("selectd-store-")]
    issues = []

    def check_title(location, text):
        value = "".join(text.split()).rstrip(".!！")
        for name, pattern, fix in rules:
            if pattern.fullmatch(value):
                issues.append(f"{location}  [{name}] {fix}")

    for number, text in enumerate(titles["ko"], 1):
        if not isinstance(text, str):
            raise SystemExit(f"store/titles.json ko/{number}에 제목을 문자열로 넣으세요.")
        check_title(f"store/titles.json ko/{number}", text)
    for file in (root / "Selectd/fastlane/metadata/ko").glob("*.txt"):
        copy = file.read_text(encoding="utf-8")
        for line, text in enumerate(copy.splitlines(), 1):
            check_title(f"{file.relative_to(root)}:{line}", text)
        if len(copy.strip().splitlines()) > 1:
            check_title(file.relative_to(root), copy)
    if issues:
        raise SystemExit("\n".join(issues))
    return titles


def check(root):
    read_titles(root)
    print("스토어 문구 검사 통과")


if __name__ == "__main__":
    check(ROOT)
