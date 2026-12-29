"""앱스토어 제목과 배치를 검사하고 같은 제목으로 스크린샷을 만든다."""
import argparse
import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import unicodedata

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
        value = unicodedata.normalize("NFC", "".join(text.split())).rstrip(".!！")
        for name, pattern, fix in rules:
            if pattern.fullmatch(value):
                issues.append(f"{location}  [{name}] {fix}")

    for number, text in enumerate(titles["ko"], 1):
        if not isinstance(text, str):
            raise SystemExit(f"store/titles.json ko/{number}에 제목을 문자열로 넣으세요.")
        check_title(f"store/titles.json ko/{number}", text)
    for file in (root / "Selectd/fastlane/metadata/ko").glob("*.txt"):
        lines = file.read_text(encoding="utf-8").splitlines()
        for line, text in enumerate(lines, 1):
            if not text.strip():
                continue
            location = f"{file.relative_to(root)}:{line}"
            check_title(location, text)
            if line < len(lines) and lines[line].strip():
                check_title(location, text + lines[line])
    if issues:
        raise SystemExit("\n".join(issues))
    return titles


def check(root, render=None):
    titles = read_titles(root)

    def run(*folders):
        result = subprocess.run(
            ["xcrun", "swift", Path(__file__).with_name("store.swift"), *folders],
            input=json.dumps(titles).encode(), stderr=subprocess.PIPE,
        )
        if result.returncode:
            raise SystemExit(result.stderr.decode().strip() or "스토어 이미지 검사 실패")

    if render:
        captures, output = render
        if output.exists():
            raise SystemExit(f"새 출력 폴더를 지정하세요. {output}")
        output.parent.mkdir(parents=True, exist_ok=True)
        with TemporaryDirectory(dir=output.parent) as directory:
            run(captures, directory)
            Path(directory).rename(output)
    else:
        run()
    print("스토어 문구와 이미지 배치 검사 통과")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--render", type=Path, nargs=2, metavar=("캡처_폴더", "새_출력_폴더"))
    check(ROOT, parser.parse_args().render)
