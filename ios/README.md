# META for iPad — unsigned build

This is the native iPad shell for the online META workspace at
https://meta-modular-workspace.onrender.com/.

- iPad only; iPadOS 16 or later; portrait and landscape.
- Persistent WebKit website data, native navigation, and native file export.
- The current META website supplies the workspace and construction editor.
- Internet access is required to load the workspace. This is not an offline edition.

## Output

The GitHub Actions workflow builds `META-unsigned.ipa` with Apple's iPhoneOS SDK.
The archive contains `Payload/META.app` and an arm64 device executable. It does
not contain a distribution signature or a provisioning profile. It cannot be
installed directly by tapping it in Files on an ordinary iPad.

Sign it with your own authorized Apple signing identity and a provisioning
profile that permits the target iPad, using your existing signing and
installation tool. A signing tool may need to change the bundle identifier to
one permitted by its profile. The default identifier is
`com.zueseusth.meta.workspace`.

For a conventional signed build, open `META.xcodeproj` in Xcode, choose the META
target, select your team in Signing & Capabilities, then archive and export with
the appropriate distribution method. No signing credentials are stored here.

## Reproduce the unsigned device build

From the repository root on a Mac with Xcode:

```sh
bash ios/build-unsigned.sh
```

The result is written to `build/artifacts/META-unsigned.ipa`, accompanied by
`SHA256SUMS.txt`, `BUILD_REPORT.txt`, and this README. The CI workflow also
attempts to build and launch the same code on an available iPad simulator. Its
report records whether that check ran, and an optional screenshot records the
observed simulator screen. A simulator launch is not a physical-device test or
a signing verification.

## Data and uploads

Website data is stored within this app's WebKit container; existing Safari
data is not automatically imported. Use META's Import / Export workspace
features or its configured cloud login to move your existing work. Camera and
microphone privacy descriptions are used only if you choose to capture a photo
or video in an attachment picker. The app does not automatically request camera
or microphone access.

Apple references:
- https://developer.apple.com/documentation/xcode/distributing-apps-to-your-development-devices
- https://developer.apple.com/help/account/provisioning-profiles/create-an-ad-hoc-provisioning-profile/
