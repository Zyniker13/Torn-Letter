#if os(macOS)
    import AppKit
    // Named here because it is what lets a test attach `Data`; AppKit alone does not bring that in.
    import Foundation
    import SwiftUI
    import Testing

    @testable import TornLetter

    /// Draws the Mac window at its smallest and its usual size, and attaches the pictures to the
    /// results for a person to look at.
    @MainActor
    @Suite struct MacWindowTests {
        @Test(arguments: [NSSize(width: 900, height: 600), NSSize(width: 1120, height: 760)])
        func theWindowDrawsTheMenuAndTheTable(size: NSSize) async throws {
            let model = GameModel(launch: LaunchOptions(["--fresh", "--fast", "--skip-lesson"]))
            try await draw(model, size: size, name: "mac-menu-\(Int(size.width))")
            let lesson = GameModel(launch: LaunchOptions(["--fresh", "--fast"]))
            try await draw(lesson, size: size, name: "mac-table-\(Int(size.width))")
        }

        private func draw(_ model: GameModel, size: NSSize, name: String) async throws {
            let host = NSHostingView(rootView: RootView(model: model).frame(width: size.width, height: size.height))
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered,
                defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFront(nil)
            defer { window.close() }
            host.layoutSubtreeIfNeeded()
            // SwiftUI fills scroll views on the next turn of the run loop.
            await Task.yield()
            host.layoutSubtreeIfNeeded()

            let picture = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: picture)
            #expect(host.bounds.size == size, "the content fits the window")
            let png = try #require(picture.representation(using: .png, properties: [:]))
            Attachment.record(png, named: "\(name).png")
        }
    }
#endif
