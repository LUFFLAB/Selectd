fastlane documentation
----

# Installation

Make sure you have the latest version of the Xcode command line tools installed:

```sh
xcode-select --install
```

For _fastlane_ installation instructions, see [Installing _fastlane_](https://docs.fastlane.tools/#installing-fastlane)

# Available Actions

## iOS

### ios patch

```sh
[bundle exec] fastlane ios patch
```

patch 버전 업 후 App Store 배포 (1.0.0 → 1.0.1)

### ios minor

```sh
[bundle exec] fastlane ios minor
```

minor 버전 업 후 App Store 배포 (1.0.0 → 1.1.0)

### ios major

```sh
[bundle exec] fastlane ios major
```

major 버전 업 후 App Store 배포 (1.0.0 → 2.0.0)

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
