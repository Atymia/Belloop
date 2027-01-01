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

1. Done: version 1.0 (build 15, with the three-page first-launch guide) is live on the App Store since 16 December 2026, tag `v1.0`. Free, nothing to buy. Build 14 was the first submission, tag `v1.0-build14`.
2. Next, version 1.0.1 (build 16). Done and on `main`, not on the App Store yet:
   - Done: sweet recipes that aren't in TheMealDB's "Dessert" category (breakfast pastries, poffertjes) now show under Sweet. `SweetRule` decides from the ingredients. Blini stays under Savory: nothing in it is sweet.
   - Done: switching between Savory and Sweet while recipes load can't leave the spinner there forever.
   - Done: new rating rule. Ask after 5 products added or 1 "Used it", never on the first day, once per version, and only right after adding a product or answering "Used it". Never on opening the app, after a delete or after a cancelled add.
3. Version 1.1: a one-time "Belloop Plus" purchase (StoreKit) that unlocks sharing the pantry with family, plus a Home Screen widget, "food you saved" stats, a weekly recap of food saved and food thrown away, a "Used it" button in the Pantry next to Delete, and fridge/freezer places. Scanning, reminders and recipes stay free. Sharing needs its own Core Data or CloudKit layer, because SwiftData can't share.
