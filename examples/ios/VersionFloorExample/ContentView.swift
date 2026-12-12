import SwiftUI
import VersionFloor

struct ContentView: View {
    @State private var decision = VersionFloor.shared.decision
    @State private var note = ""
    @SwiftUI.Environment(\.scenePhase) private var scenePhase

    var body: some View {
        if ExampleConfig.usesPresenter {
            page.onAppear(perform: attachPresenter)
        } else {
            page.versionFloor()
        }
    }

    private var page: some View {
        VStack(spacing: 16) {
            Text("VersionFloor example").font(.title2.bold())
            Text(ExampleConfig.usesPresenter ? "UIKit presenter" : "SwiftUI modifier")
                .accessibilityIdentifier("mode")
            Text("status: \(String(describing: decision.status)), source: \(String(describing: decision.source))")
                .accessibilityIdentifier("status")
            TextField("Type here", text: $note)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("note")
            Button("Check now") { Task { await VersionFloor.shared.check(force: true) } }
            Button("Reset") { Task { await VersionFloor.shared.reset() } }
        }
        .padding()
        .task {
            for await value in VersionFloor.shared.decisions { decision = value }
        }
        .onChange(of: scenePhase) { phase in
            // UI tests only: skip the cache TTL. Waits so the SDK's own activation check cannot absorb it.
            if phase == .active, ExampleConfig.forceCheckOnActive {
                Task {
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    await VersionFloor.shared.check(force: true)
                }
            }
        }
    }

    private func attachPresenter() {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        if let scene { VersionFloorPresenter.attach(to: scene) }
    }
}
