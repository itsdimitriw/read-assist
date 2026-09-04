// UI-only fixture runner. These example answers are NOT live model results.
import AppKit
import SwiftUI
import ReadAssistCore

struct FixtureClient: ExplanationClient {
    func explain(_ request: ReadingRequest, apiKey: String,
                 update: @escaping @Sendable (String) async -> Void) async throws -> String {
        try await Task.sleep(for: .milliseconds(600))
        let answer = request.mode == .word
            ? "“Countenance” can mean to accept or tolerate something. As a noun, it can mean a person's face or expression. The intended meaning depends on the sentence."
            : "She understood the reasons behind the proposal, but still refused to accept it. Understanding someone's reasoning doesn't necessarily mean agreeing with their decision."
        let result = request.detailed ? Array(repeating: answer, count: 8).joined(separator: "\n\n") : answer
        await update(result)
        return result
    }
}

@MainActor
final class ProbeDelegate: NSObject, NSApplicationDelegate {
    let model = ReadingModel(client: FixtureClient(), readKey: { "fixture-not-a-key" }, cloudAllowed: { true })
    var window: NSWindow!
    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 338),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Read Assist — UI verification (sample answers)"
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = NSHostingView(rootView: ReadingView(model: model, settings: {}, close: {}))
        window.center()
        // Render this synthetic fixture offscreen; do not activate or cover the user’s reader.
        Task { @MainActor in
            try await Task.sleep(for: .milliseconds(350))
            try await snapshot("onboarding")
            model.configured = true
            model.load("She would not countenance the proposal, although she understood why it had been made.")
            try await snapshot("paste-preview")
            model.explainSelection("countenance")
            try await snapshot("word-loading")
            try await Task.sleep(for: .milliseconds(350))
            try await snapshot("word")
            model.explainSelection("She would not countenance the proposal, although she understood why it had been made.")
            try await snapshot("passage-loading")
            try await Task.sleep(for: .milliseconds(350))
            try await snapshot("passage")
            window.setContentSize(NSSize(width: 340, height: 238))
            try await snapshot("minimum-size")
            model.explain(more: true)
            try await Task.sleep(for: .milliseconds(350))
            try await snapshot("long-answer")
            window.appearance = NSAppearance(named: .aqua)
            try await snapshot("light-mode")
            model.selectionFailed(.permissionRequired)
            try await snapshot("permission-error")
            print("UI_FIXTURE_SNAPSHOTS: PASS (not live AI)")
            NSApp.terminate(nil)
        }
    }
    func snapshot(_ name: String) async throws {
        // A fresh hosting tree avoids stale cached layers in AppKit's offscreen capture.
        window.contentView = NSHostingView(rootView: ReadingView(model: model, settings: {}, close: {}))
        try await Task.sleep(for: .milliseconds(300))
        let view = window.contentView!
        print("SNAPSHOT", name, "window", window.frame, "view", view.frame, "bounds", view.bounds)
        view.needsDisplay = true
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try rep.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent("ui-\(name).png"))
    }
}

@main
enum UIProbe {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = ProbeDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
