# LicenseMark

[![iOS tests](https://github.com/keremsek99-wq/licensemark-ios/actions/workflows/ios-check.yml/badge.svg)](https://github.com/keremsek99-wq/licensemark-ios/actions/workflows/ios-check.yml)

SwiftUI · iPhone · iOS 17+ · 0.8.0 (8)

LicenseMark is a bilingual study app for California contractor Law and Business topics. Its [question bank](Sources/questions.json) contains 150 original practice questions in English and Spanish, with explanations and source links.

## Try the three-question warm-up

1. Choose an answer under **Place the ad**. Read the explanation and tap **Save for later** if you want to bookmark the question.
2. Follow **Next · Price the job** and **Next · Set the deposit**. Each answer gives immediate feedback.
3. Tap **See what to practice** for results and a suggested set. Choose **Back to study** to return home.

On return, the app reopens your current round or results. The study screen suggests a practice set based on your history. The free edition has 40 questions across all seven topics, bookmarks, mistake review, the 10-question diagnostic and the 14-question mini mock. Ten questions cover rules that took effect in 2026.

Progress stays on the device. LicenseMark sets its own practice times and has no licensing board affiliation. Scores do not predict official exam results.

## Revisit a missed topic

After closing the results, choose **Last results** on the study screen. Under **All topics**, select a topic to see just those answers. The **Missed**, **Flagged** and **Blank** filters stay selected when you change topics. Flagged and blank filters appear when relevant.

Tap **Retry misses** for an untimed set containing only incorrect and unanswered questions in that selection. Correctly answered flags are left out. If the main practice button already offers the exact same set, use that button. On completion, the scorecard shows how many earlier misses you corrected. Completing another round replaces the detailed results, while the recent rounds list keeps prior scores. Reopening results never counts as another practice round.

## Try Exam plan

Choose your exam date on the study screen to see a free daily pace. Tap **Unlock all 150 questions** for the offer. It also appears once, when you return from your first finished round. Tap **Try a 7-day schedule** to see how the sample target changes from 11 to 22 questions a day. The example is free. Tap **Continue free** to leave it.

A one-time Pro purchase (USD 19.99) unlocks all 150 questions, the 100-question timed mock and the exam plan, which sets daily targets from your exam date, topic weights and past answers.

A pending approval stays visible when you close and reopen the offer during the session. If a request was declined, the recheck only looks for existing access. It does not initiate another purchase.

## Run locally

1. Open [LicenseMark.xcodeproj](LicenseMark.xcodeproj) in Xcode on macOS. Select the **LicenseMark** scheme and an iPhone simulator running iOS 17 or later.
2. Press **⌘R** to run or **⌘U** to run the [XCTest suite](Tests).
3. To simulate the one-time purchase, open **Edit Scheme → Run → Options → StoreKit Configuration** and select [Pro.storekit](Pro.storekit). Use **Restore purchases** to check access after relaunch.
4. For a sample results screen, add `--preview-return` to the Debug simulator launch arguments. The sample uses in-memory answers, separate from your saved work. Remove the argument to return to normal study.

Open the downloaded [Turkish browser demo](preview/LicenseMark.html) with JavaScript enabled. It stores data separately from the iOS app.

## App Store review requests

A round counts when it contains at least three questions and you answer them all before any timer expires. Your score does not affect eligibility.

The [review logic](Sources/ProAccess.swift) requires four completions at least 30 seconds apart and 24 hours since the first. It pauses for 15 minutes in the current session after viewing an offer or interacting with checkout and waits for a quiet moment with no keyboard, modal or purchase in progress. Requests are limited to one per version, at least 120 days apart, and three per rolling year. StoreKit decides whether to show a prompt. TestFlight suppresses it.

## Checks

`--preview-limit` opens the screen where the free edition ends.

Run `python3 tools/check.py` to validate the project and StoreKit settings. Test the browser demo with `node --test tools/*.test.cjs` on Node.js 22+.

On pushes and pull requests to `main`, the [iOS workflow](.github/workflows/ios-check.yml) runs both checks, verifies an unsigned iPhone Release archive and runs XCTest on a simulator. The `LicenseMark-launch` artifact keeps four screenshots for 14 days. `LicenseMark.png` shows first launch, `LicenseMark-return.png` shows a return visit and `LicenseMark-pro.png` shows the Pro example. To open that screen directly, pass `--preview-pro` to a Debug build in Simulator.

## Release checks and internal testing

Before external testing, verify the app record for `com.keremsekerci.licensemark` and the non-consumable product `com.keremsekerci.licensemark.pro` in App Store Connect. Xcode’s local catalog applies only to Debug launches.

Run the [TestFlight workflow](.github/workflows/testflight.yml) manually on `main`. Restrict the `testflight` environment to `main` with a trusted reviewer before adding these credentials.

| Environment secret | Value |
| --- | --- |
| `IOS_DIST_P12_BASE64` | Apple Distribution certificate and private key as base64-encoded PKCS#12 |
| `IOS_DIST_P12_PASSWORD` | Password for the PKCS#12 file |
| `PROFILE_APP_BASE64` | Base64-encoded App Store provisioning profile for this app and certificate |
| `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64` | Team App Store Connect API key ID, issuer ID and base64-encoded private key for upload only |

Use an unused build number. `export-only` verifies the signed archive, exports an IPA and discards it. `upload-internal` sends the build to Apple for internal testing. Check processing and manage testers in App Store Connect. The workflow neither invites testers nor submits to App Review.

**First device check** — Switch languages during the warm-up and verify that your answers and bookmarks survive relaunch.
