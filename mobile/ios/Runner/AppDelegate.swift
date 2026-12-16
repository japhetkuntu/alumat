import Flutter
import UIKit
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HomeWidget") else {
      return
    }
    FlutterMethodChannel(
      name: "com.alumunion.app/home_widget", binaryMessenger: registrar.messenger()
    ).setMethodCallHandler { call, result in
      guard call.method == "show" else { return result(FlutterMethodNotImplemented) }
      let store = UserDefaults(suiteName: "group.com.alumunion.app")
      if let json = call.arguments as? String {
        store?.set(json, forKey: "home_widget")
      } else {
        store?.removeObject(forKey: "home_widget")
      }
      WidgetCenter.shared.reloadAllTimelines()
      result(nil)
    }
  }
}
