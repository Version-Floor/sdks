// Quickstart snippets shown in the docs. Regions are checked by apps/site/scripts/check-snippets.ts.
// Built by the QuickstartSnippets target of the example Xcode project.
// region configure
import SwiftUI
import VersionFloor

@main
struct MyApp: App {
  init() {
    #if DEBUG
    VersionFloor.configure(appKey: "<YOUR_TESTING_APP_KEY>")
    #else
    VersionFloor.configure(appKey: "<YOUR_PRODUCTION_APP_KEY>")
    #endif
  }

  var body: some Scene {
    WindowGroup {
      ContentView().versionFloor()
    }
  }
}
// endregion configure

import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    // region uikit
    guard let windowScene = scene as? UIWindowScene else { return }
    VersionFloorPresenter.attach(to: windowScene)
    // endregion uikit
  }
}

func themedApp() -> some View {
  // region theme
  ContentView().versionFloor(
    theme: VersionFloorTheme(
      logo: Image("Logo"),
      backgroundColor: Color(red: 0.06, green: 0.09, blue: 0.16),
      textColor: .white,
      accentColor: .purple,
      onAccentColor: .white,
      titleFont: .system(size: 24, weight: .bold)
    )
  )
  // endregion theme
}

func replacedScreenApp() -> some View {
  // region builder
  ContentView().versionFloor(
    maintenance: { decision, _ in
      AnyView(Text(decision.maintenance?.title ?? "Back soon"))
    }
  )
  // endregion builder
}

func localDevelopment() {
  // region local
  #if DEBUG
  let appKey = "<YOUR_TESTING_APP_KEY>"
  #else
  let appKey = "<YOUR_PRODUCTION_APP_KEY>"
  #endif
  VersionFloor.configure(
    appKey: appKey,
    options: VersionFloorOptions(baseURL: URL(string: "http://localhost:8788")!)
  )
  // endregion local
}

func listenHeadless() async {
  // region headless
  for await decision in VersionFloor.shared.decisions {
    switch decision.status {
    case .forceUpdate, .maintenance, .softUpdate: /* show your screen */ break
    case .ok: break
    }
  }
  // endregion headless
}

func onOwnBackendOutage() async {
  // region check-force
  // Call this when your own backend reports an outage.
  _ = await VersionFloor.shared.check(force: true)
  // endregion check-force
}
