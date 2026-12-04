import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    if let userActivity = connectionOptions.userActivities.first,
       userActivity.activityType == NSUserActivityTypeBrowsingWeb,
       let url = userActivity.webpageURL?.absoluteString {
      AppDelegate.dispatchDeepLink(url)
    } else if let urlContext = connectionOptions.urlContexts.first {
      AppDelegate.dispatchDeepLink(urlContext.url.absoluteString)
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  override func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
    if userActivity.activityType == NSUserActivityTypeBrowsingWeb,
       let url = userActivity.webpageURL?.absoluteString {
      AppDelegate.dispatchDeepLink(url)
    }
    super.scene(scene, continue: userActivity)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    if let url = URLContexts.first?.url {
      AppDelegate.dispatchDeepLink(url.absoluteString)
    }
    super.scene(scene, openURLContexts: URLContexts)
  }
}
