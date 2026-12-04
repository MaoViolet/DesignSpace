import Foundation
import Testing

@testable import DesignLibrary

struct PrototypeFeedbackTests {
  @Test func feedbackStaysWithItsPageAndTextEditsPreserveAnUnreleasedDraft() throws {
    let library = try LibraryTests().temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: library.root) }
    let prototype = try library.createPrototype(
      requirement: "到检查页查看两条记录", style: library.find(.styles, "figma"))
    let detail = try library.addPage(prototype, title: "检查记录", requirement: nil)
    let homeHTML = "<!doctype html><html><body><a href='\(detail.filename)'>检查记录</a></body></html>"
    let original = """
      <!doctype html><html><body><button id="a">查看</button><button id="b">查看</button>
      <a href="index.html">返回</a></body></html>
      """
    let updated = original.replacingOccurrences(of: "<button id=\"b\">查看</button>", with: "<button id=\"b\">复核详情</button>")
    let detailDraft = try library.file(prototype, "draft/" + detail.filename)
    try homeHTML.write(to: library.file(prototype, "draft/index.html"), atomically: true, encoding: .utf8)
    try original.write(to: detailDraft, atomically: true, encoding: .utf8)
    try library.publish(prototype, expectedDigest: #require(try library.draftDigest(prototype)), checks: "原版两页往返")
    let picked = try #require(PrototypeElement(
      selector: "#b", elementID: "b", tag: "button", text: "查看", editable: true, context: "第二条记录"))
    let digest = prototypeSourceDigest(original)
    let pageURL = try #require(URL(string: "designspec-page://preview/\(detail.filename)?record=A%26B#tab%201"))
    let comment = try library.addPrototypeComment(
      prototype, pageURL: pageURL,
      expectedDigest: digest, element: picked, comment: "改第二个按钮")
    try library.savePrototypeTextEdit(prototype, filename: detail.filename, expectedDigest: digest, editedHTML: updated)
    let reopened = try Library(root: library.root)
    let preview = try reopened.publishedPreview(prototype)
    #expect(preview.html["index.html"] == homeHTML)
    #expect(preview.html[detail.filename] == updated)
    #expect(preview.checks == nil)
    #expect(try String(contentsOf: detailDraft, encoding: .utf8) == updated)
    #expect(try reopened.prototypeComments(prototype, page: "home").isEmpty)
    #expect(try reopened.prototypeComments(prototype, page: detail.id).map(\.id) == [comment.id])
    let saved = try #require(reopened.prototypeComments(prototype, page: detail.filename).first)
    #expect(saved.element.selector == "#b" && saved.sourceDigest == digest)
    #expect(saved.element.context == "第二条记录" && saved.pageURL == pageURL)
    #expect(throws: LibraryIssue.self) {
      try reopened.addPrototypeComment(
        prototype, pageURL: pageURL, expectedDigest: digest, element: picked, comment: "基于旧页面")
    }
    let work = updated.replacingOccurrences(of: "返回", with: "返回检查首页")
    try work.write(to: detailDraft, atomically: true, encoding: .utf8)
    #expect(throws: LibraryIssue.self) {
      try reopened.savePrototypeTextEdit(
        prototype, filename: detail.filename, expectedDigest: prototypeSourceDigest(updated), editedHTML: original)
    }
    #expect(try String(contentsOf: detailDraft, encoding: .utf8) == work)
    #expect(try reopened.publishedPreview(prototype).html[detail.filename] == updated)
  }
}
