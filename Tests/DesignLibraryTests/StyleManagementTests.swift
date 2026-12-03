import Foundation
import Testing

@testable import DesignLibrary

struct StyleManagementTests {
  @Test func favoriteIsSharedAndCanBeRemovedWithoutChangingBuiltIn() throws {
    let library = try LibraryTests().temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: library.root) }
    let card = try library.find(.styles, "figma")
    #expect(
      try library.favoriteStyleIDs() == ["ant-design-web", "vant-mobile-app", "weui-miniapp"])
    let initialMetadata = try library.text(card, "meta.json")
    try library.setStyleFavorite(card, favorite: true)
    let second = try Library(root: library.root)
    #expect(try second.list(.styles, scope: "mine").contains(card))
    #expect(try second.list(.styles, scope: "builtin").contains(card))
    try second.setStyleFavorite(card, favorite: false)
    #expect(try !library.list(.styles, scope: "mine").contains(card))
    #expect(try library.text(card, "meta.json") == initialMetadata)
  }

  @Test func mixedPersonalCardCarriesWorkingPreviewRulesAndAttribution() throws {
    let library = try LibraryTests().temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: library.root) }
    let base = try library.find(.styles, "figma")
    let donor = try library.find(.styles, "resend")
    let component = try library.find(.elements, "comp-filter-bar")
    let original = try library.text(base, "DESIGN.md")
    let preview = try library.text(base, "preview.html")
    let mixed = try library.saveStyle(base, name: "工单台", paletteFrom: donor, element: component)
    let found = try library.find(.styles, mixed.id)
    #expect(found.meta.palette == donor.meta.palette)
    #expect(try library.list(.styles, scope: "mine").contains(mixed))
    let html = try library.text(mixed, "preview.html")
    #expect(html.contains("background: #FCFDFF"))
    #expect(html.contains(":root{--bg:#000000;--fg:#FCFDFF;--surface:#000000}"))
    #expect(
      html.contains(
        "body{background:var(--bg);color:var(--fg)}header,footer{background:var(--surface)}"))
    #expect(html.contains("sandbox=\"allow-scripts\""))
    #expect(html.contains("核对字段"))
    #expect(html.contains("color:#000000;background:#FCFDFF"))
    let rules = try library.text(mixed, "DESIGN.md")
    #expect(rules.contains("页面背景使用 #000000，正文使用 #FCFDFF"))
    #expect(rules.hasPrefix("---\nname: \"工单台\""))
    #expect(rules.contains("slug: \"\(mixed.id)\""))
    #expect(rules.contains(try library.text(component, "ELEMENT.md")))
    let references = try library.referenceFiles(mixed)
    #expect(references.contains { $0.hasSuffix("/source/LICENSE") })
    #expect(references.contains { $0.hasSuffix("/ELEMENT.md") })
    let proto = try library.createPrototype(requirement: "核对字段", style: mixed)
    #expect(proto.meta.style == mixed.id)
    #expect(try library.text(base, "DESIGN.md") == original)
    #expect(try library.text(base, "preview.html") == preview)
  }

  @Test func paletteElementRecolorsTheSavedStyleAndCarriesItsLicense() throws {
    let library = try LibraryTests().temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: library.root) }
    let base = try library.find(.styles, "figma")
    let nord = try library.find(.elements, "palette-nord")
    let mixed = try library.saveStyle(base, name: "北欧工作台", element: nord)
    #expect(mixed.meta.palette == nord.meta.palette)
    #expect(try library.text(mixed, "preview.html").contains("--bg:#2E3440;--fg:#ECEFF4;--surface:#3B4252"))
    #expect(try library.referenceFiles(mixed).contains { $0.contains("mix-") && $0.hasSuffix("/LICENSE") })
  }

  @Test func oldResendPreviewCanUseALightCanvasAndReadableLabels() throws {
    let library = try LibraryTests().temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: library.root) }
    let base = try library.find(.styles, "resend")
    let ant = try library.find(.styles, "ant-design-web")
    let copy = try library.saveStyle(base, name: "浅色邮件报告", paletteFrom: ant)
    let result = try library.text(copy, "preview.html")
    #expect(result.contains(":root{--bg:#F4F6FA;--fg:#182231;--surface:#FFFFFF}"))
    #expect(
      result.contains(
        "body{background:var(--bg);color:var(--fg)}section{background:var(--surface)}header span,dt,figcaption{color:inherit}"
      ))
    #expect(result.contains("Delivered emails"))
  }

  @Test func screenshotMixCreatesNewSampleAndPreservesReferencePhoto() throws {
    let library = try LibraryTests().temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: library.root) }
    let photo = library.seedRoot.appendingPathComponent(
      "inspiration-feed/media-cache/form-studies.png")
    let base = try library.importReference(
      capture: nil, localPath: photo.path, style: true, title: "参考")
    let oldPreview = try library.text(base, "preview.html")
    let mixed = try library.saveStyle(
      base, name: "工单状态", paletteFrom: library.find(.styles, "ant-design-web"),
      element: library.find(.elements, "comp-filter-bar"))
    let preview = try library.text(mixed, "preview.html")
    #expect(oldPreview.contains("data:image/png;base64,"))
    #expect(!preview.contains("data:image/png;base64,"))
    #expect(preview.contains("<h1>工单状态</h1>"))
    #expect(preview.contains("--bg:#F4F6FA;--fg:#182231"))
    #expect(preview.contains("核对字段"))
    #expect(
      try Data(contentsOf: library.requiredFile(mixed, "source/reference.png"))
        == Data(contentsOf: photo))
  }

  @Test func editAndTrashArePersonalAndDoNotOverwriteAnotherEdit() throws {
    let library = try LibraryTests().temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: library.root) }
    let base = try library.find(.styles, "figma")
    #expect(throws: LibraryIssue.self) { try library.refineStyle(base, design: "不可写") }
    #expect(throws: LibraryIssue.self) { try library.trashStyle(base) }
    let copy = try library.saveStyle(base, name: "自己的工作台")
    let first = try library.text(copy, "DESIGN.md")
    for field in ["name", "platform", "slug", "palette"] {
      let changed = first.replacingOccurrences(of: "\n\(field):", with: "\n\(field): edited-")
      #expect(changed != first)
      #expect(throws: LibraryIssue.self) {
        try library.refineStyle(copy, design: changed, original: first)
      }
    }
    #expect(try library.text(copy, "DESIGN.md") == first)
    try library.refineStyle(copy, design: "使用原有字段。", original: first)
    #expect(throws: LibraryIssue.self) {
      try library.refineStyle(copy, design: "已过期的编辑", original: first)
    }
    #expect(try library.text(copy, "DESIGN.md").contains("使用原有字段。"))
    try library.setStyleFavorite(copy, favorite: true)
    let trashed = try #require(try library.trashStyle(copy))
    defer { try? FileManager.default.removeItem(at: trashed) }
    #expect(
      FileManager.default.fileExists(atPath: trashed.appendingPathComponent("DESIGN.md").path))
    #expect(try !library.favoriteStyleIDs().contains(copy.id))
    #expect(throws: LibraryIssue.self) { try library.find(.styles, copy.id) }
    #expect(try library.find(.styles, base.id) == base)
  }

  @Test func existingPersonalCardRemainsEditableWhenANewSeedSharesItsID() throws {
    let library = try LibraryTests().temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: library.root) }
    let base = try library.find(.styles, "figma")
    let copy = try library.saveStyle(base, name: "自己的中台规范")
    let id = "ant-design-web"
    let destination = try library.folder(library.find(.styles, id))
    try FileManager.default.removeItem(at: destination)
    try FileManager.default.moveItem(at: library.folder(copy), to: destination)
    let metadata = destination.appendingPathComponent("meta.json")
    var fields = try JSONDecoder().decode(Metadata.self, from: Data(contentsOf: metadata))
    fields.slug = id
    try JSONEncoder().encode(fields).write(to: metadata)
    let upgraded = try Library(root: library.root)
    let card = try upgraded.find(.styles, id)
    #expect(card.meta.isBuiltIn == false)
    try upgraded.refineStyle(card, design: "优先展示现有订单状态。")
    #expect(try upgraded.text(card, "DESIGN.md").contains("优先展示现有订单状态。"))
    let trashed = try #require(try upgraded.trashStyle(card))
    defer { try? FileManager.default.removeItem(at: trashed) }
    #expect(!FileManager.default.fileExists(atPath: destination.path))
  }

  @Test func copyingImportedCardKeepsExtraMetadataAndRejectsLinkedResources() throws {
    let library = try LibraryTests().temporaryLibrary()
    defer { try? FileManager.default.removeItem(at: library.root) }
    let base = try library.find(.styles, "figma")
    let url = try library.requiredFile(base, "meta.json")
    var fields = try #require(
      JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    fields["tags"] = ["studio"]
    try JSONSerialization.data(withJSONObject: fields).write(to: url, options: .atomic)
    let copy = try library.saveStyle(base, name: "个人卡")
    let output = try Data(contentsOf: library.requiredFile(copy, "meta.json"))
    let saved = try #require(JSONSerialization.jsonObject(with: output) as? [String: Any])
    #expect(saved["tags"] as? [String] == ["studio"])
    let bad = try library.file(copy, "source/link")
    try FileManager.default.createSymbolicLink(at: bad, withDestinationURL: library.root)
    #expect(throws: LibraryIssue.self) { try library.saveStyle(copy, name: "不会留下半张卡") }
    #expect(try library.list(.styles, query: "不会留下半张卡").isEmpty)
  }
}
