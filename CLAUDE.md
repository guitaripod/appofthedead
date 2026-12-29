# CLAUDE.md

Build a gamified iOS app that teaches users about afterlife beliefs across world religions using Duolingo-style mechanics.

## Project Overview
Create "App of the Dead" (aotd) - a native iOS learning app where users explore how different cultures and religions view the afterlife through bite-sized lessons, interactive quizzes, and game-like progression. Think Duolingo for comparative theology.

## Build Commands
- **Build project**: `xcodebuild -project aotd.xcodeproj -scheme aotd build`
- **Run tests**: `xcodebuild test -project aotd.xcodeproj -scheme aotd -destination 'platform=iOS Simulator,name=iPhone 17'`

## Key Technical Details
- **Database**: Uses GRDB.swift for SQLite database operations
- **UI Pattern**: Fully programmatic UIKit (no storyboards/XIBs)
- **Architecture**: MVVM pattern throughout
- **Target**: iOS 18.2+, iPhone only
- **Scene Management**: Root view controller set programmatically in `SceneDelegate.scene(_:willConnectTo:options:)`
- **Content Source**: `aotd.json` contains all learning paths, lessons, and quiz questions
- **Layout**: `App/` (entry point, services, database, MLX, shared UI), `Features/<Feature>/` (view controllers, view models and views per feature, including `Judgment` and `PathMap`), `Core/AppOfTheDeadCore` (Swift package with the content models `BeliefSystem`, `Lesson`, `Question`, `MasteryTest`, `Deity`; tests with `swift test --package-path Core/AppOfTheDeadCore`), `Resources/` (assets, catalogs, content JSON) and `Tests/aotdTests`

## Midgar platform
- **MidgarKit** from the monorepo's `packages/MidgarKit` by path (local package reference in `aotd.xcodeproj`, decision D15). The app target links the `MidgarKit` umbrella product.
- **Midgar ID**: `AotdMidgar` (App/Services) builds the identity, the gateway client and the read-only ledger store. The keychain group `cc.midgarcorp.shared` is in `App/aotd.entitlements`. No App Attest entitlement is needed: App Store and TestFlight builds attest in Apple's production environment regardless, and development builds attest in the sandbox, which the identity service accepts as the development tier.
- **Commerce**: registry engine `storekit2`: RevenueCat is not in the app (no import, no key, no linked product), and the ledger has no RevenueCat forward for it (no `RC_FORWARD_APP_OF_THE_DEAD`), so RevenueCat receives nothing about this app any more (D2). `AotdMidgar.store` is the one `MidgarStore`, in `Mode.purchases`, nil in a test host or a demo capture (`reachesMidgarServices`). `ProductIdentifier.entitlement` (`App/Models/AotdEntitlements.swift`) is the one table of product to entitlement: the store configuration (`AotdMidgar.storeConfiguration(directory:)`) and every gate read it, and `AotdEntitlementsTests` holds it equal to the registry's `[commerce.entitlements]` (keep both in step: a new product is a case of `ProductIdentifier`, a line in the registry table and a product in `Products.storekit`). The 28 products and their prices are the live App Store records (Ultimate $4.99, Oracle Wisdom $2.99, the three deity packs and 21 paths $0.99 each, Premium monthly $0.99 and annual $2.99; the one-time products from 2026-12-20 and Premium from 2026-12-22, D69, with no store trial since D22). The paywall lists Lifetime first and selects it, then Annual and Monthly (D69). Never change product ids or prices without the founder.
- **Access**: `StoreAccess` (`App/Services/`) is the observable access model over the store: `hasAllAccess` (`ultimate`: the Ultimate unlock and both subscriptions), `hasPathAccess(_:)` (FreePaths, all access or the `path_*` entitlement), `hasUnlimitedOracle` (`oracle_unlimited` or all access) and `hasDeityPack(for:)` (`deity_*`). It is refreshed on launch, after a purchase and a restore and on every `entitlementsChanged` and `purchaseApproved` the store announces, so an Ask to Buy approval, a promoted purchase, a refund or a lapse reach the screens without a call of the app; each change posts `StoreManager.entitlementsUpdatedNotification`. `EntitlementCache` keeps the last answer so a launch with no network opens what the person owns before the store has answered; only an answer from the store replaces it, and StoreKit's current entitlements cover every owner from before the move with no network. The demo switch `AOTD_DEMO_PREMIUM=1` (DEBUG) and `FreePaths` are unchanged.
- **Purchases**: `StoreManager` buys, restores and prices through the store (`PaywallProductProviding` keeps the paywall's completion API). Prices and periods come from StoreKit through `MidgarStore.products()`; there is no store trial (D22), and the paywall still shows a trial's terms if one were ever configured (`MidgarTrialPolicy`). A purchase confirms in the foreground scene. Ask to Buy is `PurchaseOutcome.pending` (the paywall says so and closes; the unlock arrives by itself), a cancel is silent, a failure is the sentence of `StorePurchaseError`. `start()` calls `reportPurchaseHistory()` once per install so earlier buyers reach their Midgar ID in the ledger. Promoted purchases are bought by the store itself (`PurchaseIntent`).
- **StoreKit testing**: `Products.storekit` at the app root holds every product and is the Run action's StoreKit configuration. `PurchaseStoreKitTests` (`Tests/aotdTests/Integration/`) runs under `StoreKitSuites` (serial) against a `URLProtocol` stub of the gateway (`GatewayStub`). A purchase in the test host needs a window scene (`hostScene()`). Run them on the iOS 27.1 runtime with the iPhone Duo device type; the first run on a fresh simulator can stall its purchases, up to failing every buying test (2026-12-21: 228 issues, all green on the rerun with `test-without-building`), so rerun once before reading a failure. `SKTestSession` cannot simulate a user cancel.
- **Review prompt**: `ReviewPrompt` asks through MidgarKit's shared `MidgarReviewPrompter` (`docs/review-moments.md` in the monorepo): a mastery test passed or a Soul Card shared is the peak; a lesson finished strong or flawless from the second on, or the Daily Omen read right, is a good moment; the first lesson and a steady result only add momentum, and a struggle carries nothing (the first lesson's results carry the reminder offer). `LegacyReviewState` carries the old ask history over.
- **Offers**: Marcus starts and stops campaigns in Libra; `MidgarOffers` is configured on the first line of `AotdMidgar.start()`. `PremiumPlans.onSale` puts a campaign's product (`soldAs`) and price in the place of the plan it lowers, that plan opens selected, and no other plan names a saving meanwhile. The ribbon hangs over Home, waits while the Premium Week or a purchase holds everything open, and opens the paywall as `.campaign`.
- **Report a Bug**: MidgarKit's Bug Board, installed in `AotdMidgar`, opened from Settings, the Home Screen quick action and the banner after a screenshot (see `docs/bug-board.md` in the monorepo).
- **China mainland** (`GenerativeFeatureVisibility`, `App/Services/`): `AotdMidgar.refreshModelRegion()` runs `MidgarModelRegion.shared.refresh` at launch and on each foreground. With `onDeviceGenerationAvailable` false (CHN storefront) the Oracle tab, its sidebar entry, the Judgment's Ask button, the deep link, Settings' voice and haptics, lesson term explanations, the book's Ask Oracle action and the Oracle copy in paywalls, the membership card, Path Preview and Profile go; the removal of a downloaded model stays. Products and prices are untouched and the Oracle Wisdom button is hidden, not removed. `OracleViewModel` never auto-loads a model while the Oracle is withdrawn.
- **Privacy**: `Resources/PrivacyInfo.xcprivacy`, `store/privacy-label.md` and the policy at `web/midgarcorp/src/content/legal/app-of-the-dead/privacy.html` move together.

## 2.0: The Judgment
- **Design**: `PapyrusDesignSystem` is the night palette lit by gold (the app is dark only: the window runs `.dark`, every dynamic color resolves to the night value), New York serif for display type and SF for reading. Every `Typography` face is already scaled with Dynamic Type: never wrap one in `UIFontMetrics.scaledFont` again (it throws). Tradition and deity colors go through `PapyrusDesignSystem.Colors.tradition(_:)`, which lifts the dark inks of `aotd.json` to read on black. `UnderworldBackdropView` is the starlit background with a glow in the tradition's color. The book reader keeps its own paper themes.
- **The Judgment** (`Features/Judgment`, scoring in `Core/AppOfTheDeadCore/Judgment.swift`): nine scenes from `JudgmentScript`, each answer weighting `Virtue`s and one naming a `DeathManner`; `JudgmentEngine` rules on six traditions (`Realm`) and picks a `SoulArchetype` with its Oracle guide. It is the first run (skipping starts the free Judaism path), opens from Home and from `appofthedead://judgment`, and its Soul Card (`SoulCardRenderer`, 1080 × 1920) shares with the App Store link. `JudgmentStore` keeps the `SoulRecord` (the verdict is always recomputed from it) and mirrors it to iCloud key-value storage. Abrahamic judgment is never ruled on. Copy lives in `JudgmentCopy`; every answer id needs its copy (`SoulCardRendererTests`).
- **Premium Week** (D26, D27): `PremiumWeek` (Core) is the seven-day phase math; `PremiumWeekPass` starts it at the Judgment's verdict for anyone who owns nothing, keeps the start in the keychain (never synchronizable), and announces the end once with the plans (`PaywallReason.premiumWeekEnded`). `StoreAccess.hasEverythingOpen` is ownership or the running week; offers wait while it holds. `AOTD_DEMO_WEEK=<days>|over` fakes it in DEBUG.
- **Sidebar** (`App/Sidebar`): MidgarUI's shared sidebar, one content for both devices: a drawer on the phone (a swipe over a tab's first screen, or the button at the leading end of its bar, which Home carries in its header) and the split view's own column on the iPad (`MidgarSidebarColumn`). `AotdSidebarOutline.content(_:)` is a plain function of `Facts`, so every rule is a unit test: the crown sells Premium until everything is open and its light stays on the floor after, then now (Premium Week, the next lesson, the day's omen, the Judgment while there is no verdict), the five places in the tab bar's order (`Place`), Your Journey (Soul Card, mistakes), four paths, the books being read and three guides. `AotdSidebarRecord` reads the database in one go off the main thread. `AotdSidebar` wires it to `AdaptiveNavigationContainer`: a place comes back as it was left, a lesson half done included, and goes to its first screen when it already stands in front; a locked item goes where Home sends it. A new place, or a new thing worth coming back to, belongs in the outline. `MIDGAR_SIDEBAR=open|end|drag|<item id>` drives it in DEBUG; after `AOTD_DEMO_WEEK=over` launch twice, since the first launch shows the week's end paywall over it.
- **Marks and plates**: `IconProvider.mark(_:pointSize:)` is the only way to a tradition's or a deity's mark: a `TraditionGlyph` (`App/Utilities`, the 21 drawn here because SF Symbols has none, such as the ankh, the mjolnir and the torii) or an SF Symbol. Never give a deity's `avatar` or a tradition's `icon` to `UIImage(systemName:)`. `NightPlate` (`App/UI`) draws every picture of one (paywall cards, sidebar posters and stills, the soul's portrait, book covers), always off the main thread.
- **Home**: the Soul Card or the invitation, the Premium Week chip and the Daily Omen (`DailyOmenService`: one multiple-choice or true-or-false question a day from every tradition, `DailyOmenSchedule` in Core; a right answer earns 10 XP, any answer keeps the streak).
- **Paths**: a tradition opens on `PathMapViewController` (lessons done, next, ahead, then the mastery crown, each stop's words beside it on the side the trail leaves open, all on the leading edge at the accessibility text sizes); lessons start from the map and return to it. A locked path's preview still plays lesson 1 straight away. Lessons are story cards (`LessonViewModel.cards`, about 280 characters of whole sentences each) then key terms, then the quiz.
- **Oracle**: `OracleVoice` answers with Apple's on-device model (`MidgarOnDeviceModel`) wherever Apple Intelligence runs and falls back to the Gemma download elsewhere; the book explanations use it too. `OraclePrompt` grounds each answer in sentences from the deity's own paths (`pathsByDeity`), keeps the last two turns, and forbids quoted scripture. `CompassionGuard` answers first-person self-harm messages in the app's own voice with findahelpline.com, never a persona's. A refusal reads "<deity> is silent on this". Replies share as cards (`OracleQuoteRenderer`). `AOTD_ORACLE_ASK=<question>` with `AOTD_DEMO_DEITY` asks the real model on launch (DEBUG).
- **Library** (`Features/Books`): the books being read are cards with their progress, every other shelf stands as covers (`BookCoverView`, bound once off the main thread and kept), a locked one dimmed with a lock.
- **Settings** (`Features/Settings`) is MidgarUI's `MidgarSettingsViewController` in the `.aotd` theme, embedded as a child: `SettingsMembershipCard` (free, Premium Week or member) and the Midgar card on top, then Purchases (Manage Subscription only for a current StoreKit subscription, Restore), Your Journey (Soul Card or the Judgment, Daily Reminder, Game Center), The Oracle (voice, Remove Downloaded Model with its size, streaming haptics for the downloaded model), Share & Support (rate, share, support mail), About (usage counts, `Licenses`, privacy, terms, version) and Delete Midgar ID. `SettingsLayout` decides the rows from a `SettingsState`, so every combination is a unit test (`SettingsViewModelTests`); `SettingsViewModel` reads the live state and runs restore, model removal and the ID deletion.
- **The paywall speaks about the person** (D37): `PaywallJourney` is what the device already knows (the Judgment's verdict and its guide, lessons finished, Oracle questions asked, achievements; `live()` reads it, nothing is sent anywhere) and `PaywallPersonalCopy` tells the subtitle and the benefit rows from it: the realm the verdict rules on a locked path of the six judged traditions and on the first lesson offer, the lessons finished from the third on, the questions asked at the Oracle limit, the guide and the six afterlives in the benefits. Every function answers nil below its threshold and the general line stays. `AOTD_DEMO_JOURNEY=first|unknown` stages the demo paywalls (default: the seeded learner with the demo verdict).
- **Paywall hero**: `PaywallStage` gives MidgarKit's shared Metal hero (`MidgarHeroView`) the opening's gold light with embers and a hand of plates drawn off the main thread (the soul the Judgment found, the path or deity the paywall stopped at, the paths walked, then the other traditions); it stands beside the close button on screens 700 pt and taller, pulses when the plan changes and celebrates for a second before the success screen, and `AOTD_DEMO_AFTER=<seconds>` delays a demo route until the launch has settled.
- **The opening** (`Features/Opening`): a new soul's first launch opens on a Metal scene before the Judgment: stars drift while the display settles, Charon's lantern crosses the Styx toward the viewer with embers rising and its light streaking the water, the app's name and tagline arrive in the glow, and the opening fades into the first-run Judgment by itself (a tap hands over once the name is up). `OpeningPolicy` shows it only when the Judgment is the first run; `AOTD_OPENING=1|0` forces it either way and `AOTD_OPENING_AT=<seconds>` holds one moment still for a screenshot (DEBUG). Do not simplify away: the curtain is its own window raised before the app is built (`SceneDelegate` builds a turn later), the stage draws on its own thread from a `CAMetalDisplayLink` asked for one rate (the display's fastest, kept to the end) and never a range, nothing moves fast before 0.75 s (the crossing sets off once eight frames in a row arrive on time), the words fade with `CABasicAnimation`s at the screen's full rate (never `UIView.animate`), and the curtain drops to 0.996 opacity once the app beneath is built so the Judgment is composited before the fade. The shader (`Opening.metal`, `OpeningUniforms` byte for byte with the Swift struct) needs no buffers or textures. Every run logs its pacing (`Opening stage in flight: ... fps of ... asked, ... late`); read it from a real device before calling a change done. Measured 2026-11-30 on a true first install: iPhone Air and iPad Pro M1 120.0 of 120 with 0 late frames through the crossing, the words and the hand-over; iPhone XS 60.0 of 60 with 0 late. The only late frames are in the first 0.75 s drift, where iOS settles the display after launch.
- **Screenshot rig** routes added: `judgment`, `judgment-scene` (`AOTD_DEMO_SCENE`), `judgment-weighing`, `judgment-verdict`, `path-map` (`AOTD_DEMO_PATH`).

## Core Features to Implement
1. **Learning Paths**: Multiple belief system tracks (Judaism, Christianity, Islam, Buddhism, etc.)
2. **Lesson Flow**: Content screen → Quiz questions → Progress update
3. **Question Types**: Multiple choice, matching, true/false with immediate feedback
4. **Gamification**: XP system, achievements, streaks, level progression
5. **Progress Tracking**: Unlock new paths, visual progress indicators.

## Development Patterns
- Follow the existing programmatic UI approach - no Interface Builder
- Use the PapyrusDesignSystem for all user interfaces
- Use UIStackView's heavily to simplify the layout code. UIStackView's are very configurable and performant.
- Always use the latest UIKit APIs like diffable datasource
- Use MVVM architecture for all screens
- Always unit test new view models.
- GRDB for all data persistence (models: User, Progress, Achievement, CompletedLesson)
- UIKit only - No SwiftUI
- Analyze `aotd.json` structure before implementing content loading
- Write and run unit tests for logic when adding new features.
- Keep view controllers focused - delegate business logic to view models. Use latest UIKit API like diffable datasource etc.
- Use coordinators for navigation flow between lessons and quizzes
- Prefer Protocol-Oriented-Programming over Object-Oriented-Programming
- **Logging**: Use `MidgarLog` (MidgarCore) for all logging, with the categories in `App/Utilities/LogCategories.swift` (`.database`, `.content`, `.learning`, `.gamification`, `.gameCenter`, `.purchases`, `.ui`, `.viewModel`, `.mlx`, `.performance`, `.general`); `Diagnostics` adds `logError`, `logUserAction` and timed activities on top. Never use `print()` statements. The file log is `Library/Logs/aotd.log`.
- **Code Style**: Never use comments or MARK statements - code should be self-documenting through clear naming and structure

## Test Organization
- **Tests are organized by feature area in the test target** for better discoverability while remaining in the test bundle
  - Example: `App/Models/User.swift` → `Tests/aotdTests/Models/UserTests.swift`
  - Example: `Features/Home/HomeViewModel.swift` → `Tests/aotdTests/ViewModels/HomeViewModelTests.swift`
- **Test directory structure mirrors source directory structure**:
  - `Tests/aotdTests/Models/` - Model tests
  - `Tests/aotdTests/Database/` - Database and JSON validation tests
  - `Tests/aotdTests/ViewModels/` - ViewModel tests
  - `Tests/aotdTests/Services/` - Service tests (Auth, Gamification, etc.)
  - `Tests/aotdTests/Integration/` - Integration tests that test flows across multiple components
- **Only write tests that provide real value**:
  - Test actual implementations, not stubs
  - Test business logic, data persistence, and complex operations
  - Skip trivial tests that don't add value
- **When adding tests**:
  - Place tests in the corresponding directory within Tests/aotdTests
  - Name tests as `<SourceFileName>Tests.swift`
  - For multiple test files testing the same class, use descriptive suffixes (e.g., `HomeViewModelSortingTests.swift`)

## Claude Working Principles
- **Before implementing**: Search for 2-3 similar patterns in the codebase to follow
- **For complex tasks**: Internally decompose into sub-problems before starting
- **After implementing**: Self-check the solution for edge cases and potential issues
- **Consider alternatives**: Think of 2-3 approaches and pick the best one
- **Gather context first**: Read relevant files and understand constraints before coding

## UI/UX Guidelines
- Beautiful, modern design. You are a master iOS designer. Design of the year award winner app.
- Distinct color themes per belief system. Color codes are in aotd.json
- Haptic feedback for all interactions, but according to Apple's Human Interface Guidelines
- Smooth animations for correct/incorrect answers
- Accessibility: VoiceOver labels, Dynamic Type support
- Offline-first: all content available without internet

When implementing new features, always check `aotd.json` for the expected data structure and maintain consistency with existing MVVM patterns.
