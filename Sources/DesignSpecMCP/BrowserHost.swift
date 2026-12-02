import DesignLibrary
import Foundation

struct BrowserMessage: Decodable {
  let id: String
  let action: String
  let request: String?
  let key: String?
  let mode: String?
  let message: String?
  let tabs: [SharedBrowserTab]?
  let capture: WebCapture?
}

func runBrowserHost(_ library: Library) throws {
  let input = FileHandle.standardInput
  let output = FileHandle.standardOutput
  let session = try library.startBrowserSession()
  defer { try? FileManager.default.removeItem(at: session) }
  var waiting: [String: (BrowserCommand, String)] = [:]
  func read(_ count: Int) throws -> Data? {
    var bytes = Data()
    while bytes.count < count {
      guard let part = try input.read(upToCount: count - bytes.count), !part.isEmpty else {
        if bytes.isEmpty { return nil }
        throw LibraryIssue("浏览器消息中断。")
      }
      bytes.append(part)
    }
    return bytes
  }
  while let header = try read(4) {
    let size = header.withUnsafeBytes { Int($0.loadUnaligned(as: UInt32.self).littleEndian) }
    guard (1...30_000_000).contains(size), let payload = try read(size) else {
      throw LibraryIssue("浏览器消息长度无效。")
    }
    let msg = try JSONDecoder().decode(BrowserMessage.self, from: payload)
    var response = ["id": msg.id]
    do {
      switch msg.action {
      case "ping": break
      case "poll":
        let tabs = msg.tabs ?? []
        if let command = try library.pollBrowser(session, tabs: tabs) {
          if let tab = tabs.first(where: { $0.key == command.key }) {
            waiting[command.request] = (command, tab.url)
            response["key"] = tab.key
            response["request"] = command.request
          } else {
            try library.finishBrowserRequest(
              command, session: session, capture: nil, error: "页面已取消共享。")
          }
        }
      case "save":
        guard let capture = msg.capture else { throw LibraryIssue("缺少快照。") }
        if let request = msg.request {
          guard let (command, url) = waiting[request], command.key == msg.key, url == capture.url
          else { throw LibraryIssue("返回内容与请求的标签页不符。") }
          let id = try library.storeCapture(capture)
          try library.finishBrowserRequest(command, session: session, capture: id, error: nil)
          waiting.removeValue(forKey: request)
          response["capture"] = id
        } else {
          guard msg.mode == "style" || msg.mode == "prototype" else {
            throw LibraryIssue("请选择提取风格或保存原型。")
          }
          let id = try library.storeCapture(capture)
          let asset = try library.importReference(
            capture: id, localPath: nil, style: msg.mode == "style", title: nil)
          response["message"] =
            "已保存至 DesignSpec：" + asset.meta.name
            + (msg.mode == "prototype"
              ? ((asset.meta.missingResources ?? []).isEmpty
                ? "。可在 App 中打开。" : "。尚有缺项，请在 Codex 中补齐后发布。") : "")
        }
      case "failed":
        if let request = msg.request, let (command, _) = waiting.removeValue(forKey: request) {
          try library.finishBrowserRequest(
            command, session: session, capture: nil, error: msg.message ?? "页面采集失败。")
        }
      default: throw LibraryIssue("不支持的浏览器消息。")
      }
    } catch { response["error"] = error.localizedDescription }
    let bytes = try JSONEncoder().encode(response)
    var length = UInt32(bytes.count).littleEndian
    try withUnsafeBytes(of: &length) { try output.write(contentsOf: $0) }
    try output.write(contentsOf: bytes)
  }
}
