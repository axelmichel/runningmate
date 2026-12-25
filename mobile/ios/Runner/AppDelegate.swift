import Flutter
import UIKit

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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SignInPage") {
      SignInPage.register(with: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "OpenLink") {
      registerOpenLink(with: registrar.messenger())
    }
  }

  /// Opens a page in the browser, for `lib/open_link.dart`.
  private func registerOpenLink(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "runningmate/open_link", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "open" else { return result(FlutterMethodNotImplemented) }
      guard let url = (call.arguments as? String).flatMap(URL.init(string:)) else {
        return result(FlutterError(code: "unexpected", message: "arguments", details: nil))
      }
      UIApplication.shared.open(url, options: [:]) { opened in
        result(opened ? nil : FlutterError(code: "not_opened", message: nil, details: nil))
      }
    }
  }
}
