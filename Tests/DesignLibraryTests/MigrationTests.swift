import Foundation
import Testing

@testable import DesignLibrary

struct MigrationTests {
  @Test func copiesLegacyPagesAndKeepsLinksAcrossConflictsAndRepeatedImports() throws {
    let library = try LibraryTests().temporaryLibrary()
    let source = library.root.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
      .resolvingSymlinksInPath()
    defer { try? FileManager.default.removeItem(at: source); try? FileManager.default.removeItem(at: library.root) }

    let existingStyle = try library.find(.styles, "figma")
    let original = try library.createPrototype(requirement: "已有材料", style: existingStyle, title: "同名工作台")
    let originalDocument = try library.createDocument(
      template: library.find(.templates, "prd"), prototype: original, scope: nil)
    let cover = try Data(contentsOf: library.seedRoot.appendingPathComponent("inspiration-feed/media-cache/form-studies.png"))
    let filename = "page-inspection.html"
    let sourceStyle = source.appendingPathComponent("styles/figma")
    try put(sourceStyle, "meta.json", #"{"name":"旧版工作台风格","slug":"figma","platform":"web","tags":["自用"],"isBuiltIn":true}"#)
    try put(sourceStyle, "DESIGN.md", "# 旧版工作台风格\n原样复制规范。")
    let template = source.appendingPathComponent("doc-templates/prd-standard")
    try put(template, "meta.json", #"{"name":"标准 PRD","slug":"prd-standard","summary":"旧库模板"}"#)
    try put(template, "template.md", "# 自备写作结构")
    let prototype = source.appendingPathComponent("prototypes/" + original.id)
    try put(prototype, "meta.json", """
      {"title":"同名工作台","id":"\(original.id)","style":"figma","platform":"web"}
      """)
    try put(prototype, "index.html", "<!doctype html><html><body><a href='./\(filename)'>检查记录</a></body></html>")
    try put(prototype, filename, "<!doctype html><html><body><a href='index.html'>返回工作台</a></body></html>")
    try put(prototype, "pages.json", """
      [{"id":"home","title":"工作台","filename":"index.html"},
       {"id":"inspection","title":"检查记录","filename":"\(filename)"}]
      """)
    let doc = source.appendingPathComponent("docs/legacy-prd")
    try put(doc, "meta.json", """
      {"title":"迁移的 PRD","id":"legacy-prd","prototype":"\(original.id)","template":"prd-standard"}
      """)
    try put(doc, "doc.md", "# 检查工作台\n\n![记录截图](assets/cover.png)")
    try FileManager.default.createDirectory(at: doc.appendingPathComponent("assets"), withIntermediateDirectories: true)
    try cover.write(to: doc.appendingPathComponent("assets/cover.png"))
    let before = try fingerprints(source)

    let preview = try library.previewMigration(from: source)
    #expect(preview.items.count == 4)
    #expect(preview.items.count { if case .conflict = $0.status { true } else { false } } == 3)
    let choices = Dictionary(uniqueKeysWithValues: preview.items.map { ($0.id, MigrationChoice.keep) })
    let partial = try library.importMigration(preview, choices: ["docs/legacy-prd": .keep])
    #expect(partial.first { $0.item.sourceID == "legacy-prd" }?.notes.count == 2)
    #expect(try library.find(.docs, "legacy-prd").meta.prototype == nil)
    let results = try library.importMigration(preview, choices: choices)
    #expect(results.count { $0.status == .imported } == 3)
    #expect(results.allSatisfy { $0.notes.isEmpty }, "\(results.map(\.notes))")

    let reopened = try Library(root: library.root)
    let importedDoc = try reopened.find(.docs, "legacy-prd")
    let importedPrototype = try reopened.find(.prototypes, #require(importedDoc.meta.prototype))
    #expect(importedPrototype.id != original.id)
    #expect(try reopened.find(.docs, originalDocument.id).meta.prototype == original.id)
    #expect(try reopened.pages(importedPrototype).map(\.title) == ["工作台", "检查记录"])
    #expect(try reopened.publishedPreview(importedPrototype).html["index.html"]?.contains(filename) == true)
    #expect(try reopened.publishedPreview(importedPrototype).html[filename]?.contains("href='index.html'") == true)
    #expect(try reopened.draftDigest(importedPrototype) != nil)
    #expect(try reopened.find(.styles, #require(importedPrototype.meta.style)).meta.name == "旧版工作台风格")
    #expect(try reopened.find(.styles, existingStyle.id).meta.name == existingStyle.meta.name)
    #expect(try reopened.find(.templates, #require(importedDoc.meta.template)).id == "prd-standard")
    let documentHTML = try reopened.markdownPreview(reopened.text(importedDoc, "doc.md"), for: importedDoc)
    #expect(documentHTML.contains("data:image/png;base64,"))
    #expect(try Data(contentsOf: reopened.file(importedDoc, "assets/cover.png")) == cover)

    // An existing plan can be retried, and a new preview sees the same persisted imports.
    #expect(try reopened.importMigration(preview, choices: choices).allSatisfy { $0.status == .skipped })
    #expect(try reopened.previewMigration(from: source).items.allSatisfy { $0.status == .imported })
    #expect(try reopened.list(.prototypes).count == 2)
    #expect(try reopened.find(.docs, importedDoc.id).meta.prototype == importedPrototype.id)
    let after = try fingerprints(source)
    #expect(after.keys == before.keys)
    for (path, old) in before {
      #expect(after[path]?.data == old.data)
      #expect(after[path]?.time == old.time)
    }
  }

  @Test func replacesOnlyTheReviewedTargetAndKeepsAnAccessibleBackup() throws {
    let library = try LibraryTests().temporaryLibrary()
    let source = library.root.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
      .resolvingSymlinksInPath()
    defer { try? FileManager.default.removeItem(at: source); try? FileManager.default.removeItem(at: library.root) }
    let existing = try library.createPrototype(requirement: "本地版本", style: library.find(.styles, "figma"), title: "同名")
    let original = try library.file(existing, "index.html")
    try "本机旧稿".write(to: original, atomically: true, encoding: .utf8)
    let item = source.appendingPathComponent("prototypes/old")
    try put(item, "meta.json", #"{"title":"同名","slug":"old"}"#)
    try put(item, "index.html", "<!doctype html><html><body>迁移的新首页</body></html>")

    let initial = try library.previewMigration(from: source)
    let incoming = try #require(initial.items.first)
    #expect(incoming.status == .conflict([existing.id]) && incoming.canReplace)
    try "预览之后有人改过本地稿".write(to: original, atomically: true, encoding: .utf8)
    #expect(try library.importMigration(initial, choices: [incoming.id: .replace]).first?.status == .failed)
    #expect(try String(contentsOf: original, encoding: .utf8) == "预览之后有人改过本地稿")
    let refreshed = try library.previewMigration(from: source)
    let result = try #require(try library.importMigration(refreshed, choices: [incoming.id: .replace]).first)
    #expect(result.status == .imported && result.localID == existing.id)
    #expect(try library.text(existing, "index.html").contains("迁移的新首页"))
    let backup = try #require(result.notes.first?.components(separatedBy: "备份于 ").last)
    #expect(try String(contentsOf: URL(fileURLWithPath: backup).appendingPathComponent("index.html"), encoding: .utf8)
      == "预览之后有人改过本地稿")
    #expect(try library.list(.prototypes).count == 1)
  }

  @Test func synthesizesLegacyIndexesAndReportsMissingLinksAndUnsafeFiles() throws {
    let library = try LibraryTests().temporaryLibrary()
    let source = library.root.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
      .resolvingSymlinksInPath()
    defer { try? FileManager.default.removeItem(at: source); try? FileManager.default.removeItem(at: library.root) }
    try put(source.appendingPathComponent("library/elements/comp-example"), "ELEMENT.md", "# 设计元素：示例（⌘K）（组件）\n\n补充介绍。")
    try put(source.appendingPathComponent("library/inspirations/example"), "REFERENCE.md", "# 灵感站点：示例\n\n网址：https://example.org")
    let doc = source.appendingPathComponent("docs/orphan")
    try put(doc, "meta.json", #"{"title":"缺少原型","template":"prd","prototype":"not-imported"}"#)
    try put(doc, "doc.md", "# 示例文档")
    let unsafe = source.appendingPathComponent("docs/unsafe")
    try put(unsafe, "meta.json", #"{"title":"危险来源"}"#)
    try FileManager.default.createSymbolicLink(at: unsafe.appendingPathComponent("doc.md"), withDestinationURL: doc.appendingPathComponent("doc.md"))
    let review = try library.previewMigration(from: source)
    #expect(throws: LibraryIssue.self) { try library.previewMigration(from: library.root) }
    let results = try library.importMigration(review, choices: Dictionary(uniqueKeysWithValues: review.items.map { ($0.id, .keep) }))
    #expect(results.count { $0.status == .imported } == 3)
    #expect(results.first { $0.item.sourceID == "unsafe" }?.status == .failed)
    #expect(try library.find(.elements, "comp-example").meta.name == "示例（⌘K）")
    #expect(try library.find(.elements, "comp-example").meta.kind == "component")
    #expect(try library.find(.inspirations, "example").meta.sourceURL == "https://example.org")
    let imported = try library.find(.docs, "orphan")
    #expect(imported.meta.template == nil && imported.meta.prototype == nil)
    #expect(imported.meta.migrationNotes == ["缺少关联原型：not-imported", "缺少关联文档模板：prd"])
  }

  @Test func replacedSourcesAndSavedStyleCopiesDoNotStealMappings() throws {
    let library = try LibraryTests().temporaryLibrary()
    let source = library.root.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
      .resolvingSymlinksInPath()
    defer { try? FileManager.default.removeItem(at: source); try? FileManager.default.removeItem(at: library.root) }

    let style = source.appendingPathComponent("styles/legacy")
    try put(style, "meta.json", #"{"name":"Original style","slug":"legacy","platform":"web"}"#)
    try put(style, "DESIGN.md", "# Original")
    let old = source.appendingPathComponent("prototypes/old")
    try put(old, "meta.json", #"{"title":"同名工作台","slug":"old"}"#)
    try put(old, "index.html", "<!doctype html><html><body>A</body></html>")
    _ = try library.importMigration(
      library.previewMigration(from: source), choices: ["styles/legacy": .keep, "prototypes/old": .keep])
    let copy = try library.saveStyle(library.find(.styles, "legacy"), name: "A copy")
    #expect(try library.find(.styles, copy.id).meta.migrationOrigin == nil)

    let new = source.appendingPathComponent("prototypes/new")
    try put(new, "meta.json", #"{"title":"同名工作台","slug":"new","style":"legacy"}"#)
    try put(new, "index.html", "<!doctype html><html><body>B</body></html>")
    let doc = source.appendingPathComponent("docs/old-link")
    try put(doc, "meta.json", #"{"title":"旧原型的文档","prototype":"old"}"#)
    try put(doc, "doc.md", "# A")
    _ = try library.importMigration(
      library.previewMigration(from: source), choices: ["prototypes/new": .replace, "docs/old-link": .keep])
    #expect(try library.find(.prototypes, "old").meta.style == "legacy")
    let migrated = try library.find(.docs, "old-link")
    #expect(migrated.meta.prototype == nil)
    #expect(migrated.meta.migrationNotes == ["缺少关联原型：old"])
  }

  private func put(_ folder: URL, _ file: String, _ content: String) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try content.write(to: folder.appendingPathComponent(file), atomically: true, encoding: .utf8)
  }

  private func fingerprints(_ root: URL) throws -> [String: (data: Data, time: Date?)] {
    var result: [String: (Data, Date?)] = [:]
    let fm = FileManager.default
    let files = try #require(fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey]))
    for case let file as URL in files {
      let values = try file.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey])
      if values.isRegularFile == true {
        result[file.path] = (try Data(contentsOf: file), values.contentModificationDate)
      }
    }
    return result
  }
}
