import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unicodedata
import unittest

import check_store


class StoreTests(unittest.TestCase):
    def check_titles(self, ko, metadata=""):
        with TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "store").mkdir()
            (root / "store/titles.json").write_text(json.dumps({"ko": ko}))
            if metadata:
                path = root / "Selectd/fastlane/metadata/ko/promotional_text.txt"
                path.parent.mkdir(parents=True)
                path.write_text(metadata)
            check_store.read_titles(root)

    def test_rejected_titles(self):
        for title in ("한 장씩 넘기는 사진 정리", "비슷한 사진은 한꺼번에", "용량 큰 동영상부터",
                      "지울 만한 사진이 먼저 보이는 홈", "여행과 장소로 묶어 보기",
                      "앱을 열지 않고 위젯에서도", "세 가지 크기의 위젯", "3가지 크기의 위젯!",
                      "지울만한 사진이\n먼저 보이는 홈", unicodedata.normalize("NFD", "세 가지 크기의 위젯")):
            with self.subTest(title=title), self.assertRaisesRegex(SystemExit, r"titles.json.*ko/1"):
                self.check_titles([title])

    def test_metadata(self):
        for promo in ("앱을 열지 않고 위젯에서도", "앱을 열지 않고\n위젯에서도",
                      "비슷한 사진은\n한꺼번에\n\n나란히 놓고 비교해 보세요."):
            with self.subTest(promo=promo), self.assertRaisesRegex(SystemExit, "promotional_text.txt"):
                self.check_titles(["홈 화면 위젯 지원!"], promo)

    def test_other_uses_of_same_words(self):
        self.check_titles(["테마별 추천 정리", "홈 화면 위젯 지원!"], "비슷한 사진은 한꺼번에 고를 수 있어요.")

    def test_original_two_line_heading_does_not_fit(self):
        with TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "store").mkdir()
            path = Path("store/titles.json")
            titles = json.loads((check_store.ROOT / path).read_text())
            for text in ("Clean up photos\none swipe at a time", "Clean up photos one swipe at a time"):
                titles["en"][0] = text
                (root / path).write_text(json.dumps(titles))
                with self.subTest(text=text), self.assertRaisesRegex(SystemExit, "en/1"):
                    check_store.check(root)
