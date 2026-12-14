# Belloop

An iOS app that helps people eat what they buy before it expires. You scan the barcode and the printed date, Belloop reminds you at 9:00 a few days before, and it finds real recipes (TheMealDB) for what's expiring plus anything else in the pantry. Born in challenge 2 of the Apple Developer Academy. Published by Francesco Esposito (individual developer account). Public repo, Apache 2.0.

## Working with Francesco

- Follow the `academy-app-workflow` skill. Reply in English unless he asks for Italian. Anything users or Apple will read must sound like a person wrote it.
- Don't start work he didn't ask for. Offer it in one line instead.
- One branch per change. Commit only the files you meant to change, then `gh pr create --fill`, `gh pr merge --merge`, back to main with `git pull`, delete the branch. Ask before pushing.
- After a code change, build with the command below and fix every error before handing over. For anything that needs a real device (camera, notifications, iCloud, Foundation Models), ask him to run it with ⌘R on his iPhone.

## Build

```
xcodebuild -project Belloop.xcodeproj -scheme Belloop -destination 'generic/platform=iOS Simulator' -quiet build
```

## Never

- Never commit `Belloop/Resources/Secrets.plist`. It holds the TheMealDB supporter key and is gitignored; `git status` must not list it.
- Xcode rewrites `Belloop/Resources/Localizable.xcstrings` on every build. Commit it only when you added or changed strings on purpose.
- Every new text the user sees needs English and Italian in `Localizable.xcstrings`.

## Code

- SwiftUI, SwiftData with CloudKit (private database only: SwiftData can't share records through CloudKit). Swift 5 language mode, default MainActor isolation. Minimum iOS 26.0, iPhone and iPad.
- Follow the latest Human Interface Guidelines. Native components first.
- Fix the general rule, never one product with an `if`. Test matching changes on a real list of product names.
- If you change how products match recipe ingredients, bump `IngredientNormalizer.version` so saved keywords get worked out again.
- Comments in plain English: the why, with the real example that caused the rule.

## Where things are

- `Belloop/Services/`: `OpenFoodFactsService` (barcode lookup and name search), `MealDBService` (recipes and `IngredientMatcher`), `IngredientNormalizer` (Foundation Models, or the Translation framework), `DateParser`, `NotificationManager`.
- Privacy policy and support page: the sibling repo `../belloop-privacy`, published with GitHub Pages.
- App Store Connect: "Belloop: Expiry Date Tracker", bundle ID `com.fraxexp.belloop`, App Store ID 6837314366. iCloud container `iCloud.com.fraxexp.belloop`. Contact: belloopapp@icloud.com.
- Build number: `CURRENT_PROJECT_VERSION` in the project file. Raise it by 1 for every TestFlight upload.

## Plan (December 2026)

1. Build 14 is version 1.0 for App Review. Free, nothing to buy.
   - About screen: remove the team list and the Academy line. Keep the name, the version and one sentence about the app. Add "Rate Belloop" and "Share Belloop" rows (App Store ID 6837314366) and "© 2026 Francesco Esposito".
   - Account: remove the "Sharing — Soon" placeholder row (placeholders get apps rejected under App Review guideline 2.1).
   - Edit Profile: remove the Username field and the footer about sharing. Keep the name and the photo.
   - Ask for a rating with Apple's review request after the third product marked as used (the counter is `stats.used`).
   - README: the iOS badge says 27+, the minimum is 26.
   - Build number 14. Francesco adds the TheMealDB key to `Secrets.plist` himself.
2. Version 1.1: a one-time "Belloop Plus" purchase (StoreKit) that unlocks sharing the pantry with family, plus a Home Screen widget, "food you saved" stats and fridge/freezer places. Scanning, reminders and recipes stay free. Sharing needs its own Core Data or CloudKit layer, because SwiftData can't share.
