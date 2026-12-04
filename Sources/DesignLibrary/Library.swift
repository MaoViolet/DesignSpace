import CryptoKit
import Darwin
import Foundation

public enum CollectionKind: String, CaseIterable, Codable, Sendable {
  case styles, elements, inspirations, prototypes, docs, templates
  public var folder: String {
    switch self {
    case .elements: "library/elements"
    case .inspirations: "library/inspirations"
    case .templates: "doc-templates"
    default: rawValue
    }
  }
  public var label: String {
    switch self {
    case .styles: "风格卡"
    case .elements: "素材库"
    case .inspirations: "灵感"
    case .prototypes: "原型"
    case .docs: "需求文档"
    case .templates: "文档模板"
    }
  }
}

public struct Metadata: Codable, Equatable, Sendable {
  public var name: String
  public var slug: String
  public var platform: String?
  public var palette: [String]?
  public var license: String?
  public var sourceURL: String?
  public var subtitle: String?
  public var kind: String?
  public var isBuiltIn: Bool?
  public var requirement: String?
  public var style: String?
  public var mix: String?
  public var template: String?
  public var sourceDocument: String?
  public var prototype: String?
  public var references: [String]?
  public var missingResources: [String]?
  public var migrationOrigin: MigrationOrigin?
  var migrationPending: [String: String]?
}

public struct Asset: Identifiable, Equatable, Sendable {
  public let collection: CollectionKind
  public let meta: Metadata
  public var id: String { meta.slug }
}

public struct LibraryIssue: LocalizedError, Sendable {
  public let message: String
  public init(_ message: String) { self.message = message }
  public var errorDescription: String? { message }
}

public struct Library: Sendable {
  public let root: URL
  let seedRoot: URL
  private let seedRanks: [CollectionKind: [String: Int]]
  private var fm: FileManager { .default }

  public static var defaultRoot: URL {
    if let path = ProcessInfo.processInfo.environment["DESIGNSPEC_LIBRARY"], path.hasPrefix("/") {
      return URL(fileURLWithPath: path, isDirectory: true)
    }
    return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      "Documents/DesignSpec")
  }

  public init(root: URL = Library.defaultRoot) throws {
    let fm = FileManager.default
    self.root = root.standardizedFileURL.resolvingSymlinksInPath()
    try fm.createDirectory(at: self.root, withIntermediateDirectories: true)
    let installedSeed = Bundle.main.executableURL?
      .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(
        "Resources/Seed")
    let seedRoot: URL?
    if let installedSeed, fm.fileExists(atPath: installedSeed.path) {
      seedRoot = installedSeed
    } else {
      seedRoot = Bundle.module.url(forResource: "Seed", withExtension: nil)
    }
    guard let seedRoot else { throw LibraryIssue("安装缺少初始资产。") }
    self.seedRoot = seedRoot
    var ranks: [CollectionKind: [String: Int]] = [:]
    for (kind, name) in [(CollectionKind.styles, "style-order.json"), (.elements, "element-order.json")] {
      let order = try JSONDecoder().decode(
        [String].self, from: Data(contentsOf: seedRoot.appendingPathComponent(name)))
      ranks[kind] = Dictionary(order.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: min)
    }
    self.seedRanks = ranks
    try locked {
      for relative in CollectionKind.allCases.map(\.folder) + ["library/catalog"] {
        let folder = try checked(self.root.appendingPathComponent(relative))
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let seed = seedRoot.appendingPathComponent(relative)
        guard fm.fileExists(atPath: seed.path) else { continue }
        for source in try fm.contentsOfDirectory(
          at: seed, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        {
          let target = try checked(folder.appendingPathComponent(source.lastPathComponent))
          guard !fm.fileExists(atPath: target.path) else { continue }
          let temporary = folder.appendingPathComponent(".seed-" + UUID().uuidString)
          defer { try? fm.removeItem(at: temporary) }
          try fm.copyItem(at: source, to: temporary)
          try fm.moveItem(at: temporary, to: target)
        }
      }
    }
  }

  func locked<T>(_ body: () throws -> T) throws -> T {
    let descriptor = open(
      root.appendingPathComponent(".designspec.lock").path, O_CREAT | O_RDWR | O_NOFOLLOW, 0o600)
    guard descriptor >= 0 else { throw LibraryIssue("无法写入资产库 \(root.path)，请检查目录权限。") }
    defer { close(descriptor) }
    guard flock(descriptor, LOCK_EX) == 0 else { throw LibraryIssue("无法锁定资产库。") }
    defer { flock(descriptor, LOCK_UN) }
    return try body()
  }

  func checked(_ url: URL) throws -> URL {
    let normalized = url.standardizedFileURL
    guard normalized.path.hasPrefix(root.path + "/") else { throw LibraryIssue("路径超出资产库。") }
    var node = normalized
    while node.path != root.path {
      if (try? fm.destinationOfSymbolicLink(atPath: node.path)) != nil {
        throw LibraryIssue("资产路径包含符号链接：\(node.lastPathComponent)")
      }
      node.deleteLastPathComponent()
    }
    return normalized
  }

  public func folder(_ asset: Asset) throws -> URL {
    try checked(
      root.appendingPathComponent(asset.collection.folder).appendingPathComponent(asset.id))
  }

  public func file(_ asset: Asset, _ name: String) throws -> URL {
    guard !name.isEmpty, !name.hasPrefix("/"),
      !name.split(separator: "/").contains(where: { $0 == ".." || $0 == "." })
    else {
      throw LibraryIssue("无效的资产文件名。")
    }
    let location = try folder(asset).appendingPathComponent(name)
    if asset.collection == .prototypes, PrototypePage.isFilename(name),
      (try? fm.destinationOfSymbolicLink(atPath: location.path)) == "published/" + name
    {
      return try checked(folder(asset).appendingPathComponent("published/" + name))
    }
    return try checked(location)
  }

  public func text(_ asset: Asset, _ name: String) throws -> String {
    try String(contentsOf: file(asset, name), encoding: .utf8)
  }

  public func requiredFile(_ asset: Asset, _ name: String) throws -> URL {
    let location = try file(asset, name)
    guard fm.isReadableFile(atPath: location.path),
      (try? location.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
    else { throw LibraryIssue("请在 \(asset.meta.name) 中恢复可读文件 \(location.path)，再按原 ID 继续。") }
    return location
  }

  public func list(
    _ collection: CollectionKind, query: String = "", platform: String? = nil,
    scope: String? = nil, kind: String? = nil
  ) throws -> [Asset] {
    try scan(collection, query: query, platform: platform, scope: scope, kind: kind).assets
  }

  public func scan(
    _ collection: CollectionKind, query: String = "", platform: String? = nil,
    scope: String? = nil, kind: String? = nil
  ) throws -> (assets: [Asset], warnings: [String]) {
    let dir = try checked(root.appendingPathComponent(collection.folder))
    let children = try fm.contentsOfDirectory(
      at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)
    let favoriteIDs = collection == .styles && scope == "mine" ? try favoriteStyleIDs() : []
    let siteTerms = query.split { $0.isWhitespace || "、，,".contains($0) }.map(String.init)
    var results: [Asset] = []
    var warnings: [String] = []
    for child in children {
      do {
        let location = try checked(child)
        guard try location.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
          continue
        }
        let metaURL = try checked(location.appendingPathComponent("meta.json"))
        var meta: Metadata
        do { meta = try JSONDecoder().decode(Metadata.self, from: Data(contentsOf: metaURL)) } catch
        {
          throw LibraryIssue("无法读取 \(metaURL.path)：\(error.localizedDescription)")
        }
        guard meta.slug == child.lastPathComponent, !meta.name.isEmpty else {
          throw LibraryIssue("名称或 slug 无效：\(metaURL.path)")
        }
        if collection == .elements,
          ["status-list", "disclosure-motion", "disclosure-icon", "order-status-colors", "system-table-type"].contains(meta.slug)
        {
          let repository = "https://github.com/MaoViolet/DesignSpace/tree/main/"
          if meta.sourceURL == repository + "Sources/DesignLibrary/Seed/library/elements/" + meta.slug {
            meta.sourceURL = repository + "Examples/elements/" + meta.slug
          }
        }
        if let platform, platform != meta.platform { continue }
        if let kind, kind != meta.kind { continue }
        if scope == "mine", meta.isBuiltIn == true, !favoriteIDs.contains(meta.slug) { continue }
        if scope == "builtin", meta.isBuiltIn != true { continue }
        var searchable = [meta.name, meta.slug, meta.subtitle ?? ""].joined(separator: " ")
        if collection == .styles, meta.isBuiltIn == true {
          // These cards shipped with shorter IDs. Existing prototypes still refer to them.
          switch meta.slug {
          case "figma": searchable += " figma-blocks-web Figma 撞色积木官网"
          case "resend": searchable += " resend-site-web Resend 黑曜石 API 官网"
          default: break
          }
        }
        let asset = Asset(collection: collection, meta: meta)
        if collection == .inspirations, !siteTerms.isEmpty {
          searchable += " " + (meta.sourceURL ?? "")
          if !siteTerms.allSatisfy(searchable.localizedCaseInsensitiveContains) {
            searchable += " " + (try text(asset, "REFERENCE.md"))
            guard siteTerms.allSatisfy(searchable.localizedCaseInsensitiveContains) else { continue }
          }
        } else if !query.isEmpty, !searchable.localizedCaseInsensitiveContains(query) {
          continue
        }
        results.append(asset)
      } catch { warnings.append("\(child.lastPathComponent)：\(error.localizedDescription)") }
    }
    return (
      results.sorted {
        if let ranks = seedRanks[collection] {
          let left = $0.meta.isBuiltIn == true ? ranks[$0.id] ?? .max : .max
          let right = $1.meta.isBuiltIn == true ? ranks[$1.id] ?? .max : .max
          if left != right { return left < right }
        }
        let order = $0.meta.name.localizedStandardCompare($1.meta.name)
        return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
      }, warnings.sorted()
    )
  }

  public func find(_ collection: CollectionKind, _ query: String) throws -> Asset {
    let value = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty else { throw LibraryIssue("请提供\(collection.label)名称或 ID。") }
    let (items, warnings) = try scan(collection, query: value)
    if let exact = items.first(where: { $0.id == value }) { return exact }
    let byName = items.filter { $0.meta.name.caseInsensitiveCompare(value) == .orderedSame }
    // Resolve the original client ID before accepting a similarly named personal template.
    if collection == .templates, value == "prd-standard", byName.isEmpty {
      guard let standard = try list(.templates, query: "prd").first(where: { $0.id == "prd" }) else {
        throw LibraryIssue("找不到标准 PRD 模板。")
      }
      return standard
    }
    let matches = byName.isEmpty ? items : byName
    guard matches.count == 1, let result = matches.first else {
      if matches.isEmpty {
        throw LibraryIssue(
          (["找不到\(collection.label)「\(value)」。"] + warnings).joined(separator: "\n"))
      }
      throw LibraryIssue(
        "请按 ID 选择：" + matches.map { "\($0.meta.name) [\($0.id)]" }.joined(separator: "，"))
    }
    return result
  }

  func create(
    _ collection: CollectionKind, _ meta: Metadata, references: [URL] = [],
    populate: (URL) throws -> Void = { _ in }
  ) throws
    -> Asset
  {
    let item = Asset(collection: collection, meta: meta)
    let target = try folder(item)
    let stage = target.deletingLastPathComponent().appendingPathComponent(".new-" + meta.slug)
    try fm.createDirectory(at: stage, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: stage) }
    if collection == .prototypes {
      try fm.createDirectory(
        at: stage.appendingPathComponent("draft"), withIntermediateDirectories: false)
    }
    if !references.isEmpty {
      let referenceDir = stage.appendingPathComponent("references")
      try fm.createDirectory(at: referenceDir, withIntermediateDirectories: false)
      for (i, source) in references.enumerated() {
        let values = try source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else {
          throw LibraryIssue("请选择普通参考文件。")
        }
        try fm.copyItem(
          at: source, to: referenceDir.appendingPathComponent("\(i)-" + source.lastPathComponent))
      }
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(meta).write(to: stage.appendingPathComponent("meta.json"), options: .atomic)
    try populate(stage)
    try fm.moveItem(at: stage, to: target)
    return item
  }

  public func createPrototype(
    requirement: String, style: Asset, title: String? = nil, mix: String? = nil,
    platform: String? = nil, references: [URL] = [], generatedHTML: String? = nil
  ) throws -> Asset {
    let brief = requirement.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !brief.isEmpty else { throw LibraryIssue("请输入页面需求。") }
    _ = try requiredFile(style, "DESIGN.md")
    let target = platform ?? style.meta.platform ?? "web"
    guard ["web", "app", "miniapp"].contains(target) else { throw LibraryIssue("平台无效。") }
    let name = title?.trimmingCharacters(in: .whitespacesAndNewlines)
    var meta = Metadata(
      name: name.flatMap { $0.isEmpty ? nil : $0 } ?? String(brief.prefix(42)),
      slug: UUID().uuidString.lowercased())
    meta.platform = target
    meta.requirement = brief
    meta.style = style.id
    meta.mix = mix
    meta.references = references.enumerated().map {
      "references/\($0.offset)-" + $0.element.lastPathComponent
    }
    return try create(.prototypes, meta, references: references) { dir in
      if let generatedHTML {
        try validateModelHTML(generatedHTML)
        try generatedHTML.write(
          to: dir.appendingPathComponent("draft/index.html"), atomically: true, encoding: .utf8)
      }
    }
  }

  public func createDocument(
    template: Asset, prototype: Asset?, scope: String?, markdown: String? = nil
  ) throws -> Asset {
    _ = try requiredFile(template, "template.md")
    let title =
      prototype.map { $0.meta.name + " · " + template.meta.name }
      ?? scope.flatMap { $0.isEmpty ? nil : String($0.prefix(40)) } ?? template.meta.name
    var meta = Metadata(name: title, slug: UUID().uuidString.lowercased())
    meta.template = template.id
    meta.prototype = prototype?.id
    meta.requirement = scope
    return try create(.docs, meta) { dir in
      if let markdown {
        guard !markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
          throw LibraryIssue("模型没有生成可保存的需求文档。")
        }
        try markdown.write(to: dir.appendingPathComponent("doc.md"), atomically: true, encoding: .utf8)
      }
    }
  }

  public func createTemplate(from document: Asset, title: String, markdown: String) throws -> Asset {
    guard document.collection == .docs else { throw LibraryIssue("请选择需求文档。") }
    let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, !markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw LibraryIssue("请填写模板名称和 Markdown 内容。")
    }
    let source = try requiredFile(document, "doc.md")
    let sourceText = try String(contentsOf: source, encoding: .utf8)
    guard !sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw LibraryIssue("来源文档尚未填写内容。")
    }
    var meta = Metadata(name: name, slug: UUID().uuidString.lowercased())
    meta.sourceDocument = document.id
    return try create(.templates, meta) { stage in
      try markdown.write(to: stage.appendingPathComponent("template.md"), atomically: true, encoding: .utf8)
    }
  }

  public func bind(_ document: Asset, to prototype: Asset?) throws {
    guard document.collection == .docs else { throw LibraryIssue("请选择需求文档。") }
    try locked {
      let url = try file(document, "meta.json")
      var data = try JSONDecoder().decode(Metadata.self, from: Data(contentsOf: url))
      data.prototype = prototype?.id
      data.migrationPending?.removeValue(forKey: "prototype")
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
      try encoder.encode(data).write(to: url, options: .atomic)
    }
  }

  public func draft(for prototype: Asset) throws -> URL {
    try locked {
      let work = try file(prototype, "draft/index.html")
      let published = try file(prototype, "index.html")
      if !fm.fileExists(atPath: work.path), fm.fileExists(atPath: published.path) {
        try fm.copyItem(at: published, to: work)
      }
      return work
    }
  }

  public func referenceFiles(_ asset: Asset) throws -> [String] {
    let directory = try file(asset, "source")
    guard fm.fileExists(atPath: directory.path) else { return [] }
    var paths: [String] = []
    func collect(_ folder: URL) throws {
      for entry in try fm.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
        options: .skipsHiddenFiles)
      {
        let path = try checked(entry)
        let properties = try path.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey])
        if properties.isDirectory == true {
          try collect(path)
        } else if properties.isRegularFile == true {
          paths.append(path.path)
        }
      }
    }
    try collect(directory)
    return paths.sorted()
  }

}
