import Flutter
import UIKit
import workmanager_apple

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Home-screen widgets (FR-031): the periodic data refresh runs in a
    // background engine. With the scene lifecycle the plugin cannot register
    // its launch handlers in time by itself, so the app does it here, before
    // launch ends, and tells the plugin how to register the plugins of that
    // background engine.
    WorkmanagerPlugin.registerLaunchHandlers()
    // The very first launch has no stored schedule to re-register, and the
    // system only accepts a handler registered before launch ends, so the
    // refresh task is registered here too (the plugin ignores a repeat).
    WorkmanagerPlugin.registerPeriodicTask(
      withIdentifier: "io.gameplane.gameplane.widgets.refresh",
      earliestBeginInSeconds: NSNumber(value: 30 * 60)
    )
    WorkmanagerPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
