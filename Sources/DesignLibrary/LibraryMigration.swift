import CryptoKit
import Darwin
import Foundation

public struct MigrationOrigin: Codable, Equatable, Sendable {
  let root: String
  let id: String
  let digest: String
}

public struct MigrationItem: Identifiable, Equatable, Sendable {
  public enum Status: Equatable, Sendable {
    case ready
    case conflict([String])
    case imported
    case invalid(String)
  }

  public let collection: CollectionKind
  public let sourceID: String
  public let name: String
  public let status: Status
  public var id: String { collection.rawValue + "/" + sourceID }
  public var canReplace: Bool { targetDigest != nil }

  let digest: String?
  let previous: String?
  let targetDigest: String?
}

public struct MigrationPreview: Sendable {
  public let source: URL
  public let items: [MigrationItem]
  public let warnings: [String]
}

public enum MigrationChoice: Hashable, Sendable {
  case keep
  case replace
}

public struct MigrationOutcome: Identifiable, Sendable {
  public enum Status: Equatable, Sendable { case imported, skipped, failed }

  public let item: MigrationItem
  public let status: Status
  public let localID: String?
  public let notes: [String]
  public var id: String { item.id }
}

private enum MigrationRelation: String, CaseIterable {
  case style, prototype, template, sourceDocument

  var collection: CollectionKind {
    switch self {
    case .style: .styles
    case .prototype: .prototypes
    case .template: .templates
    case .sourceDocument: .docs
    }
  }

  func missing(_ id: String) -> String { "缺少关联" + collection.label + "：" + id }
}

extension Metadata {
  public var migrationNotes: [String] {
    MigrationRelation.allCases.compactMap { field in
      migrationPending?[field.rawValue].map(field.missing)
    }
  }
}

private struct MigrationInput {
  let metadata: Metadata
  var fields: [String: Any]
  var files: [String: Data]
  let digest: String
}

private struct MigrationPage: Decodable {
  let id: String
  let title: String
  let filename: String?
  let requirement: String?
}

extension Library {
  // Import dependencies before the documents that link to them.
  private static let migrationOrder: [CollectionKind] = [
    .styles, .elements, .inspirations, .templates, .prototypes, .docs,
  ]

  public func previewMigration(from folder: URL) throws -> MigrationPreview {
    let source = folder.standardizedFileURL.resolvingSymlinksInPath()
    guard folder.isFileURL, source.path != root.path,
      !source.path.hasPrefix(root.path + "/"), !root.path.hasPrefix(source.path + "/")
    else { throw LibraryIssue("请选择与当前资料库独立的旧库目录。") }
    return try locked { try scanMigration(source) }
  }

  public func importMigration(
    _ preview: MigrationPreview, choices: [String: MigrationChoice]
  ) throws -> [MigrationOutcome] {
    try locked {
      let current = try scanMigration(preview.source)
      let fresh = Dictionary(uniqueKeysWithValues: current.items.map { ($0.id, $0) })
      var links = Dictionary(uniqueKeysWithValues: current.items.compactMap { item in
        item.previous.map { (item.id, $0) }
      })
      var replacedTargets = Set<String>()
      var results: [MigrationOutcome] = []
      for item in preview.items {
        if case .invalid(let error) = item.status {
          results.append(.init(item: item, status: .failed, localID: nil, notes: [error]))
          continue
        }
        guard let choice = choices[item.id], item.status != .imported else {
          results.append(.init(item: item, status: .skipped, localID: links[item.id], notes: []))
          continue
        }
        do {
          guard let latest = fresh[item.id], latest.digest == item.digest else {
            throw LibraryIssue("源文件已变化，请刷新预览。")
          }
          if let previous = latest.previous {
            results.append(.init(item: item, status: .skipped, localID: previous, notes: []))
            continue
          }

          let fm = FileManager.default
          let collection = try checked(root.appendingPathComponent(item.collection.folder))
          let id: String
          if choice == .replace {
            guard case .conflict(let ids) = item.status, ids.count == 1, let target = ids.first,
              item.status == latest.status, item.targetDigest != nil,
              item.targetDigest == latest.targetDigest,
              replacedTargets.insert(item.collection.rawValue + "/" + target).inserted
            else { throw LibraryIssue("替换目标不唯一或已变化，请刷新预览。") }
            id = target
          } else {
            // Preserve the source ID when it is available, even if another asset shares the title.
            id = fm.fileExists(atPath: collection.appendingPathComponent(item.sourceID).path)
              ? UUID().uuidString.lowercased() : item.sourceID
          }
          let target = try checked(collection.appendingPathComponent(id))
          var input = try migrationInput(preview.source, kind: item.collection, id: item.sourceID)
          guard input.digest == item.digest else { throw LibraryIssue("源文件已变化，请刷新预览。") }
          var notes: [String] = []
          var pending: [String: String] = [:]
          for relation in MigrationRelation.allCases {
            let field = relation.rawValue
            guard let sourceID = input.fields[field] as? String, !sourceID.isEmpty else { continue }
            // Bind after the batch commits, so replacements cannot invalidate a previously resolved link.
            pending[field] = sourceID
            input.fields.removeValue(forKey: field)
          }
          let origin = MigrationOrigin(root: preview.source.path, id: item.sourceID, digest: input.digest)
          input.fields["migrationOrigin"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(origin))
          input.fields["migrationPending"] = pending
          input.fields["slug"] = id
          input.fields["isBuiltIn"] = false
          input.files["meta.json"] = try JSONSerialization.data(withJSONObject: input.fields, options: [.prettyPrinted, .sortedKeys])

          let stagingRoot = try checked(collection.appendingPathComponent(".migration"))
          try fm.createDirectory(at: stagingRoot, withIntermediateDirectories: true)
          let stage = try checked(stagingRoot.appendingPathComponent(UUID().uuidString.lowercased()))
          try fm.createDirectory(at: stage, withIntermediateDirectories: false)
          var retainedBackup = false
          defer { if !retainedBackup { try? fm.removeItem(at: stage) } }
          for (relative, bytes) in input.files {
            let file = stage.appendingPathComponent(relative)
            try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try bytes.write(to: file)
          }
          if item.collection == .prototypes {
            for path in input.files.keys where path.hasPrefix("published/") {
              let name = String(path.dropFirst("published/".count))
              guard PrototypePage.isFilename(name) else { continue }
              try fm.createSymbolicLink(atPath: stage.appendingPathComponent(name).path, withDestinationPath: path)
            }
          }
          if choice == .replace {
            guard item.targetDigest == migrationDigest(try migrationFiles(at: target)) else {
              throw LibraryIssue("替换目标已有修改，请刷新预览。")
            }
            guard renameatx_np(AT_FDCWD, stage.path, AT_FDCWD, target.path, UInt32(RENAME_SWAP)) == 0 else {
              throw POSIXError(.init(rawValue: errno) ?? .EIO)
            }
            retainedBackup = true
            notes.append("原条目备份于 \(stage.path)")
          } else {
            try fm.moveItem(at: stage, to: target)
          }
          if choice == .replace {
            let prefix = item.collection.rawValue + "/"
            links = links.filter { !($0.key.hasPrefix(prefix) && $0.value == id) }
          }
          links[item.id] = id
          results.append(.init(item: item, status: .imported, localID: id, notes: notes))
        } catch {
          results.append(.init(item: item, status: .failed, localID: nil, notes: [error.localizedDescription]))
        }
      }
      // Previous partial imports can now pick up their dependencies too.
      return results.map { outcome in
        guard outcome.status != .failed, let id = outcome.localID else { return outcome }
        guard links[outcome.item.id] == id else {
          return .init(item: outcome.item, status: outcome.status, localID: nil,
                       notes: outcome.notes + ["此条目的本机副本已在本批中替换。"])
        }
        do {
          let notes = try finishMigrationLinks(
            collection: outcome.item.collection, id: id, source: preview.source, links: links)
          return .init(item: outcome.item, status: outcome.status, localID: id, notes: outcome.notes + notes)
        } catch {
          return .init(item: outcome.item, status: outcome.status, localID: id,
                       notes: outcome.notes + ["无法更新关联：\(error.localizedDescription)"])
        }
      }
    }
  }

  private func finishMigrationLinks(
    collection: CollectionKind, id: String, source: URL, links: [String: String]
  ) throws -> [String] {
    let file = try checked(root.appendingPathComponent(collection.folder).appendingPathComponent(id)
      .appendingPathComponent("meta.json"))
    let bytes = try Data(contentsOf: file)
    let original = try JSONDecoder().decode(Metadata.self, from: bytes)
    guard original.migrationOrigin?.root == source.path,
      var pending = original.migrationPending, !pending.isEmpty,
      var fields = try JSONSerialization.jsonObject(with: bytes) as? [String: Any]
    else { return [] }
    var notes: [String] = []
    for relation in MigrationRelation.allCases {
      let field = relation.rawValue
      guard let sourceID = pending[field] else { continue }
      if let localID = links[relation.collection.rawValue + "/" + sourceID] {
        fields[field] = localID
        pending.removeValue(forKey: field)
      } else {
        notes.append(relation.missing(sourceID))
      }
    }
    if pending != original.migrationPending {
      fields["migrationPending"] = pending
      try JSONSerialization.data(withJSONObject: fields, options: [.prettyPrinted, .sortedKeys])
        .write(to: file, options: .atomic)
    }
    return notes
  }

  private func scanMigration(_ source: URL) throws -> MigrationPreview {
    let fm = FileManager.default
    guard try source.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
      throw LibraryIssue("请选择旧资产库的根目录。")
    }
    var warnings: [String] = []
    var items: [MigrationItem] = []
    var foundCollection = false
    for kind in Self.migrationOrder {
      let folder = source.appendingPathComponent(kind.folder)
      guard fm.fileExists(atPath: folder.path) else { continue }
      guard folder.resolvingSymlinksInPath().path == folder.path else {
        warnings.append("已跳过含符号链接的目录：\(kind.folder)")
        continue
      }
      foundCollection = true
      let local = try list(kind)
      let children = try fm.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: .skipsHiddenFiles)
      for child in children.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
        let values = try child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isDirectory == true || values.isSymbolicLink == true else { continue }
        let id = child.lastPathComponent
        do {
          let input = try migrationInput(source, kind: kind, id: id)
          let history = local.filter { $0.meta.migrationOrigin?.root == source.path && $0.meta.migrationOrigin?.id == id }
          let prior = history.first { $0.meta.migrationOrigin?.digest == input.digest }
          let incoming = input.metadata.name
          let conflicts = (kind == .templates && id == "prd-standard"
            ? local.filter { $0.id == "prd" || $0.id == id || $0.meta.name == incoming }
            : local.filter { $0.id == id || $0.meta.name.caseInsensitiveCompare(incoming) == .orderedSame })
          let matches = history.isEmpty ? conflicts : history
          // An unreadable target still blocks an ID match, but cannot be replaced without a preview.
          let sameID = try checked(root.appendingPathComponent(kind.folder).appendingPathComponent(id))
          let targetIDs = Array(Set(matches.map(\.id) + (fm.fileExists(atPath: sameID.path) ? [id] : []))).sorted()
          let status: MigrationItem.Status = prior != nil ? .imported : targetIDs.isEmpty ? .ready : .conflict(targetIDs)
          var targetDigest: String?
          if status != .imported, targetIDs.count == 1, let target = matches.first,
            let files = try? migrationFiles(at: self.folder(target))
          {
            targetDigest = migrationDigest(files)
          }
          items.append(.init(collection: kind, sourceID: id, name: incoming, status: status, digest: input.digest,
                             previous: prior?.id, targetDigest: targetDigest))
        } catch {
          items.append(.init(collection: kind, sourceID: id, name: id, status: .invalid(error.localizedDescription),
                             digest: nil, previous: nil, targetDigest: nil))
        }
      }
    }
    guard foundCollection else { throw LibraryIssue("此目录中没有可识别的旧资产库结构。") }
    return MigrationPreview(source: source, items: items, warnings: warnings)
  }

}

private func migrationInput(_ source: URL, kind: CollectionKind, id: String) throws -> MigrationInput {
  let directory = source.appendingPathComponent(kind.folder).appendingPathComponent(id)
  var files = try migrationFiles(at: directory)
  let digest = migrationDigest(files)
  let primary: String
  switch kind {
  case .styles: primary = "DESIGN.md"
  case .elements: primary = "ELEMENT.md"
  case .inspirations: primary = "REFERENCE.md"
  case .templates: primary = "template.md"
  case .prototypes: primary = files["published/index.html"] == nil ? "index.html" : "published/index.html"
  case .docs: primary = "doc.md"
  }
  guard let body = files[primary].flatMap({ String(data: $0, encoding: .utf8) }),
    !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  else { throw LibraryIssue("缺少可读的 \(primary)。") }
  var fields: [String: Any]
  if let meta = files["meta.json"] {
    guard let raw = try JSONSerialization.jsonObject(with: meta) as? [String: Any] else {
      throw LibraryIssue("meta.json 应为 JSON 对象。")
    }
    fields = raw
  } else if kind == .inspirations || kind == .elements {
    let lines = body.split(whereSeparator: \.isNewline).map(String.init)
    let heading = lines.first?.split(separator: "：", maxSplits: 1).last.map(String.init) ?? id
    let name = kind == .elements
      ? heading.replacingOccurrences(of: #"（(?:动效|组件|图标|配色|字体)）$"#, with: "", options: .regularExpression)
      : heading
    fields = ["name": name, "subtitle": lines.dropFirst().first ?? ""]
    let sourceLine = lines.first { $0.hasPrefix("网址：") || $0.hasPrefix("来源：") }
    if let address = sourceLine?.range(of: #"https?://[^\s）]+"#, options: .regularExpression),
      let sourceLine
    {
      fields["sourceURL"] = String(sourceLine[address])
    }
    if kind == .elements {
      let kinds = ["comp": "component", "motion": "motion", "icon": "icon", "palette": "palette", "font": "font"]
      fields["kind"] = id.split(separator: "-").first.flatMap { kinds[String($0)] }
    }
  } else {
    throw LibraryIssue("缺少 meta.json。")
  }
  if let slug = fields["slug"] as? String, slug != id {
    throw LibraryIssue("meta.json 的 slug 与目录名不同。")
  }
  fields["slug"] = id
  fields["name"] = fields["name"] ?? fields["title"]
  fields["subtitle"] = fields["subtitle"] ?? fields["summary"]
  let metadata = try JSONDecoder().decode(
    Metadata.self, from: JSONSerialization.data(withJSONObject: fields))
  guard !metadata.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
    throw LibraryIssue("资产名称为空。")
  }
  if kind == .prototypes {
    try normalizeMigrationPages(&files, fields: fields, name: metadata.name)
  }
  return MigrationInput(metadata: metadata, fields: fields, files: files, digest: digest)
}

private func normalizeMigrationPages(
  _ files: inout [String: Data], fields: [String: Any], name: String
) throws {
  func page(_ file: String) -> Data? { files["published/" + file] ?? files[file] }
  let nestedManifest = files["published/pages.json"]
  let manifest = try nestedManifest ?? files["pages.json"]
    ?? fields["pages"].map { try JSONSerialization.data(withJSONObject: $0) }
  let pages: [PrototypePage]
  if let manifest {
    pages = try JSONDecoder().decode([MigrationPage].self, from: manifest).map { incoming in
      let id = incoming.filename == "index.html" ? "home" : incoming.id
      let converted = PrototypePage(id: id, title: incoming.title, requirement: incoming.requirement)
      guard incoming.filename == nil || converted.filename == incoming.filename else {
        throw LibraryIssue("页面 \(incoming.title) 的文件名与标识不一致。")
      }
      return converted
    }
  } else {
    let names = Set(files.keys.compactMap { name -> String? in
      let base = name.hasPrefix("published/") ? String(name.dropFirst("published/".count)) : name
      return base != "index.html" && PrototypePage.isFilename(base) ? base : nil
    })
    pages = [PrototypePage(id: "home", title: name, requirement: fields["requirement"] as? String)]
      + names.sorted().map { filename in
        let id = String(filename.dropFirst("page-".count).dropLast(".html".count))
        return PrototypePage(id: id, title: id, requirement: nil)
      }
  }
  guard pages.first?.id == "home", Set(pages.map(\.id)).count == pages.count,
    pages.allSatisfy({ !$0.title.isEmpty && PrototypePage.isFilename($0.filename) })
  else { throw LibraryIssue("旧原型的页面清单无效。") }
  for entry in pages {
    let name = entry.filename
    guard let bytes = page(name), let html = String(data: bytes, encoding: .utf8),
      !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { throw LibraryIssue("旧原型缺少可读页面：\(name)") }
    if let flat = files.removeValue(forKey: name), flat != bytes {
      throw LibraryIssue("根目录和 published 中的 \(name) 内容不同。")
    }
    files["published/" + name] = bytes
    if files["draft/" + name] == nil { files["draft/" + name] = bytes }
  }
  let published = try JSONEncoder().encode(pages)
  files["published/pages.json"] = published
  if files["draft/pages.json"] == nil { files["draft/pages.json"] = published }
}

private func migrationFiles(at directory: URL) throws -> [String: Data] {
  let fm = FileManager.default
  guard directory.standardizedFileURL.resolvingSymlinksInPath().path == directory.path else {
    throw LibraryIssue("资产目录包含符号链接。")
  }
  var files: [String: Data] = [:]
  func collect(_ folder: URL, prefix: String) throws {
    let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
    for entry in try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles) {
      let path = prefix + entry.lastPathComponent
      let values = try entry.resourceValues(forKeys: keys)
      if values.isSymbolicLink == true {
        let link = try fm.destinationOfSymbolicLink(atPath: entry.path)
        let target = directory.appendingPathComponent(link)
        // Only the known local aliases emitted by DesignSpec may be reconstructed.
        guard prefix.isEmpty, PrototypePage.isFilename(path), link == "published/" + path,
          target.resolvingSymlinksInPath().path == target.path,
          try target.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
        else { throw LibraryIssue("资产包含不支持的符号链接：\(path)") }
      } else if values.isDirectory == true {
        try collect(entry, prefix: path + "/")
      } else if values.isRegularFile == true {
        files[path] = try Data(contentsOf: entry, options: .mappedIfSafe)
      } else {
        throw LibraryIssue("资产包含不支持的文件：\(path)")
      }
    }
  }
  try collect(directory, prefix: "")
  return files
}

private func migrationDigest(_ files: [String: Data]) -> String {
  var hash = SHA256()
  for path in files.keys.sorted() {
    hash.update(data: Data(path.utf8))
    hash.update(data: Data([0]))
    hash.update(data: Data(SHA256.hash(data: files[path]!)))
  }
  return hash.finalize().map { String(format: "%02x", $0) }.joined()
}
