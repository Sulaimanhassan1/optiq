# Optiq · Internal TestFlight beta

Scope: the owner’s iPhone and iPad only. This is not a public App Store release or a browser build. Android continues on its separate track. The iOS target is universal (iPhone and iPad) with bundle ID `com.edgecraftlabs.optiq`. Do not change the ID or replace an installed vault to make a test pass.

## Before archiving

- On a Mac, use an App Store Connect-supported Xcode/SDK and the project's Flutter version. Fetch `optiq/testflight-beta` in a clean checkout without disturbing any local Optiq changes.
- In Xcode open `ios/Runner.xcworkspace`, choose the Runner scheme, and confirm the Apple Developer team owns the bundle ID. In App Store Connect verify the existing app record, or create one only if none exists for that ID. Use the next unused build number from App Store Connect.
- Verify the core workflow in iPhone and iPad simulators before archiving. Seed the existing synthetic `ios/RunnerUITests/ocr-sample.png` through the simulator photo library. Follow the README UI-test command, one simulator at a time. The OCR smoke test now checks that the saved scan and its transcript both render after a full app relaunch. It does not verify camera capture or PDF text search.

## Upload and private testing

1. Run `flutter pub get`, `flutter analyze`, and `flutter test`. Resolve any failures rather than disabling checks.
2. Confirm the release configuration signs with the intended team. Set the unused build number (for example through Flutter's `--build-number`), archive from Xcode or with `flutter build ipa`, and validate the archive in Xcode Organizer. If exporting rather than uploading in Organizer, use the App Store Connect export method, not development or ad hoc distribution.
3. Check App Store Connect's encryption questions against the actual build. Optiq uses AES-256-GCM through the Dart cryptography library for local PDFs, and holds the key in iOS Keychain. Do not set an exemption or an export-compliance value without confirming it applies. [Apple's export compliance instructions](https://developer.apple.com/help/app-store-connect/manage-app-information/determine-and-upload-app-encryption-documentation/).
4. Distribute to the owner's internal TestFlight group only. No external invites, public link, or App Store submission. Wait for processing and verify the selected build is available to the intended tester. [Apple's internal testing instructions](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/).

## What to test

Use a synthetic letter page and receipt. After installing TestFlight's build, switch to Airplane Mode with Wi-Fi off.

| Check | Expected result |
| --- | --- |
| Scan a crooked page and import a receipt | Capture/import starts normally; cancel or denied access returns to a usable screen. |
| Review crop and English OCR | Crop can be turned on and reverted; recognized text can be copied and contains the known phrase. |
| Save with and without searchable text | The scan remains on page one; the opt-in PDF adds a transcript; image-only remains one page. Search for the known phrase in an external PDF reader. |
| Close the app and reopen both files | Both files remain in the same encrypted local library and open offline. |
| Share and cancel on both devices | iPad popover anchors correctly; canceling doesn't remove the saved PDF. |

**Tester note:** Try a crooked page and a receipt offline. Check the crop, copy the English text, save a searchable PDF, and reopen it after closing the app. Please send the device model, iOS/iPadOS version and the step that failed, using sample documents only. The library is local; don't rely on this beta as the only copy of an important scan.

The branch can hold the source and test plan without a signed archive. Do not mark “ready in TestFlight” until Apple has processed the actual build and the owner's tester can access it.
