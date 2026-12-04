import Foundation
import Testing

@testable import DesignLibrary

struct ModelWorkflowTests {
  @Test func generatedPagesRemainDraftsAndStaleModelRepliesCannotOverwriteThem() throws {
    let library = try LibraryTests().temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: library.root) }
    let style = try library.find(.styles, "figma")
    let original = "<!doctype html><html><body>待复核</body></html>"
    let revision = "<!doctype html><html><body>复核完成</body></html>"
    #expect(throws: LibraryIssue.self) {
      try library.createPrototype(
        requirement: "订单", style: style, generatedHTML: "模型没有生成 HTML")
    }
    #expect(try library.list(.prototypes).isEmpty)
    let prototype = try library.createPrototype(requirement: "订单", style: style, generatedHTML: original)
    #expect(try library.publishedPreview(prototype).html.isEmpty)
    let page = try #require(try library.pages(prototype, draft: true).first)
    let before = try library.prototypeDraftPreview(prototype)
    try library.saveModelRevision(prototype, page: page, original: original, html: revision)
    #expect(throws: LibraryIssue.self) {
      try library.saveModelRevision(prototype, page: page, original: original, html: original)
    }
    #expect(throws: LibraryIssue.self) {
      try library.publish(prototype, expectedDigest: before.digest, checks: "打开可见")
    }
    let current = try library.prototypeDraftPreview(prototype)
    #expect(current.html["index.html"] == revision)
    try library.publish(prototype, expectedDigest: current.digest, checks: "打开可见")
    #expect(try library.publishedPreview(prototype).html["index.html"] == revision)
    let document = try library.createDocument(
      template: library.find(.templates, "prd"), prototype: prototype, scope: "订单", markdown: "# 订单\n已复核。")
    #expect(try library.text(document, "doc.md") == "# 订单\n已复核。")
    let personal = try library.saveStyle(style, name: "订单样式")
    let rules = try library.text(personal, "DESIGN.md")
    let originalRules = rules.replacingOccurrences(
      of: "^---\n", with: "---\nreview_note: 保留状态说明\n", options: .regularExpression)
    try originalRules.write(to: library.file(personal, "DESIGN.md"), atomically: true, encoding: .utf8)
    try library.refineStyle(personal, design: "# 状态\n显示已复核。", original: originalRules)
    let refined = try library.text(personal, "DESIGN.md")
    #expect(refined.contains("review_note: 保留状态说明"))
    #expect(refined.hasSuffix("# 状态\n显示已复核。"))
  }
}
