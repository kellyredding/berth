import Foundation

/// When the app checks in the background whether its site is still signed
/// in, and what the page the check settles on means.
enum SessionCheck {
    enum Trigger: String {
        case activated = "the app came forward"
        case woke = "the Mac woke"
        case timer = "timer"
        case signinWindowClosed = "the site's sign-in window closed"
    }

    enum Verdict: String {
        case signedIn = "signed in"
        case signedOut = "signed out"
        case unknown = "no answer"
    }

    static let interval: TimeInterval = 30 * 60
    /// Coming forward checks at most this often.
    static let minimumGap: TimeInterval = 10 * 60
    /// Inferred, not measured: long enough for the network to return after wake.
    static let wakeDelay: TimeInterval = 10
    static let timeout: TimeInterval = 20

    static func due(_ trigger: Trigger, last: Date?, now: Date) -> Bool {
        switch trigger {
        case .woke, .signinWindowClosed: return true
        case .activated, .timer: return last.map { now.timeIntervalSince($0) >= minimumGap } ?? true
        }
    }

    /// How long the page must stay before it is judged: a flow that begins on
    /// the site draws its sign-in button after the page loads.
    static func settle(flows: [SigninFlow]) -> TimeInterval {
        flows.contains(where: \.spec.startsOnSite) ? SigninRun.siteSettle : SigninRun.settle
    }

    static func verdict(host: String?, markerSeen: Bool, flows: [SigninFlow], keep: KeepList) -> Verdict {
        if markerSeen || flows.contains(where: { $0.spec.hosts.keeps(host: host) }) { return .signedOut }
        if keep.keeps(host: host) && !SigninFlow.allCases.contains(where: { $0.spec.hosts.keeps(host: host) }) {
            return .signedIn
        }
        return .unknown
    }
}
