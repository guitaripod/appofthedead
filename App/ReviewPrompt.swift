import MidgarCommerce
import MidgarCommerceUI
import MidgarCore
import UIKit

/// Asks for an App Store rating at the end of a good moment (`docs/review-moments.md` in the monorepo). A mastery test passed or a Soul Card shared is the peak and asks by itself; a lesson finished well or the Daily Omen read right is a good moment, which asks when another came in the half hour before it. `MidgarReviewPolicy` decides, and `MidgarReviewPrompter` asks after a beat, only while the screen the moment ended on is still on top and still.
///
/// The first completed lesson only adds to the momentum: its results carry the daily reminder opt-in (`ReminderOffer`), so two system dialogs never compete for one screen. A preview or a replayed lesson is no moment.
@MainActor
enum ReviewPrompt {
    private nonisolated static let successCountKey = "aotd.review.successCount"

    /// The completed lesson from which a lesson may ask. Earlier completions belong to the reminder offer.
    nonisolated static let firstAskThreshold = 2

    nonisolated static var recordedSuccessCount: Int {
        UserDefaults.standard.integer(forKey: successCountKey)
    }

    nonisolated static let policy: MidgarReviewPolicy = {
        let storage = MidgarReviewFileStorage(appID: AotdMidgar.appID)
        LegacyReviewState.migrate(from: .standard, into: storage)
        return MidgarReviewPolicy(storage: storage)
    }()

    private static let prompter = MidgarReviewPrompter(policy: policy)

    /// Counts this launch and every return to the app as visits. Call it once at launch.
    static func start() {
        prompter.start()
    }

    /// Reports a purchase that failed, which holds the prompt back for a week.
    nonisolated static func notePurchaseFailure() {
        policy.notePurchaseFailure()
    }

    /// Counts a lesson completed outside a preview or a replay and returns how many there are now.
    @discardableResult
    nonisolated static func countCompletedLesson() -> Int {
        let count = recordedSuccessCount + 1
        UserDefaults.standard.set(count, forKey: successCountKey)
        return count
    }

    /// A finished lesson's results on screen, reported as they first appear.
    static func noteLessonFinished(_ tier: QuizResultsViewModel.Tier, completedLessons: Int, on screen: UIViewController) {
        guard let moment = lessonMoment(tier, completedLessons: completedLessons) else { return }
        prompter.note(moment, from: screen)
    }

    /// What a finished lesson carries: good when it went well, from the second completed lesson on; the first one and a steady result only add to the momentum; a struggle carries nothing.
    nonisolated static func lessonMoment(_ tier: QuizResultsViewModel.Tier, completedLessons: Int) -> MidgarReviewMoment? {
        switch tier {
        case .struggling:
            return nil
        case .steady:
            return .minor(.mastery)
        case .flawless, .strong:
            return completedLessons < firstAskThreshold ? .minor(.mastery) : .good(.mastery)
        }
    }

    /// A passed mastery test's results on screen, reported as they first appear: the path is crowned.
    static func noteMasteryPassed(on screen: UIViewController) {
        prompter.note(.peak(.mastery), from: screen)
    }

    /// A Soul Card shared, once the share went out.
    static func noteSoulCardShared(from screen: UIViewController) {
        prompter.note(.peak(.advocacy), from: screen)
    }

    /// Today's Daily Omen answered right for the first time.
    static func noteOmenReadWell(on screen: UIViewController) {
        prompter.note(.good(.mastery), from: screen)
    }
}

/// The ask history the app kept before `MidgarReviewPolicy`: a list of ask dates, and before that a flag with the app
/// version that had asked. A person who was asked recently must not be asked again the day the policy changes, so
/// the newest ask becomes the policy's last prompt the first time it runs.
nonisolated enum LegacyReviewState {
    static let askDatesKey = "aotd.review.askDates"
    static let legacyPromptedVersionKey = "aotd.review.promptedVersion"
    static let migratedKey = "aotd.review.migratedToMidgar"

    static func migrate(from defaults: UserDefaults, into storage: any MidgarReviewStorage, now: Date = Date()) {
        guard !defaults.bool(forKey: migratedKey) else { return }
        defaults.set(true, forKey: migratedKey)
        guard let lastAsk = lastAsk(in: defaults, now: now) else { return }
        var state = storage.load()
        guard state.lastPrompt == nil else { return }
        state.lastPrompt = lastAsk
        state.lastPromptedVersion = defaults.string(forKey: legacyPromptedVersionKey)
        storage.save(state)
    }

    /// The newest recorded ask, or `now` when only the old per-version flag survives, since its date was never kept.
    private static func lastAsk(in defaults: UserDefaults, now: Date) -> Date? {
        let dates = defaults.array(forKey: askDatesKey) as? [Date] ?? []
        if let newest = dates.max() { return newest }
        return defaults.object(forKey: legacyPromptedVersionKey) == nil ? nil : now
    }
}
