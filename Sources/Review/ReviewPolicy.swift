import Foundation
import UIKit

/// Everything the review-prompt rule needs to know. A plain value, so the rule can be unit tested.
struct ReviewSnapshot: Equatable {
    var installDate: Date
    var sessionCount: Int
    var successfulExports: Int
    var lastRequestDate: Date?
    var lastRequestVersion: String?
    var currentVersion: String
    var shareSheetOnScreen: Bool = false
}

enum ReviewBlock: Equatable {
    case exportNotSuccessful
    case tooFewExports
    case tooSoonAfterInstall
    case shareSheetOnScreen
    case alreadyAskedThisVersion
    case askedRecently
}

enum ReviewDecision: Equatable {
    case request
    case blocked(ReviewBlock)
}

/// The rule for Apple's review prompt. Apple's own rate limit applies on top of this, and Apple decides whether the
/// prompt is shown at all.
enum ReviewPolicy {
    static let requiredExports = 3
    static let minDaysSinceInstall: Double = 2
    static let minSessionsSinceInstall = 3
    static let minDaysBetweenRequests: Double = 120

    static func evaluate(_ s: ReviewSnapshot, exportSucceeded: Bool, now: Date = Date()) -> ReviewDecision {
        guard exportSucceeded else { return .blocked(.exportNotSuccessful) }
        guard s.successfulExports >= requiredExports else { return .blocked(.tooFewExports) }
        let days = now.timeIntervalSince(s.installDate) / 86_400
        guard days >= minDaysSinceInstall || s.sessionCount >= minSessionsSinceInstall else { return .blocked(.tooSoonAfterInstall) }
        if s.shareSheetOnScreen { return .blocked(.shareSheetOnScreen) }
        if s.lastRequestVersion == s.currentVersion { return .blocked(.alreadyAskedThisVersion) }
        if let last = s.lastRequestDate, now.timeIntervalSince(last) / 86_400 < minDaysBetweenRequests { return .blocked(.askedRecently) }
        return .request
    }
}

/// Stores the counters in UserDefaults, on the device only.
final class ReviewTracker {
    static let shared = ReviewTracker()

    private let defaults: UserDefaults
    private enum Key {
        static let install = "fx.review.installDate"
        static let sessions = "fx.review.sessions"
        static let exports = "fx.review.exports"
        static let lastRequest = "fx.review.lastRequestDate"
        static let lastVersion = "fx.review.lastRequestVersion"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if defaults.object(forKey: Key.install) == nil { defaults.set(Date(), forKey: Key.install) }
    }

    /// Call once per app launch.
    func recordSessionStart() { defaults.set(defaults.integer(forKey: Key.sessions) + 1, forKey: Key.sessions) }
    /// Call after a save, file save or share finished successfully.
    func recordExportSuccess() { defaults.set(defaults.integer(forKey: Key.exports) + 1, forKey: Key.exports) }
    func recordRequested(version: String, at date: Date = Date()) {
        defaults.set(date, forKey: Key.lastRequest)
        defaults.set(version, forKey: Key.lastVersion)
    }

    func snapshot(shareSheetOnScreen: Bool, version: String = ReviewTracker.appVersion) -> ReviewSnapshot {
        ReviewSnapshot(
            installDate: (defaults.object(forKey: Key.install) as? Date) ?? Date(),
            sessionCount: defaults.integer(forKey: Key.sessions),
            successfulExports: defaults.integer(forKey: Key.exports),
            lastRequestDate: defaults.object(forKey: Key.lastRequest) as? Date,
            lastRequestVersion: defaults.string(forKey: Key.lastVersion),
            currentVersion: version,
            shareSheetOnScreen: shareSheetOnScreen
        )
    }

    static var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"
    }
}

/// Asks Apple's review prompt after a successful save or share, when `ReviewPolicy` allows it. There is no custom
/// dialog and no button that triggers it.
@MainActor
enum ReviewPrompter {
    private static var task: Task<Void, Never>?

    /// - Parameters:
    ///   - isStillShowing: false once the person has left the screen with the confirmation.
    ///   - request: Apple's `requestReview` action.
    static func exportSucceeded(isStillShowing: @escaping @MainActor () -> Bool, request: @escaping @MainActor () -> Void) {
        let tracker = ReviewTracker.shared
        tracker.recordExportSuccess()
        task?.cancel()
        task = Task { @MainActor in
            // Let the confirmation be seen first.
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled, isStillShowing(), UIApplication.shared.applicationState == .active else { return }
            // Any sheet or alert on top of the screen counts as busy.
            let busy = AdsPresenter.topViewController()?.presentingViewController != nil
            let snapshot = tracker.snapshot(shareSheetOnScreen: busy)
            guard ReviewPolicy.evaluate(snapshot, exportSucceeded: true) == .request else { return }
            tracker.recordRequested(version: snapshot.currentVersion)
            request()
        }
    }
}
