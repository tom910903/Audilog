import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let fileChannel = FlutterMethodChannel(
      name: "audilog/files",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    fileChannel.setMethodCallHandler { call, result in
      guard call.method == "pickMediaFiles" else {
        result(FlutterMethodNotImplemented)
        return
      }

      let panel = NSOpenPanel()
      panel.canChooseFiles = true
      panel.canChooseDirectories = false
      panel.allowsMultipleSelection = true
      panel.allowedFileTypes = [
        "mp3", "wav", "m4a", "aac", "flac", "ogg", "opus", "wma", "aiff", "aif", "caf",
        "mp4", "mkv", "mov", "avi", "wmv", "flv", "webm", "m4v", "mts", "ts"
      ]

      if panel.runModal() == .OK {
        result(panel.urls.map { $0.path })
      } else {
        result(nil)
      }
    }

    super.awakeFromNib()
  }
}
