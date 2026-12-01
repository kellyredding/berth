import Foundation

/// Whether a page may ask macOS for the microphone or camera. The site's own
/// pages over https go on to macOS, whose one prompt per app is the person's
/// choice; anything else, a frame from another host included, is refused.
/// OBSERVED (macOS 26.6): with no answer from the app, a page's microphone
/// request failed and macOS logged no request at all.
enum MediaPolicy {
    static func allows(scheme: String?, host: String?, keep: KeepList) -> Bool {
        scheme?.lowercased() == "https" && keep.keeps(host: host)
    }
}
