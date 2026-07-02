import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    registerAudilogFilePicker(messenger: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }

  private func registerAudilogFilePicker(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "audilog/files",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "pickMediaFiles" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.pickMediaFiles(result: result)
    }
  }

  private func pickMediaFiles(result: @escaping FlutterResult) {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = true
    panel.canChooseDirectories = false
    panel.canChooseFiles = true
    panel.allowedFileTypes = [
      "mp3", "wav", "m4a", "aac", "flac", "ogg", "opus", "wma", "aiff", "aif", "caf",
      "mp4", "mkv", "mov", "avi", "wmv", "flv", "webm", "m4v", "mts", "ts"
    ]

    panel.beginSheetModal(for: self) { response in
      guard response == .OK else {
        result([])
        return
      }
      result(panel.urls.map { $0.path })
    }
  }
}
