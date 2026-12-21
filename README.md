# LicenseMark

[![iOS tests](https://github.com/keremsek99-wq/licensemark-ios/actions/workflows/ios-check.yml/badge.svg)](https://github.com/keremsek99-wq/licensemark-ios/actions/workflows/ios-check.yml)

SwiftUI · iPhone · iOS 17+ · 0.3.0

LicenseMark is a bilingual study app for California contractor Law and Business topics. Its [question bank](Sources/questions.json) contains 140 original practice questions in English and Spanish, with explanations and source links.

## Try a study session

1. Choose **Start diagnostic · 10**. Bookmark a difficult question and finish the set.
2. Review the explanations. Use **Missed** to revisit mistakes or **Saved** to revisit bookmarks.
3. Switch to Spanish to see the same study material in the other language.

The full bank, diagnostic, topic practice, timed sets of 14 or 100 questions and review tools are free. **Exam plan** is the optional Pro feature. It uses an exam date, topic weights and past answers to suggest a daily workload and focused practice.

Progress stays on the device. This is an independent study aid with no licensing board affiliation. Practice times are app settings. Scores do not predict official exam results.

## Run locally

1. Open [LicenseMark.xcodeproj](LicenseMark.xcodeproj) in Xcode on macOS. Select the **LicenseMark** scheme and an iPhone simulator running iOS 17 or later.
2. Press **⌘R** to run or **⌘U** to run the [XCTest suite](Tests).
3. To test the one-time Pro purchase locally, check **Edit Scheme → Run → Options → StoreKit Configuration** and select [Pro.storekit](Pro.storekit). Use **Restore purchases** to check access after relaunch.

For a separate Turkish browser demo, download [LicenseMark.html](preview/LicenseMark.html) and open it in a browser with JavaScript enabled. The demo and the iOS app have independent local data.

## Checks

Run `python3 tools/check.py` to validate the project and purchase configuration. GitHub Actions runs these checks and the XCTest suite on an iPhone simulator for pushes and pull requests to `main`.

With Node.js 22 or newer, run `node --test tools/*.test.cjs` for the browser demo tests. These tests use only built-in Node modules.

## Release checks and internal testing

The app uses `com.keremsekerci.licensemark` and a single non-consumable product, `com.keremsekerci.licensemark.pro`. Confirm the explicit identifier, App Store Connect record and purchase in the Apple team account before testing transactions. The local StoreKit catalog only affects Xcode's Debug launch.

The regular [iOS workflow](.github/workflows/ios-check.yml) builds an unsigned iPhone Release archive, checks its contents and runs simulator tests. The `LicenseMark-launch` artifact shows a fresh simulator launch and expires after 14 days. Signing credentials and distribution binaries are excluded from these artifacts.

The separate [TestFlight workflow](.github/workflows/testflight.yml) runs manually on `main`. Restrict the `testflight` environment to `main` with a trusted reviewer before adding credentials. Use a current Apple Distribution identity and a separate App Store profile for this exact app.

| Environment secret | Value |
| --- | --- |
| `IOS_DIST_P12_BASE64` | Base64-encoded distribution certificate and private key in PKCS#12 format |
| `IOS_DIST_P12_PASSWORD` | Password for the PKCS#12 file |
| `PROFILE_APP_BASE64` | Base64-encoded distribution provisioning profile matching this app and certificate |
| `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64` | Team App Store Connect API key ID, issuer ID and base64-encoded private key for upload only |

Start with `export-only` and an unused build number. The temporary runner verifies the signed archive, exports an IPA and discards it. Select `upload-internal` only when ready to send a build to Apple. It requests internal testing only. Check processing and tester access in App Store Connect. This workflow does not submit to App Review or invite testers.

**First device check** — Finish the diagnostic, switch languages and verify that missed questions and bookmarks survive relaunch.
