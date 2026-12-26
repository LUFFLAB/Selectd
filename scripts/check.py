"""Run the same checks on a Mac and on the CI runner without touching existing simulators."""
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile

import check_docs
import check_store
import check_ui_copy

ROOT = Path(__file__).resolve().parents[1]


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def require_full_run(summary):
    passed = summary["passedTests"]
    failed = summary["failedTests"]
    skipped = summary["skippedTests"]
    print(f"Swift Testing  통과 {passed}개, 실패 {failed}개, 생략 {skipped}개")
    if skipped:
        raise SystemExit("생략된 테스트가 있습니다. LibraryTests는 사진 접근 권한이 필요합니다.")
    if not passed or failed or summary["result"] != "Passed":
        raise SystemExit("PhotoCleanerTests 결과와 공유 스킴의 Test 설정을 확인하세요.")


def run_tests(device, workspace):
    build = workspace / "Build/Products/Debug-iphonesimulator"
    result = workspace / "tests.xcresult"
    common = [
        "xcodebuild", "-quiet", "-project", "Selectd/Selectd.xcodeproj", "-scheme", "PhotoCleaner",
        "-destination", f"platform=iOS Simulator,id={device}", "-derivedDataPath", workspace,
        "-parallel-testing-enabled", "NO",
    ]
    subprocess.run(["xcrun", "simctl", "bootstatus", device, "-b"], check=True, stdout=subprocess.DEVNULL)
    subprocess.run([*common, "build-for-testing"], check=True)
    app = build / "PhotoCleaner.app"
    with (app / "Info.plist").open("rb") as info:
        bundle = plistlib.load(info)["CFBundleIdentifier"]
    subprocess.run(["xcrun", "simctl", "install", device, app], check=True)
    subprocess.run(["xcrun", "simctl", "privacy", device, "grant", "photos", bundle], check=True)
    icon = check_ui_copy.APP / "Resources/Assets.xcassets/AppIcon.appiconset/Selectd.png"
    fixtures = [workspace / f"photo-{n}.png" for n in range(16)]
    for fixture in fixtures:
        shutil.copyfile(icon, fixture)
    subprocess.run(["xcrun", "simctl", "addmedia", device, *fixtures], check=True)
    subprocess.run([*common, "test-without-building", "-resultBundlePath", result], check=True)
    summary = output("xcrun", "xcresulttool", "get", "test-results", "summary", "--path", result)
    require_full_run(json.loads(summary))


def main():
    os.chdir(ROOT)
    check_ui_copy.check(check_ui_copy.APP)
    check_store.check(ROOT)
    check_docs.check(ROOT)
    with tempfile.TemporaryDirectory(prefix="selectd-tests-") as directory:
        device = output("xcrun", "simctl", "create", f"Selectd Checks {os.getpid()}",
                        "com.apple.CoreSimulator.SimDeviceType.iPhone-16")
        print(f"임시 iPhone 16에서 PhotoCleanerTests 실행  {device}", flush=True)
        try:
            run_tests(device, Path(directory))
        finally:
            subprocess.run(["xcrun", "simctl", "shutdown", device], stderr=subprocess.DEVNULL)
            subprocess.run(["xcrun", "simctl", "delete", device], check=True)


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        sys.exit(error.returncode)
