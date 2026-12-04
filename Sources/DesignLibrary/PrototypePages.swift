import CryptoKit
import Darwin
import Foundation

public struct PrototypePage: Codable, Equatable, Sendable {
  public let id: String
  public let title: String
  public let requirement: String?
  public var filename: String { id == "home" ? "index.html" : "page-\(id).html" }

  static func isFilename(_ name: String) -> Bool {
    if name == "index.html" { return true }
    return name.wholeMatch(of: /page-[A-Za-z0-9_-]+\.html/) != nil
  }
}

extension Library {
  public func pages(_ prototype: Asset, draft: Bool = false) throws -> [PrototypePage] {
    let path = try file(prototype, draft ? "draft/pages.json" : "published/pages.json")
    guard FileManager.default.fileExists(atPath: path.path) else {
      if draft {
        let existing = try pages(prototype)
        if !existing.isEmpty { return existing }
      } else if !FileManager.default.fileExists(atPath: try file(prototype, "index.html").path) {
        return []
      }
      return [
        PrototypePage(
          id: "home", title: prototype.meta.name, requirement: prototype.meta.requirement)
      ]
    }
    let pages = try JSONDecoder().decode([PrototypePage].self, from: Data(contentsOf: path))
    guard pages.first?.id == "home", Set(pages.map(\.id)).count == pages.count,
      pages.allSatisfy({ !$0.title.isEmpty && PrototypePage.isFilename($0.filename) })
    else {
      throw LibraryIssue("页面清单无效，请检查 \(path.path)。")
    }
    return pages
  }

  public func addPage(_ prototype: Asset, title: String, requirement: String?) throws
    -> PrototypePage
  {
    let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty else { throw LibraryIssue("请填写页面标题。") }
    return try locked {
      let published = try pages(prototype)
      var working = try pages(prototype, draft: true)
      if let existing = working.first(where: {
        $0.title == title && $0.requirement == requirement && !published.contains($0)
      }) {
        return existing
      }
      for page in published {
        let source = try file(prototype, page.filename)
        let target = try file(prototype, "draft/" + page.filename)
        if !FileManager.default.fileExists(atPath: target.path),
          FileManager.default.fileExists(atPath: source.path)
        {
          try FileManager.default.copyItem(at: source, to: target)
        }
      }
      let page = PrototypePage(
        id: UUID().uuidString.lowercased(), title: title, requirement: requirement)
      working.append(page)
      try JSONEncoder().encode(working).write(
        to: file(prototype, "draft/pages.json"), options: .atomic)
      return page
    }
  }

  private func pageDigest(_ pages: [PrototypePage], _ contents: [Data]) throws -> String {
    var hash = SHA256()
    if pages.count == 1 {
      hash.update(data: contents[0])
    } else {
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.sortedKeys]
      hash.update(data: try encoder.encode(pages))
      for bytes in contents { hash.update(data: Data(SHA256.hash(data: bytes))) }
    }
    return hash.finalize().map { String(format: "%02x", $0) }.joined()
  }

  public func draftDigest(_ prototype: Asset) throws -> String? {
    let pages = try pages(prototype, draft: true)
    var contents: [Data] = []
    for page in pages {
      let url = try file(prototype, "draft/" + page.filename)
      guard FileManager.default.fileExists(atPath: url.path) else { return nil }
      contents.append(try Data(contentsOf: url))
    }
    return try pageDigest(pages, contents)
  }

  public func prototypeWorkingHTML(_ prototype: Asset, page: PrototypePage) throws -> String? {
    let draft = try file(prototype, "draft/" + page.filename)
    if FileManager.default.fileExists(atPath: draft.path) {
      return try String(contentsOf: requiredFile(prototype, "draft/" + page.filename), encoding: .utf8)
    }
    if FileManager.default.fileExists(atPath: try file(prototype, page.filename).path) {
      return try String(contentsOf: requiredFile(prototype, page.filename), encoding: .utf8)
    }
    return nil
  }

  public func saveModelRevision(
    _ prototype: Asset, page: PrototypePage, original: String, html: String
  ) throws {
    try validateModelHTML(html)
    try locked {
      let pages = try pages(prototype, draft: true)
      guard pages.contains(page), try prototypeWorkingHTML(prototype, page: page) == original else {
        throw LibraryIssue("工作稿在模型生成期间已变更。请重新读取后修改。")
      }
      for other in pages where other != page {
        let draft = try file(prototype, "draft/" + other.filename)
        if !FileManager.default.fileExists(atPath: draft.path),
          let existing = try prototypeWorkingHTML(prototype, page: other)
        {
          try existing.write(to: draft, atomically: true, encoding: .utf8)
        }
      }
      try html.write(to: file(prototype, "draft/" + page.filename), atomically: true, encoding: .utf8)
    }
  }

  public func prototypeDraftPreview(_ prototype: Asset) throws -> (html: [String: String], digest: String) {
    try locked {
      guard let digest = try draftDigest(prototype) else { throw LibraryIssue("工作稿尚未写齐。") }
      let pages = try pages(prototype, draft: true)
      return (try Dictionary(uniqueKeysWithValues: pages.map { page in
        (page.filename, try text(prototype, "draft/" + page.filename))
      }), digest)
    }
  }

  public func publishedPreview(_ prototype: Asset) throws -> (
    html: [String: String], checks: String?
  ) {
    try locked {
      let pages = try pages(prototype)
      if pages.isEmpty { return ([:], nil) }
      let contents = try pages.map { try Data(contentsOf: file(prototype, $0.filename)) }
      let digest = try pageDigest(pages, contents)
      let receipt = try file(prototype, ".checks/\(digest).txt")
      let checks =
        FileManager.default.fileExists(atPath: receipt.path)
        ? try String(contentsOf: receipt, encoding: .utf8) : nil
      return (
        Dictionary(
          uniqueKeysWithValues: zip(pages, contents).map {
            ($0.filename, String(decoding: $1, as: UTF8.self))
          }), checks
      )
    }
  }
  public func publishedChecks(_ prototype: Asset) throws -> String? {
    try publishedPreview(prototype).checks
  }

  public func publish(
    _ prototype: Asset, expectedDigest: String, checks: String,
    resolvedResources: [String: String] = [:]
  ) throws {
    try locked {
      let fm = FileManager.default
      let pages = try pages(prototype, draft: true)
      let contents = try pages.map { page in
        let url = try requiredFile(prototype, "draft/" + page.filename)
        let bytes = try Data(contentsOf: url)
        let source = String(data: bytes, encoding: .utf8)?.trimmingCharacters(
          in: .whitespacesAndNewlines
        ).lowercased()
        guard let source, source.hasPrefix("<!doctype html>"), source.contains("<html"),
          source.contains("<body"), source.contains("</html>")
        else {
          throw LibraryIssue("请补全 \(page.filename) 的 UTF-8 HTML 文档，重新测试后发布。")
        }
        return bytes
      }
      guard try pageDigest(pages, contents) == expectedDigest,
        !checks.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      else {
        throw LibraryIssue("工作副本已变化或缺少检查结果，请重新验证。")
      }
      if pages.count > 1 { try validateNavigation(pages, contents) }
      let missing = Set(prototype.meta.missingResources ?? [])
      guard Set(resolvedResources.keys) == missing,
        resolvedResources.values.allSatisfy({
          !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        })
      else {
        throw LibraryIssue(
          "请在 resolved_resources 中逐项说明这些缺项如何补齐并核对：" + missing.sorted().joined(separator: "、"))
      }
      if prototype.meta.missingResources != nil {
        for content in contents {
          let unresolved = externalReferences(in: String(decoding: content, as: UTF8.self))
          guard unresolved.isEmpty else {
            throw LibraryIssue("请先内嵌或替换这些资源，再验证：" + unresolved.joined(separator: "、"))
          }
        }
        if prototype.meta.missingResources?.isEmpty == false,
          let original = try? Data(
            contentsOf: requiredFile(prototype, "references/reference.html")),
          original == contents[0]
        {
          throw LibraryIssue("源快照仍有缺项，请先补齐资源，再离线核对。")
        }
      }
      let receipt = try file(prototype, ".checks/\(expectedDigest).txt")
      try fm.createDirectory(
        at: receipt.deletingLastPathComponent(), withIntermediateDirectories: true)
      let record = ([checks] + missing.sorted().map { $0 + " — " + resolvedResources[$0]! }).joined(
        separator: "\n")
      try record.write(to: receipt, atomically: true, encoding: .utf8)
      let stage = try file(prototype, ".publish-" + UUID().uuidString)
      try fm.createDirectory(at: stage, withIntermediateDirectories: false)
      defer { try? fm.removeItem(at: stage) }
      for (page, bytes) in zip(pages, contents) {
        try bytes.write(to: stage.appendingPathComponent(page.filename))
      }
      try JSONEncoder().encode(pages).write(to: stage.appendingPathComponent("pages.json"))
      let live = try file(prototype, "published")
      try fm.createDirectory(at: live, withIntermediateDirectories: true)
      // Preserve first-release bookmarks while switching only the published files, never the editor's draft.
      for page in pages {
        let alias = try folder(prototype).appendingPathComponent(page.filename)
        let destination = "published/" + page.filename
        if (try? fm.destinationOfSymbolicLink(atPath: alias.path)) == destination { continue }
        _ = try checked(alias)
        if fm.fileExists(atPath: alias.path) {
          guard page.id == "home" else { throw LibraryIssue("已有同名文件：\(alias.path)") }
          let old = try file(prototype, destination)
          if !fm.fileExists(atPath: old.path) { try fm.copyItem(at: alias, to: old) }
        }
        let link = try file(prototype, ".link-" + UUID().uuidString)
        defer { try? fm.removeItem(at: link) }
        try fm.createSymbolicLink(atPath: link.path, withDestinationPath: destination)
        guard rename(link.path, alias.path) == 0 else {
          throw POSIXError(.init(rawValue: errno) ?? .EIO)
        }
      }
      guard renameatx_np(AT_FDCWD, stage.path, AT_FDCWD, live.path, UInt32(RENAME_SWAP)) == 0 else {
        throw POSIXError(.init(rawValue: errno) ?? .EIO)
      }
    }
  }
}

private func validateNavigation(_ pages: [PrototypePage], _ contents: [Data]) throws {
  let filenames = Set(pages.map(\.filename))
  var outbound: [String: Set<String>] = [:]
  var inbound: [String: Set<String>] = [:]
  for (page, data) in zip(pages, contents) {
    let doc = try XMLDocument(
      data: data, options: [.documentTidyHTML, .nodeLoadExternalEntitiesNever])
    for anchor in try doc.nodes(forXPath: "//a/@href | //area/@href") {
      guard let href = anchor.stringValue, let url = URLComponents(string: href), url.scheme == nil,
        url.host == nil, !url.path.isEmpty
      else { continue }
      let path = url.path.hasPrefix("./") ? String(url.path.dropFirst(2)) : url.path
      guard path.hasSuffix(".html") else { continue }
      guard filenames.contains(path) else {
        throw LibraryIssue("页面 \(page.filename) 链接到了清单外的 \(path)。")
      }
      outbound[page.filename, default: []].insert(path)
      inbound[path, default: []].insert(page.filename)
    }
  }
  func reachable(_ edges: [String: Set<String>]) -> Set<String> {
    var seen: Set<String> = []
    var next = ["index.html"]
    while let page = next.popLast() {
      if seen.insert(page).inserted { next.append(contentsOf: edges[page] ?? []) }
    }
    return seen
  }
  let disconnected = filenames.subtracting(reachable(outbound).intersection(reachable(inbound)))
  guard disconnected.isEmpty else {
    throw LibraryIssue("请为这些页面补充与首页往返的相对链接：" + disconnected.sorted().joined(separator: "、"))
  }
}
