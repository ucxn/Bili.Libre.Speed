import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    application.applicationSupportsShakeToEdit = false // Disable shake to undo
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PipPlugin") {
      PipPlugin.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "GravityRotation") {
      FlutterEventChannel(
        name: "pilibro/orientation_gravity",
        binaryMessenger: registrar.messenger()
      ).setStreamHandler(GravityRotationHandler())
    }
  }
}

private final class GravityRotationHandler: NSObject, FlutterStreamHandler {
  private var sink: FlutterEventSink?
  private var last = -1

  func onListen(
    withArguments arguments: Any?,
    eventSink events: @escaping FlutterEventSink
  ) -> FlutterError? {
    onCancel(withArguments: nil)
    sink = events
    UIDevice.current.beginGeneratingDeviceOrientationNotifications()
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(onChanged),
      name: UIDevice.orientationDidChangeNotification,
      object: nil
    )
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    guard sink != nil else { return nil }
    NotificationCenter.default.removeObserver(self)
    UIDevice.current.endGeneratingDeviceOrientationNotifications()
    sink = nil
    last = -1
    return nil
  }

  @objc private func onChanged() {
    let value: Int
    switch UIDevice.current.orientation {
    case .portrait: value = 0
    case .landscapeRight: value = 1
    case .portraitUpsideDown: value = 2
    case .landscapeLeft: value = 3
    default: return
    }
    if value != last {
      last = value
      sink?(value)
    }
  }
}