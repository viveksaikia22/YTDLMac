import AppKit
import Foundation

@MainActor
enum OutputFileActions {
    static func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    static func openInFinalCutPro(_ url: URL, onError: @escaping (String) -> Void) {
        guard let fcpURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.FinalCut") else {
            onError("Final Cut Pro was not found on this Mac.")
            return
        }

        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open([url], withApplicationAt: fcpURL, configuration: config) { _, error in
            Task { @MainActor in
                if let error {
                    onError("Could not open in Final Cut Pro: \(error.localizedDescription)")
                }
            }
        }
    }
}
