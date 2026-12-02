import SwiftUI
import UIKit
import XCTest

@testable import VersionFloor

private struct FixedTransport: Transport {
    let body: Data
    func get(_ request: TransportRequest) async -> TransportResult { .response(status: 200, body: body) }
}

private final class MemoryStorage: Storage, @unchecked Sendable {
    private let lock = NSLock()
    private var blob: Data?
    func load() throws -> Data? { lock.withLock { blob } }
    func save(_ data: Data) throws { lock.withLock { blob = data } }
    func clear() throws { lock.withLock { blob = nil } }
}

/// Runs inside the example app, so a real `UIWindowScene` exists.
@MainActor final class PresenterSceneTests: XCTestCase {
    private func scene() throws -> UIWindowScene {
        try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    }

    private func engine(_ fixture: String) async throws -> VersionFloor {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("contract/fixtures/responses/\(fixture)")
        let body = try Data(contentsOf: url)
        let storage = MemoryStorage()
        var env = Environment()
        env.transport = { _ in FixedTransport(body: body) }
        env.storage = { _ in storage }
        env.appInfo = { ("2.0.0", "57", "en-US") }
        let sdk = VersionFloor()
        sdk.configure(appKey: "vf_pub_a1B2c3D4e5F6g7H8i9J0k1L2", options: VersionFloorOptions(autoCheck: false), environment: env)
        return sdk
    }

    private func waitUntil(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<300 {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return false
    }

    func testWindowShowsForForceUpdate() async throws {
        let sdk = try await engine("force_update.json")
        let model = PresentationModel(engine: sdk, hold: false)
        let presenter = VersionFloorPresenter.attach(to: try scene(), model: model)
        defer { presenter.detach() }
        let window = try XCTUnwrap(presenter.overlayWindow)
        XCTAssertTrue(window.isHidden)
        _ = await sdk.check()
        let shown = await waitUntil { !window.isHidden }
        XCTAssertTrue(shown)
        XCTAssertGreaterThan(window.windowLevel, .normal)
    }

    func testAttachTwiceReturnsTheSamePresenterAndDetachRemovesTheWindow() async throws {
        let scene = try scene()
        let first = VersionFloorPresenter.attach(to: scene, model: PresentationModel(engine: try await engine("ok.json"), hold: false))
        let second = VersionFloorPresenter.attach(to: scene, model: PresentationModel(engine: try await engine("ok.json"), hold: false))
        XCTAssertTrue(first === second)
        let count = scene.windows.count
        first.detach()
        XCTAssertFalse(first.isAttached)
        XCTAssertEqual(scene.windows.count, count - 1)
        let again = VersionFloorPresenter.attach(to: scene, model: PresentationModel(engine: try await engine("ok.json"), hold: false))
        XCTAssertFalse(again === first)
        again.detach()
    }

    func testWindowAddedWhileScreenIsUpIsHiddenFromAccessibility() async throws {
        let sdk = try await engine("force_update.json")
        let scene = try scene()
        let presenter = VersionFloorPresenter.attach(to: scene, model: PresentationModel(engine: sdk, hold: false))
        defer { presenter.detach() }
        let overlay = try XCTUnwrap(presenter.overlayWindow)
        _ = await sdk.check()
        let shown = await waitUntil { !overlay.isHidden }
        XCTAssertTrue(shown)
        let late = UIWindow(windowScene: scene)
        late.rootViewController = UIViewController()
        late.makeKeyAndVisible()
        let hidden = await waitUntil { late.accessibilityElementsHidden }
        XCTAssertTrue(hidden, "a window added while a screen is up stays reachable")
        presenter.detach()
        XCTAssertFalse(late.accessibilityElementsHidden)
        late.isHidden = true
    }

    func testHostWindowShownAfterAttachIsHiddenWhenCachedScreenAppears() async throws {
        let sdk = try await engine("force_update.json")
        _ = await sdk.check()
        let scene = try scene()
        let presenter = VersionFloorPresenter.attach(to: scene, model: PresentationModel(engine: sdk, hold: false))
        defer { presenter.detach() }
        let overlay = try XCTUnwrap(presenter.overlayWindow)
        let shown = await waitUntil { !overlay.isHidden }
        XCTAssertTrue(shown)
        let host = UIWindow(windowScene: scene)
        host.rootViewController = UIViewController()
        host.isHidden = false
        host.makeKeyAndVisible()
        let hidden = await waitUntil { host.accessibilityElementsHidden }
        XCTAssertTrue(hidden, "a host window shown after attach stays reachable")
        host.isHidden = true
    }
}

private final class EnabledProbe { var enabled: Bool? }

private struct ProbeContent: View {
    let probe: EnabledProbe
    @SwiftUI.Environment(\.isEnabled) private var isEnabled
    var body: some View {
        probe.enabled = isEnabled
        return Color.red.ignoresSafeArea()
    }
}

private struct SheetHost: View {
    let cover: Bool
    let probe: EnabledProbe
    @State private var shown = false
    var body: some View {
        Color.green.onAppear { shown = true }
            .fullScreenCover(isPresented: .constant(cover && shown)) { ProbeContent(probe: probe) }
            .sheet(isPresented: .constant(!cover && shown)) { ProbeContent(probe: probe) }
    }
}

/// Where the dialog of `VersionFloorView` sits when the host has a sheet or cover open.
@MainActor final class HostSheetTests: XCTestCase {
    private func run(_ fixture: String, cover: Bool) async throws -> (enabled: Bool?, sheetOnTop: Bool) {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("contract/fixtures/responses/\(fixture)")
        let body = try Data(contentsOf: url)
        var env = Environment()
        env.transport = { _ in FixedTransport(body: body) }
        env.storage = { _ in MemoryStorage() }
        env.appInfo = { ("2.0.0", "57", "en-US") }
        let sdk = VersionFloor()
        sdk.configure(appKey: "vf_pub_a1B2c3D4e5F6g7H8i9J0k1L2", options: VersionFloorOptions(autoCheck: false), environment: env)
        let probe = EnabledProbe()
        let view = VersionFloorView(
            model: PresentationModel(engine: sdk, hold: false), theme: VersionFloorTheme(), forceUpdate: nil,
            softUpdate: nil, maintenance: nil, content: SheetHost(cover: cover, probe: probe))
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: view)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await Task.sleep(nanoseconds: 1_500_000_000)
        _ = await sdk.check()
        try await Task.sleep(nanoseconds: 1_500_000_000)
        let hit = window.hitTest(CGPoint(x: window.bounds.midX, y: window.bounds.midY), with: nil)
        let onTop = host.presentedViewController.map { p in hit.map { $0.isDescendant(of: p.view) } ?? false } ?? false
        return (probe.enabled, onTop)
    }

    func testSoftUpdateLeavesHostSheetEnabled() async throws {
        let sheet = try await run("soft_update.json", cover: false)
        XCTAssertEqual(sheet.enabled, true)
        let cover = try await run("soft_update.json", cover: true)
        XCTAssertEqual(cover.enabled, true)
    }

    func testBlockingScreenStillDisablesHostSheet() async throws {
        let sheet = try await run("force_update.json", cover: false)
        XCTAssertEqual(sheet.enabled, false)
    }

    /// Measured limitation: an in-tree dialog sits under the host's own sheet or cover, soft or blocking.
    func testDialogIsUnderHostSheetOrCover() async throws {
        for fixture in ["soft_update.json", "force_update.json"] {
            for cover in [false, true] {
                let result = try await run(fixture, cover: cover)
                XCTAssertTrue(result.sheetOnTop, "\(fixture) cover=\(cover)")
            }
        }
    }
}
