import Flutter
import UIKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, FlutterStreamHandler {
  private var shareEventSink: FlutterEventSink?
  private var pendingSharedFiles: [[String: Any]] = []

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if let staged = stageIncomingUrl(url) {
      if let sink = shareEventSink {
        sink([staged])
      } else {
        pendingSharedFiles.append(staged)
      }
      return true
    }
    return super.application(app, open: url, options: options)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()

    let methodChannel = FlutterMethodChannel(
      name: "com.cupsweb.cups_web_app/bridge",
      binaryMessenger: messenger
    )
    methodChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleMethodCall(call, result: result)
    }

    let shareEvents = FlutterEventChannel(
      name: "com.cupsweb.cups_web_app/share_events",
      binaryMessenger: messenger
    )
    shareEvents.setStreamHandler(self)
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    shareEventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    shareEventSink = nil
    return nil
  }

  private func handleMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getInitialSharedFiles":
      let copy = pendingSharedFiles
      pendingSharedFiles.removeAll()
      result(copy)
    case "getAppStorageDir":
      let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
      result(docs?.path)
    case "openUrl":
      if let args = call.arguments as? [String: Any],
         let urlStr = args["url"] as? String,
         let url = URL(string: urlStr) {
        UIApplication.shared.open(url, options: [:]) { ok in result(ok) }
      } else {
        result(false)
      }
    case "setKeepScreenOn":
      if let args = call.arguments as? [String: Any],
         let enabled = args["enabled"] as? Bool {
        DispatchQueue.main.async {
          UIApplication.shared.isIdleTimerDisabled = enabled
        }
      }
      result(nil)
    case "performHaptic":
      let type = (call.arguments as? [String: Any])?["type"] as? String ?? "light"
      DispatchQueue.main.async {
        switch type {
        case "selection":
          UISelectionFeedbackGenerator().selectionChanged()
        case "success":
          UINotificationFeedbackGenerator().notificationOccurred(.success)
        case "warning":
          UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case "error":
          UINotificationFeedbackGenerator().notificationOccurred(.error)
        case "heavy":
          UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        case "medium":
          UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        default:
          UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
      }
      result(true)
    case "getDeviceBridgeInfo":
      result([
        "platform": "iOS",
        "sdkInt": 0,
        "dynamicColorSupported": false,
        "cleartextHttpEnabled": true,
        "shortcutsSupported": true,
        "notificationsSupported": true
      ])
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func stageIncomingUrl(_ url: URL) -> [String: Any]? {
    let accessed = url.startAccessingSecurityScopedResource()
    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
    do {
      let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
      let queueDir = docs.appendingPathComponent("print_queue", isDirectory: true)
      try FileManager.default.createDirectory(at: queueDir, withIntermediateDirectories: true)
      let name = url.lastPathComponent.isEmpty ? "shared.bin" : url.lastPathComponent
      let dest = queueDir.appendingPathComponent("\(UUID().uuidString.prefix(8))_\(name)")
      try FileManager.default.copyItem(at: url, to: dest)
      let attrs = try FileManager.default.attributesOfItem(atPath: dest.path)
      let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
      return [
        "path": dest.path,
        "filename": name,
        "mimeType": "application/octet-stream",
        "sizeBytes": size,
        "source": "share"
      ]
    } catch {
      return nil
    }
  }
}
