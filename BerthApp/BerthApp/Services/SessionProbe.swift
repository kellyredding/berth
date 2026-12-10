import Foundation
import WebKit

/// One background check: the site's start address in a hidden web view that
/// shares the windows' cookies, its redirects left to run, judged where it
/// settles. A load that fails is no answer, never "signed out".
@MainActor
final class SessionProbe: NSObject, WKNavigationDelegate {
    private static let poll: UInt64 = 200_000_000

    private let webView: WKWebView
    private var failed = false

    init(sharing configuration: WKWebViewConfiguration) {
        let own = WKWebViewConfiguration()
        own.websiteDataStore = configuration.websiteDataStore
        own.applicationNameForUserAgent = configuration.applicationNameForUserAgent
        own.mediaTypesRequiringUserActionForPlayback = .all
        webView = WKWebView(frame: .zero, configuration: own)
        super.init()
        webView.navigationDelegate = self
    }

    func check(_ url: URL, flows: [SigninFlow], keep: KeepList) async -> (verdict: SessionCheck.Verdict, host: String?) {
        defer { webView.stopLoading() }
        webView.load(URLRequest(url: url))
        let settle = SessionCheck.settle(flows: flows)
        let deadline = Date().addingTimeInterval(SessionCheck.timeout)
        var idleSince: Date?
        while Date() < deadline, !failed {
            try? await Task.sleep(nanoseconds: Self.poll)
            if webView.isLoading {
                idleSince = nil
                continue
            }
            let since = idleSince ?? Date()
            idleSince = since
            guard Date().timeIntervalSince(since) >= settle else { continue }
            let host = webView.url?.host
            let marked = await SigninFiller.showsMarker(of: flows, in: webView)
            return (SessionCheck.verdict(host: host, markerSeen: marked, flows: flows, keep: keep), host)
        }
        return (.unknown, webView.url?.host)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        noteFailure(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        noteFailure(error)
    }

    /// Cancelled, as a load the next one replaces is, and "frame load
    /// interrupted": both expected, neither a failure.
    private func noteFailure(_ error: Error) {
        let error = error as NSError
        if error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled { return }
        if error.domain == "WebKitErrorDomain" && error.code == 102 { return }
        failed = true
    }
}
