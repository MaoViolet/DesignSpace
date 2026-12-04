import Foundation
import Testing

@testable import DesignLibrary

struct StageTwoTests {
  @Test func browserRequestRoundTripWorksInTemporaryLibrary() async throws {
    let root = URL(fileURLWithPath: "/tmp", isDirectory: true)
      .appendingPathComponent("designspec-bridge-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let bridge = try Library(root: root)
    let client = try Library(root: root)
    let session = try bridge.startBrowserSession()
    let tab = SharedBrowserTab(key: UUID().uuidString, title: "B 页", url: "http://localhost/b.html")
    _ = try bridge.pollBrowser(session, tabs: [tab])
    #expect(try client.sharedBrowserTabs().map(\.key) == [tab.key])
    let receipt = Task.detached { try client.captureBrowserTab(tab.key) }
    let clock = ContinuousClock()
    let deadline = clock.now + .seconds(2)
    while clock.now < deadline {
      if let command = try bridge.pollBrowser(session, tabs: [tab]) {
        let image = try Data(contentsOf: bridge.seedRoot.appendingPathComponent(
          "inspiration-feed/media-cache/form-studies.png"))
        let captured = try bridge.storeCapture(WebCapture(
          url: tab.url, title: tab.title, html: "<html><body>B 页</body></html>", colors: [],
          fonts: [], missing: [], screenshot: "data:image/png;base64," + image.base64EncodedString()))
        try bridge.finishBrowserRequest(command, session: session, capture: captured, error: nil)
        let id = try await receipt.value
        #expect(id == captured)
        let folder = try client.captureFolder(id)
        #expect(try String(contentsOf: folder.appendingPathComponent("snapshot.html"),
                           encoding: .utf8).contains("B 页"))
        let prototype = try client.importReference(capture: id, localPath: nil, style: false, title: "复制 B 页")
        #expect(prototype.meta.sourceURL == tab.url)
        #expect(try client.publishedPreview(prototype).html["index.html"]?.contains("B 页") == true)
        let style = try client.importReference(
          capture: nil, localPath: folder.appendingPathComponent("screenshot.png").path,
          style: true, title: "B 页设计", referenceURL: URL(string: tab.url))
        #expect(style.meta.sourceURL == tab.url)
        #expect(try client.text(style, "DESIGN.md").contains(tab.url))
        return
      }
      try await clock.sleep(for: .milliseconds(20))
    }
    _ = try await receipt.value
    Issue.record("浏览器宿主未收到测试采集请求。")
  }

  @Test func failedPageCommitKeepsPriorReleaseAndCanResume() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let library = try Library(root: root)
    let prototype = try library.createPrototype(
      requirement: "订单列表", style: library.find(.styles, "figma"))
    #expect(try library.pages(prototype).isEmpty)
    let home = try library.draft(for: prototype)
    let initial = "<!doctype html><html><body>订单列表</body></html>"
    // A first-release prototype has an ordinary index, without a published manifest.
    try initial.write(to: library.file(prototype, "index.html"), atomically: true, encoding: .utf8)
    let detail = try library.addPage(prototype, title: "订单详情", requirement: "核对单号")
    let page = try library.file(prototype, "draft/" + detail.filename)
    try "<!doctype html><html><body><a href='index.html'>返回</a></body></html>".write(
      to: page, atomically: true, encoding: .utf8)
    let revised =
      "<!doctype html><html><body><a href='./\(detail.filename)?id=1041'>详情</a></body></html>"
    try revised.write(to: home, atomically: true, encoding: .utf8)
    let candidate = try #require(try library.draftDigest(prototype))
    let collision = try library.file(prototype, detail.filename)
    try "保留已有文件".write(to: collision, atomically: true, encoding: .utf8)
    #expect(throws: LibraryIssue.self) {
      try library.publish(prototype, expectedDigest: candidate, checks: "测试")
    }
    let reopened = try Library(root: root)
    #expect(try reopened.pages(prototype).map(\.id) == ["home"])
    #expect(try reopened.text(prototype, "index.html") == initial)
    #expect(try reopened.text(prototype, detail.filename) == "保留已有文件")
    try FileManager.default.removeItem(at: collision)
    #expect(try reopened.addPage(prototype, title: "订单详情", requirement: "核对单号") == detail)
    try reopened.publish(prototype, expectedDigest: candidate, checks: "双向导航")
    let preview = try reopened.publishedPreview(prototype)
    #expect(preview.html["index.html"] == revised)
    #expect(preview.html[detail.filename]?.contains("返回") == true)
    #expect(preview.checks == "双向导航")
  }

  @Test func missingResourcesRequireIndividualResolution() throws {
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let library = try Library(root: temp)
    defer { try? FileManager.default.removeItem(at: temp) }
    let original = temp.appendingPathComponent("sample.html")
    let html =
      "<!doctype html><html><body><img srcset='data:image/png;base64,AAAA 1x, https://example.org/detail.png 2x'></body></html>"
    try html.write(to: original, atomically: true, encoding: .utf8)
    let asset = try library.importReference(
      capture: nil, localPath: original.path, style: false, title: nil)
    let missing = try #require(asset.meta.missingResources)
    #expect(missing == ["https://example.org/detail.png"])
    let revised = "<!doctype html><html><body>打样颜色</body></html>"
    try revised.write(to: library.draft(for: asset), atomically: true, encoding: .utf8)
    let digest = try #require(try library.draftDigest(asset))
    #expect(throws: LibraryIssue.self) {
      try library.publish(asset, expectedDigest: digest, checks: "只改文字")
    }
    try library.publish(
      asset, expectedDigest: digest, checks: "离线核对",
      resolvedResources: [missing[0]: "用户选择文字说明替代，离线复核"])
    #expect(try library.publishedChecks(asset)?.contains("文字说明替代") == true)
  }
}
