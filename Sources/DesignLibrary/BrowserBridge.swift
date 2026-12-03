import Foundation

public struct SharedBrowserTab: Codable, Sendable {
  public let key: String
  public let title: String
  public let url: String
}
public struct BrowserCommand: Codable, Sendable {
  public let request: String
  public let key: String
  let expires: Date
}

struct BrowserResult: Codable {
  let capture: String?
  let error: String?
}

extension Library {
  private var bridgeDirectory: URL { root.appendingPathComponent(".browser") }

  public func startBrowserSession() throws -> URL {
    let parent = try checked(bridgeDirectory)
    try FileManager.default.createDirectory(
      at: parent, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let dir = parent.appendingPathComponent(UUID().uuidString.lowercased())
    try FileManager.default.createDirectory(
      at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    return dir
  }

  public func pollBrowser(_ session: URL, tabs: [SharedBrowserTab]) throws -> BrowserCommand? {
    guard
      tabs.allSatisfy({
        UUID(uuidString: $0.key) != nil && ["http", "https"].contains(URL(string: $0.url)?.scheme)
      })
    else { throw LibraryIssue("页面共享记录无效。") }
    try JSONEncoder().encode(tabs).write(
      to: checked(session.appendingPathComponent("tabs.json")), options: .atomic)
    let files = try FileManager.default.contentsOfDirectory(
      at: session, includingPropertiesForKeys: nil)
    for file in files where file.pathExtension == "request" {
      let data = try Data(contentsOf: checked(file))
      try FileManager.default.removeItem(at: file)
      let command = try JSONDecoder().decode(BrowserCommand.self, from: data)
      if UUID(uuidString: command.request) != nil, command.expires > Date() { return command }
    }
    return nil
  }

  private func liveBrowserTabs() throws -> [(URL, SharedBrowserTab)] {
    let fm = FileManager.default
    let parent = try checked(bridgeDirectory)
    guard fm.fileExists(atPath: parent.path) else { return [] }
    let dirs = try fm.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)
    var tabs: [(URL, SharedBrowserTab)] = []
    for id in dirs.map(\.lastPathComponent) where UUID(uuidString: id) != nil {
      // Directory enumeration can return /private/tmp when the library uses /tmp.
      // Keep future request and result paths anchored to the library's root spelling.
      let dir = parent.appendingPathComponent(id)
      let list = try checked(dir.appendingPathComponent("tabs.json"))
      guard
        let date = try? list.resourceValues(forKeys: [.contentModificationDateKey])
          .contentModificationDate, Date().timeIntervalSince(date) < 8,
        let bytes = try? Data(contentsOf: list),
        let values = try? JSONDecoder().decode([SharedBrowserTab].self, from: bytes)
      else { continue }
      tabs += values.map { (dir, $0) }
    }
    return tabs
  }
  public func sharedBrowserTabs() throws -> [SharedBrowserTab] {
    try liveBrowserTabs().map { $0.1 }
  }

  public func captureBrowserTab(_ key: String) throws -> String {
    guard let (session, _) = try liveBrowserTabs().first(where: { $0.1.key == key }) else {
      throw LibraryIssue("找不到已共享的标签页。请在目标网页点开 DesignSpec，选择「共享此页给 Codex」，再查列表。")
    }
    let request = UUID().uuidString.lowercased()
    let deadline = Date().addingTimeInterval(20)
    let outbound = try checked(session.appendingPathComponent(request + ".request"))
    let incoming = try checked(session.appendingPathComponent(request + ".result"))
    try JSONEncoder().encode(BrowserCommand(request: request, key: key, expires: deadline)).write(
      to: outbound, options: .atomic)
    defer {
      try? FileManager.default.removeItem(at: outbound)
      try? FileManager.default.removeItem(at: incoming)
    }
    while Date() < deadline {
      if let data = try? Data(contentsOf: incoming) {
        let response = try JSONDecoder().decode(BrowserResult.self, from: data)
        guard let id = response.capture else { throw LibraryIssue(response.error ?? "采集失败，请重试。") }
        _ = try captureFolder(id)
        return id
      }
      Thread.sleep(forTimeInterval: 0.12)
    }
    throw LibraryIssue("浏览器未及时返回，请确认扩展已连接并重新选取已共享页面。")
  }
  public func finishBrowserRequest(
    _ command: BrowserCommand, session: URL, capture: String?, error: String?
  ) throws {
    guard UUID(uuidString: command.request) != nil, command.expires > Date() else {
      throw LibraryIssue("采集请求已过期。")
    }
    let path = try checked(session.appendingPathComponent(command.request + ".result"))
    try JSONEncoder().encode(BrowserResult(capture: capture, error: error)).write(
      to: path, options: .atomic)
  }

  public static let browserExtensionID = "ihhbcpjoodemnhmdanhkppfpmbbdkfgb"

  public static func installBrowserHost(
    browser: String, executable: URL, libraryRoot: URL
  ) throws {
    // Ego Lite on macOS discovers native hosts in Chrome's registry, including for its own profiles.
    let registryBrowser = browser == "Ego" ? "Chrome" : browser
    let locations = [
      "Chrome": "Google/Chrome", "Edge": "Microsoft Edge", "Arc": "Arc/User Data",
      "Chromium": "Chromium",
    ]
    guard let location = locations[registryBrowser] else { throw LibraryIssue("请选择支持的浏览器。") }
    let support = try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    let launcher = support.appendingPathComponent("DesignSpec/Browser/" + registryBrowser + "/host")
    try FileManager.default.createDirectory(
      at: launcher.deletingLastPathComponent(), withIntermediateDirectories: true)
    func quote(_ value: String) -> String {
      "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
    let script =
      "#!/bin/sh\nexport DESIGNSPEC_LIBRARY=" + quote(libraryRoot.path) + "\nexec "
      + quote(executable.path) + " --browser-host \"$@\"\n"
    try script.write(to: launcher, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: launcher.path)
    let manifest = support.appendingPathComponent(
      location + "/NativeMessagingHosts/local.designspec.capture.json")
    try FileManager.default.createDirectory(
      at: manifest.deletingLastPathComponent(), withIntermediateDirectories: true)
    let data = try JSONSerialization.data(
      withJSONObject: [
        "name": "local.designspec.capture", "type": "stdio", "description": "DesignSpec 设计参考",
        "path": launcher.path,
        "allowed_origins": ["chrome-extension://" + browserExtensionID + "/"],
      ], options: [.prettyPrinted, .sortedKeys])
    try data.write(to: manifest, options: .atomic)
  }
}
