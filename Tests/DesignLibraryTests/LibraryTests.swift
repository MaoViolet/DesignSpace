import Foundation
import Testing

@testable import DesignLibrary

struct LibraryTests {
  func temporaryLibrary() throws -> Library {
    try Library(
      root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
  }

  @Test func seedIsSharedAndEditsSurviveReopening() throws {
    let library = try temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: library.root) }
    let card = try library.find(.styles, "figma")
    let url = try library.file(card, "DESIGN.md")
    try "用户编辑的规范".write(to: url, atomically: true, encoding: .utf8)
    let reopened = try Library(root: library.root)
    #expect(try reopened.text(card, "DESIGN.md") == "用户编辑的规范")
    #expect(try reopened.list(.styles, query: "figma").count == 1)
  }

  @Test func previousElementExamplesAndLocalEditsSurviveTheCatalogUpgrade() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Examples/elements")
    let parent = root.appendingPathComponent("library")
    try fm.createDirectory(at: parent, withIntermediateDirectories: true)
    try fm.copyItem(at: fixtures, to: parent.appendingPathComponent("elements"))
    let edited = parent.appendingPathComponent("elements/status-list/ELEMENT.md")
    try "我的筛选规则".write(to: edited, atomically: true, encoding: .utf8)
    let oldMeta = parent.appendingPathComponent("elements/status-list/meta.json")
    let current = try String(contentsOf: oldMeta, encoding: .utf8)
    try current.replacingOccurrences(of: "Examples/elements", with: "Sources/DesignLibrary/Seed/library/elements")
      .write(to: oldMeta, atomically: true, encoding: .utf8)
    let library = try Library(root: root)
    #expect(try library.find(.elements, "status-list").meta.sourceURL?.contains("Examples/elements/") == true)
    #expect(try library.list(.elements).count == 83)
    #expect(try library.list(.elements).first?.id == "motion-island-expand")
    #expect(try library.text(library.find(.elements, "status-list"), "ELEMENT.md") == "我的筛选规则")
  }

  @Test func draftCanResumeAndFailedRevisionKeepsOriginal() throws {
    let library = try temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: library.root) }
    let card = try library.find(.styles, "figma")
    let prototype = try library.createPrototype(requirement: "筛选订单", style: card, title: "订单")
    let draft = try library.draft(for: prototype)
    #expect(try library.draft(for: prototype) == draft)
    let html = "<!doctype html><html><head><title>订单</title></head><body>订单</body></html>"
    try html.write(to: draft, atomically: true, encoding: .utf8)
    try library.publish(
      prototype, expectedDigest: #require(try library.draftDigest(prototype)), checks: "离线打开")
    #expect(try library.publishedChecks(prototype) == "离线打开")
    let validated = try #require(try library.draftDigest(prototype))
    let revision = try library.draft(for: prototype)
    #expect(try String(contentsOf: revision, encoding: .utf8) == html)
    try "半截".write(to: revision, atomically: true, encoding: .utf8)
    #expect(throws: LibraryIssue.self) {
      try library.publish(prototype, expectedDigest: validated, checks: "验证后变动")
    }
    #expect(throws: LibraryIssue.self) {
      try library.publish(
        prototype, expectedDigest: #require(try library.draftDigest(prototype)), checks: "离线打开")
    }
    #expect(try library.text(prototype, "index.html") == html)
    #expect(try library.find(.prototypes, prototype.id).id == prototype.id)
  }

  @Test func documentsKeepTheirPrototypeAndTemplate() throws {
    let library = try temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: library.root) }
    let style = try library.find(.styles, "figma")
    let proto = try library.createPrototype(requirement: "筛选订单", style: style)
    let template = try library.find(.templates, "prd")
    let doc = try library.createDocument(template: template, prototype: proto, scope: "筛选")
    #expect(doc.meta.prototype == proto.id)
    #expect(doc.meta.template == template.id)
    #expect(try library.list(.docs).map(\.id) == [doc.id])
    let independent = try library.createDocument(template: template, prototype: nil, scope: "独立需求")
    try library.bind(independent, to: proto)
    #expect(try library.find(.docs, independent.id).meta.prototype == proto.id)
    try library.bind(independent, to: nil)
    #expect(try library.find(.docs, independent.id).meta.prototype == nil)
  }

  @Test func ambiguousNamesAndSymlinkedFilesAreRejected() throws {
    let library = try temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: library.root) }
    let style = try library.find(.styles, "figma")
    _ = try library.createPrototype(requirement: "A", style: style, title: "订单")
    _ = try library.createPrototype(requirement: "B", style: style, title: "订单")
    #expect(throws: LibraryIssue.self) { try library.find(.prototypes, "订单") }
    let file = try library.file(style, "DESIGN.md")
    try FileManager.default.removeItem(at: file)
    try FileManager.default.createSymbolicLink(
      at: file, withDestinationURL: URL(fileURLWithPath: "/etc/hosts"))
    #expect(throws: LibraryIssue.self) { try library.text(style, "DESIGN.md") }
  }

  @Test func relativeImagesTravelWithDocumentAndKeepOtherFilesPrivate() throws {
    let library = try temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: library.root) }
    let doc = try library.createDocument(
      template: library.find(.templates, "prd"), prototype: nil, scope: "配图")
    let data = Data([1, 2, 3])
    let images = try library.file(doc, "assets")
    try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
    try data.write(to: images.appendingPathComponent("图.png"))
    let markdown =
      "# 样例\n\n![流程](assets/%E5%9B%BE.png)\n\n![同图](./assets/%E5%9B%BE.png)\n\n![越界](../other.png)"
    try markdown.write(to: library.file(doc, "doc.md"), atomically: true, encoding: .utf8)
    let other = try temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: other.root) }
    try FileManager.default.moveItem(at: library.folder(doc), to: other.folder(doc))
    let moved = try other.find(.docs, doc.id)
    let html = try other.markdownPreview(other.text(moved, "doc.md"), for: moved)
    #expect(html.contains("<h1>样例</h1>"))
    #expect(html.components(separatedBy: "data:image/png;base64,AQID").count == 3)
    #expect(html.contains("无法预览图片"))
  }

  @Test func brokenCardsAreReportedAlongsideUsableResults() throws {
    let library = try temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: library.root) }
    let before = try library.list(.styles)
    let invalid = library.root.appendingPathComponent("styles/incomplete")
    try FileManager.default.createDirectory(at: invalid, withIntermediateDirectories: false)
    let catalog = try library.scan(.styles)
    #expect(catalog.assets == before)
    #expect(catalog.warnings.first?.contains("incomplete") == true)
    let card = try library.find(.styles, "figma")
    try FileManager.default.removeItem(at: library.file(card, "DESIGN.md"))
    #expect(throws: LibraryIssue.self) {
      try library.createPrototype(requirement: "详情", style: card)
    }
    #expect(try library.list(.prototypes).isEmpty)
  }

  @Test func draftResumesAfterDirectoryAccessIsRestored() throws {
    let library = try temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: library.root) }
    let item = try library.createPrototype(
      requirement: "续写", style: library.find(.styles, "figma"))
    let draft = try library.draft(for: item)
    let folder = draft.deletingLastPathComponent()
    let fm = FileManager.default
    try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
    defer { try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }
    #expect(throws: (any Error).self) { try Data("work".utf8).write(to: draft) }
    let pending = try library.find(.prototypes, item.id)
    try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
    let page = "<!doctype html><html><body>续写成功</body></html>"
    try page.write(to: library.draft(for: pending), atomically: true, encoding: .utf8)
    try library.publish(
      pending, expectedDigest: #require(try library.draftDigest(pending)), checks: "结构检查")
    #expect(try library.list(.prototypes).map(\.id) == [item.id])
    #expect(try library.text(pending, "index.html") == page)
  }
}
