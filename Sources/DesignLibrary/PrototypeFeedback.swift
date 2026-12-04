import CryptoKit
import Foundation

public struct PrototypeElement: Codable, Sendable {
  public let selector: String
  public let elementID: String?
  public let tag: String
  public let text: String
  public let editable: Bool
  public let context: String

  public init?(selector: String, elementID: String?, tag: String, text: String, editable: Bool, context: String) {
    guard !selector.isEmpty, selector.utf8.count <= 4096, !tag.isEmpty, tag.utf8.count <= 40,
      (elementID?.utf8.count ?? 0) <= 512, text.utf8.count <= 2048, context.utf8.count <= 8192
    else { return nil }
    self.selector = selector
    self.elementID = elementID
    self.tag = tag
    self.text = text
    self.editable = editable
    self.context = context
  }
}

public struct PrototypeComment: Codable, Identifiable, Sendable {
  public let id: String
  public let page: String
  public let filename: String
  public let pageURL: URL
  public let sourceDigest: String
  public let element: PrototypeElement
  public let comment: String
}

public func prototypeSourceDigest(_ html: String) -> String {
  SHA256.hash(data: Data(html.utf8)).map { String(format: "%02x", $0) }.joined()
}

extension Library {
  public func prototypeComments(_ prototype: Asset, page: String? = nil) throws -> [PrototypeComment] {
    guard prototype.collection == .prototypes else { throw LibraryIssue("请选择原型。") }
    return try locked {
      let comments = try readPrototypeComments(prototype)
      return page.map { key in comments.filter { $0.page == key || $0.filename == key } } ?? comments
    }
  }

  @discardableResult
  public func addPrototypeComment(
    _ prototype: Asset, pageURL: URL,
    expectedDigest: String, element: PrototypeElement, comment: String
  ) throws -> PrototypeComment {
    let filename = pageURL.lastPathComponent
    guard pageURL.scheme == "designspec-page", pageURL.host == "preview",
      pageURL.path == "/" + filename, pageURL.user == nil, pageURL.password == nil, pageURL.port == nil
    else { throw LibraryIssue("批注必须关联到本地原型页面。") }
    let body = comment.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !body.isEmpty, body.utf8.count <= 8000 else {
      throw LibraryIssue("请填写批注，最多 8000 字节。")
    }
    return try locked {
      let (page, _) = try verifiedFeedbackPage(prototype, filename, expectedDigest)
      let entry = PrototypeComment(
        id: UUID().uuidString.lowercased(), page: page.id, filename: filename,
        pageURL: pageURL,
        sourceDigest: expectedDigest, element: element, comment: body)
      var comments = try readPrototypeComments(prototype)
      comments.append(entry)
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
      try encoder.encode(comments).write(to: file(prototype, "comments.json"), options: .atomic)
      return entry
    }
  }

  public func savePrototypeTextEdit(
    _ prototype: Asset, filename: String, expectedDigest: String, editedHTML: String
  ) throws {
    try locked {
      let (_, current) = try verifiedFeedbackPage(prototype, filename, expectedDigest)
      let live = try file(prototype, filename)
      let draft = try file(prototype, "draft/" + filename)
      let updated = Data(editedHTML.utf8)
      let original = Data(current.utf8)
      guard original != updated else { return }
      if FileManager.default.fileExists(atPath: draft.path) {
        let draftBytes = try Data(contentsOf: requiredFile(prototype, "draft/" + filename))
        guard draftBytes == original || draftBytes == updated else {
          throw LibraryIssue("这一页已有未发布的修改。请先在 Codex 中合并或发布，再回来改字。")
        }
        if draftBytes != updated {
          try updated.write(to: draft, options: .atomic)
          do {
            try updated.write(to: live, options: .atomic)
          } catch {
            do { try draftBytes.write(to: draft, options: .atomic) }
            catch { throw LibraryIssue("未保存正式页，且工作稿无法恢复。请先检查工作稿。") }
            throw error
          }
          return
        }
      }
      try updated.write(to: live, options: .atomic)
    }
  }

  private func readPrototypeComments(_ prototype: Asset) throws -> [PrototypeComment] {
    let url = try file(prototype, "comments.json")
    guard FileManager.default.fileExists(atPath: url.path) else { return [] }
    return try JSONDecoder().decode(
      [PrototypeComment].self, from: Data(contentsOf: requiredFile(prototype, "comments.json")))
  }

  private func verifiedFeedbackPage(
    _ prototype: Asset, _ filename: String, _ digest: String
  ) throws -> (PrototypePage, String) {
    guard prototype.collection == .prototypes,
      let page = try pages(prototype).first(where: { $0.filename == filename })
    else { throw LibraryIssue("原型页面已不存在，请重新打开。") }
    let source = try String(contentsOf: requiredFile(prototype, page.filename), encoding: .utf8)
    guard prototypeSourceDigest(source) == digest else {
      throw LibraryIssue("原型已更新，请重新点选元素。")
    }
    return (page, source)
  }
}
