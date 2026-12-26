"""배포 설정이 지금 프로젝트와 맞는지 확인한다. 배포 워크플로가 업로드 전에 실행한다.

버전을 올리고 심사를 요청하기 전에 멈추려고 따로 두었다. 이 명령은 아무것도 올리지 않는다.
"""
import json
from pathlib import Path
import plistlib
import re
import subprocess
import sys

import check_store

ROOT = Path(__file__).resolve().parents[1]
SHIPPED = {"com.apple.product-type.application", "com.apple.product-type.app-extension"}


def shipped(folder):
    """스토어에 올라가는 타깃과 그 Release 설정"""
    project = folder / "Selectd.xcodeproj/project.pbxproj"
    objects = json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-", project]))["objects"]
    for target in objects.values():
        if target.get("productType") in SHIPPED:
            for config in objects[target["buildConfigurationList"]]["buildConfigurations"]:
                if objects[config]["name"] == "Release":
                    yield target["name"], objects[config]["buildSettings"]


def problems(folder):
    fastfile = (folder / "fastlane/Fastfile").read_text(encoding="utf-8")
    signing = fastfile + "".join((folder / "fastlane" / name).read_text(encoding="utf-8") for name in ("Matchfile", "Appfile"))
    signing = re.sub(r"(?m)^\s*#.*$", "", signing)
    schemes = {path.stem for path in (folder / "Selectd.xcodeproj/xcshareddata/xcschemes").glob("*.xcscheme")}
    for scheme in re.findall(r'\bscheme:\s*"([^"]+)"', fastfile):
        if scheme not in schemes:
            yield f"Fastfile의 스킴 {scheme}이 프로젝트에 없습니다. {', '.join(sorted(schemes))} 가운데 고르세요."
    # fastlane은 Info.plist의 버전만 올리고, 빌드에는 MARKETING_VERSION이 들어간다.
    if "MARKETING_VERSION=" not in fastfile:
        yield "Fastfile이 올린 버전을 빌드에 넘기지 않습니다. gym의 xcargs에 MARKETING_VERSION을 넣으세요."
    versions, builds = {}, {}
    for name, settings in shipped(folder):
        info = plistlib.loads((folder / settings["INFOPLIST_FILE"]).read_bytes())
        for found, key, setting in ((versions, "CFBundleShortVersionString", "MARKETING_VERSION"),
                                    (builds, "CFBundleVersion", "CURRENT_PROJECT_VERSION")):
            for place, value in ((f"{settings['INFOPLIST_FILE']}의 {key}", info.get(key)), (f"{name}의 {setting}", settings.get(setting))):
                if value:
                    found[place] = value
                else:
                    yield f"{place}에 값이 없습니다. 빌드한 {name}에서 버전이 빠지거나 fastlane이 올리지 못합니다."
        bundle = settings["PRODUCT_BUNDLE_IDENTIFIER"]
        if f'"{bundle}"' not in signing:
            yield (f"{name}의 프로파일을 받는 설정이 없습니다. 애플 개발자 계정에 {bundle}의 배포용 프로파일을 만들고 "
                   f"Matchfile의 app_identifier에 넣으세요.")
    for title, found in (("버전", versions), ("빌드 번호", builds)):
        if len(set(found.values())) > 1:
            places = ", ".join(f"{place} {value}" for place, value in found.items())
            yield f"{title}이 서로 다릅니다. 빌드에는 프로젝트 설정의 값이 들어갑니다. 모두 같게 맞추세요. {places}"


def check(folder):
    issues = list(problems(folder))
    if issues:
        raise SystemExit("\n".join(issues))
    check_store.check(folder.parent)
    print("배포 설정 검사 통과  스킴, 버전, 프로파일")


if __name__ == "__main__":
    check((Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else ROOT) / "Selectd")
