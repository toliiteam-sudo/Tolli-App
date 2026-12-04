import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  static var pendingDeepLink: String?
  static var deepLinkEventSink: FlutterEventSink?

  static func dispatchDeepLink(_ urlString: String?) {
    guard let url = urlString, !url.isEmpty else { return }
    if let sink = deepLinkEventSink {
      sink(url)
    } else {
      pendingDeepLink = url
    }
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let userActivityDict = launchOptions?[.userActivityDictionary] as? [String: Any],
       let activity = userActivityDict["UIApplicationLaunchOptionsUserActivityKey"] as? NSUserActivity,
       activity.activityType == NSUserActivityTypeBrowsingWeb,
       let url = activity.webpageURL?.absoluteString {
      AppDelegate.pendingDeepLink = url
    } else if let url = launchOptions?[.url] as? URL {
      AppDelegate.pendingDeepLink = url.absoluteString
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ application: UIApplication,
    continue userActivity: NSUserActivity,
    restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void
  ) -> Bool {
    if userActivity.activityType == NSUserActivityTypeBrowsingWeb,
       let url = userActivity.webpageURL?.absoluteString {
      AppDelegate.dispatchDeepLink(url)
      return true
    }
    return super.application(application, continue: userActivity, restorationHandler: restorationHandler)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    AppDelegate.dispatchDeepLink(url.absoluteString)
    return super.application(app, open: url, options: options)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let methodChannel = FlutterMethodChannel(
      name: "com.tolli.app/deep_links",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    methodChannel.setMethodCallHandler { call, result in
      if call.method == "getInitialLink" {
        let link = AppDelegate.pendingDeepLink
        AppDelegate.pendingDeepLink = nil
        result(link)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    let eventChannel = FlutterEventChannel(
      name: "com.tolli.app/deep_links/events",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    eventChannel.setStreamHandler(DeepLinkStreamHandler())
  }
}

class DeepLinkStreamHandler: NSObject, FlutterStreamHandler {
  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    AppDelegate.deepLinkEventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    AppDelegate.deepLinkEventSink = nil
    return nil
  }
}
