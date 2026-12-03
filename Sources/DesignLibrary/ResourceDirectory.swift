import Foundation

public enum ResourceDirectoryKind: String, Sendable {
  case skills, tools
}

public struct DirectoryEntry: Identifiable, Decodable, Equatable, Sendable {
  public let id: String
  public let name: String
  public let category: String
  public let author: String?
  public let summary: String
  public let url: URL
  public let usage: String?
  public let instructionsURL: URL?
  public let starsSnapshot: String?

  public var agentReference: String {
    var lines = ["\(name) · \(category)", summary]
    if let author { lines.append("作者：" + author) }
    if let usage { lines.append("使用建议：" + usage) }
    if let instructionsURL { lines.append("上游使用说明：" + instructionsURL.absoluteString) }
    lines.append("来源：" + url.absoluteString)
    return lines.joined(separator: "\n")
  }

  public func matches(query: String, category: String?) -> Bool {
    guard category == nil || category == "" || self.category == category else { return false }
    let words = query.split(whereSeparator: \.isWhitespace)
    if words.isEmpty { return true }
    let searchable = [
      name, id, author ?? "", self.category, summary, usage ?? "", url.absoluteString,
    ]
    .joined(separator: " ")
    return words.allSatisfy { searchable.localizedCaseInsensitiveContains(String($0)) }
  }
}

extension Library {
  public var toolIconsFolder: URL { seedRoot.appendingPathComponent("tool-icons") }

  public func resourceDirectory(
    _ kind: ResourceDirectoryKind, query: String = "", category: String? = nil
  ) throws -> [DirectoryEntry] {
    let relative = "library/catalog/" + kind.rawValue + ".json"
    let file = try checked(root.appendingPathComponent(relative))
    let entries: [DirectoryEntry]
    do {
      entries = try JSONDecoder().decode([DirectoryEntry].self, from: Data(contentsOf: file))
    } catch { throw LibraryIssue("无法读取 \(file.path)：\(error.localizedDescription)") }
    var ids = Set<String>()
    for entry in entries {
      let urls = [entry.url, entry.instructionsURL].compactMap { $0 }
      let canOpen = urls.allSatisfy { url in
        url.scheme == "https" && url.host?.isEmpty == false && url.user == nil
          && url.password == nil
      }
      guard !entry.id.isEmpty, ids.insert(entry.id).inserted, !entry.name.isEmpty,
        !entry.summary.isEmpty, !entry.category.isEmpty,
        kind != .skills || (entry.usage?.isEmpty == false && entry.author?.isEmpty == false),
        canOpen
      else { throw LibraryIssue("目录条目不完整、标识重复或网址无效：\(entry.id)（\(file.path)）") }
    }
    return entries.filter { $0.matches(query: query, category: category) }
  }
}
