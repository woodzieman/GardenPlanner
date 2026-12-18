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

### ios beta

```sh
[bundle exec] fastlane ios beta
```

Build and upload to TestFlight (requires API key)

### ios distribute

```sh
[bundle exec] fastlane ios distribute
```

Distribute an uploaded build to the external TestFlight group (BUILD_NUMBER=<n>, CHANGELOG=<text>)

### ios upload_ipa

```sh
[bundle exec] fastlane ios upload_ipa
```

Upload an already-built IPA to TestFlight (optional arg: IPA path)

### ios export_ipa

```sh
[bundle exec] fastlane ios export_ipa
```

Build an .ipa file for manual TestFlight upload (drag-and-drop)

### ios simulator

```sh
[bundle exec] fastlane ios simulator
```

Build for simulator (no signing, not for device)

### ios create_app_record

```sh
[bundle exec] fastlane ios create_app_record
```

Create the app record in App Store Connect

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
