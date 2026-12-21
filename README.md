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
