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
}
