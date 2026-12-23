"""Check the shipped Swift literals and catalog entries, including nested plural forms."""
import json
from pathlib import Path
import re
import sys

APP = Path(__file__).resolve().parents[1] / "Selectd" / "Selectd"
RULES = [
    (r"sort\.(?:start|swipe)|media\.review|moments\.sortSelected|한장씩정리|정리시작|%d개정리",
     "FeedView에서 사진을 바로 보여 주세요. 별도의 시작 버튼은 빼세요."),
    (r"deleteOthers|나머지(?:%l{0,2}d|[0-9]+|\\\(.+?\))장삭제",
     "나머지를 한꺼번에 버리는 문구는 빼세요. 격자에서 직접 고른 사진만 버립니다(RollGridView)."),
    (r"compare\.confirm|[AB]만남기기|체크하지않은사진은앱휴지통으로옮겨요|남길사진을골라주세요",
     "사진을 밀거나 격자에서 직접 고르게 하세요(FeedStage, RollGridView)."),
    (r"나중에|전체기간|추천묶음|(?:[0-9]+|%l{0,2}d)장(?:→|->)",
     "넘기거나 미룬 상태를 글로 설명하지 마세요. 날짜는 달력에서 사진으로 보여 주세요."),
    (r"이기기에서만사진을비교해요|비슷한사진은이기기안에서만찾아요|비슷한사진을비교하고남길컷을골라요",
     "사진을 바로 보여 주세요. 비교 방식에 대한 반복 설명은 빼세요."),
]


def catalog_values(node):
    if isinstance(node, dict):
        if "stringUnit" in node:
            yield node["stringUnit"]["value"]
        else:
            for child in node.values():
                yield from catalog_values(child)


def strings(path):
    if path.suffix == ".xcstrings":
        for key, entry in json.loads(path.read_text(encoding="utf-8"))["strings"].items():
            yield key, key
            for text in catalog_values(entry.get("localizations", {}).get("ko", {})):
                yield key, text
    else:
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            if not line.lstrip().startswith("//"):
                for text in re.findall(r'"((?:[^"\\]|\\.)*)"', line):
                    yield number, text


def check(app):
    swift = sorted(app.rglob("*.swift"))
    catalogs = sorted(app.rglob("*.xcstrings"))
    if not swift or not catalogs:
        raise SystemExit(f"{app}에서 앱 Swift 파일과 문자열 카탈로그를 모두 찾을 수 없습니다.")
    issues = set()
    for path in swift + catalogs:
        for location, value in strings(path):
            compact = re.sub(r"\s+", "", value).rstrip(".!")
            for pattern, fix in RULES:
                if re.fullmatch(pattern, compact):
                    issues.add(f"{path.relative_to(app)}:{location}  {fix}")
    if issues:
        raise SystemExit("\n".join(sorted(issues)))
    print(f"문구 검사 통과  Swift {len(swift)}개, 문자열 카탈로그 {len(catalogs)}개")


if __name__ == "__main__":
    check(Path(sys.argv[1]) if len(sys.argv) > 1 else APP)
