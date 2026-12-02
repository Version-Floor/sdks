#if canImport(UIKit)
import SwiftUI
import Testing
import UIKit

@testable import VersionFloor

@MainActor private func render(_ fixture: String, size: ContentSizeCategory, direction: LayoutDirection) async throws -> CGSize {
    let s = makeSDK([try okBody(fixture)])
    _ = await s.sdk.check()
    let model = PresentationModel(engine: s.sdk, hold: false)
    model.start()
    defer { model.stop() }
    let overlay = VersionFloorOverlay(
        model: model, theme: VersionFloorTheme(), forceUpdate: nil, softUpdate: nil, maintenance: nil)
    let host = UIHostingController(
        rootView: AnyView(overlay.environment(\.sizeCategory, size).environment(\.layoutDirection, direction)))
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    window.rootViewController = host
    window.isHidden = false
    host.view.frame = window.bounds
    host.view.layoutIfNeeded()
    #expect(model.screen != .none)
    return host.sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
}

@MainActor private final class EnabledProbe { var enabled: Bool? }

private struct EnabledContent: View {
    let probe: EnabledProbe
    @SwiftUI.Environment(\.isEnabled) private var isEnabled

    var body: some View {
        probe.enabled = isEnabled
        return Color.clear
    }
}

@Suite(.serialized) @MainActor struct UIHostingTests {
    @Test(arguments: ["force_update.json", "maintenance_with_link.json", "soft_update.json"])
    func eachStateHostsAtTheLargestSizeAndRightToLeft(fixture: String) async throws {
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let size = try await render(fixture, size: .accessibilityExtraExtraExtraLarge, direction: direction)
            #expect(size.width > 0 && size.height > 0)
        }
    }

    @Test(arguments: ["force_update.json", "maintenance_with_link.json"])
    func scrimTapLeavesTheBlockingDialogUp(fixture: String) async throws {
        let s = makeSDK([try okBody(fixture)])
        _ = await s.sdk.check()
        let model = PresentationModel(engine: s.sdk, hold: false)
        model.start()
        defer { model.stop() }
        let shown = model.screen
        let host = UIHostingController(
            rootView: VersionFloorOverlay(
                model: model, theme: VersionFloorTheme(), forceUpdate: nil, softUpdate: nil, maintenance: nil))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = host
        window.isHidden = false
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        #expect(shown.isBlocking)
        for point in [CGPoint(x: 4, y: 4), CGPoint(x: 195, y: 20), CGPoint(x: 386, y: 840)] {
            #expect(window.hitTest(point, with: nil) != nil)
        }
        #expect(model.screen == shown)
        window.isHidden = true
    }

    @Test func gateShowsAScreenAfterTheHoldEndsAndKeepsObserving() async throws {
        let s = makeSDK([try okBody("force_update.json"), try okBody("ok.json")], options: VersionFloorOptions(autoCheck: false))
        let model = PresentationModel(engine: s.sdk, hold: true)
        let gate = VersionFloorView(
            model: model, theme: VersionFloorTheme(), forceUpdate: nil, softUpdate: nil, maintenance: nil,
            content: Color.red)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = UIHostingController(rootView: gate)
        window.isHidden = false
        #expect(model.isHolding)
        _ = await s.sdk.check()
        #expect(await eventuallyOnMain { !model.isHolding && model.screen == .forceUpdate })
        _ = await s.sdk.check(force: true)
        #expect(await eventuallyOnMain { model.screen == .none })
        window.isHidden = true
    }

    @Test func overlayWindowPassesTouchesOnlyWhileNoScreenIsUp() {
        let window = OverlayWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let controller = UIViewController()
        window.rootViewController = controller
        window.isHidden = false
        controller.view.frame = window.bounds
        #expect(window.hitTest(CGPoint(x: 50, y: 50), with: nil) == nil)
        window.passesTouches = false
        #expect(window.hitTest(CGPoint(x: 50, y: 50), with: nil) != nil)
    }

    @Test func softUpdateLeavesHostEnabledAndBlockingDisablesIt() async throws {
        #expect(try await hostEnabledAfterScreen("soft_update.json") == true)
        #expect(try await hostEnabledAfterScreen("force_update.json") == false)
    }

    private func hostEnabledAfterScreen(_ fixture: String) async throws -> Bool? {
        let s = makeSDK([try okBody(fixture), try okBody("ok.json")])
        _ = await s.sdk.check()
        let probe = EnabledProbe()
        let model = PresentationModel(engine: s.sdk, hold: false)
        let view = VersionFloorView(
            model: model, theme: VersionFloorTheme(), forceUpdate: nil, softUpdate: nil, maintenance: nil,
            content: EnabledContent(probe: probe))
        let host = UIHostingController(rootView: view)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        #expect(await eventuallyOnMain { model.screen != .none })
        try await Task.sleep(nanoseconds: 300_000_000)
        return probe.enabled
    }

    @Test func defaultOpenerIsTheUIKitOne() {
        #expect(makeDefaultOpener() is UIApplicationOpener)
    }
}
#endif
