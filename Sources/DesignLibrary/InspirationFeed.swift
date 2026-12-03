import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

public struct InspirationWork: Identifiable, Hashable, Sendable {
  public let id: String
  public let title: String
  public let category: String
  public let creatorName: String
  public let sourceURL: URL
  public let aspectRatio: Double
  public let posterURL: URL?
  public let remotePosterURL: URL?
  public let videoURL: URL?
  public let avatarURL: URL?
  public let remoteAvatarURL: URL?
}

public struct InspirationFeed: Sendable {
  public let items: [InspirationWork]
  public let isStarter: Bool

  fileprivate static let categoryNames = [
    ("Motion", "动效"), ("Web", "网页"), ("Product", "产品"), ("Branding", "品牌"),
    ("3D", "3D"), ("Illustration", "插画"), ("Print", "平面"),
  ]
  public static let categories = categoryNames.map { $0.1 }

  public func filtered(query: String = "", category: String = "") -> [InspirationWork] {
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let label =
      Self.categoryNames.first { $0.0.caseInsensitiveCompare(category) == .orderedSame }?.1
      ?? category
    return items.filter { work in
      (label.isEmpty || label == "全部" || work.category == label)
        && (term.isEmpty || work.title.localizedStandardContains(term)
          || work.creatorName.localizedStandardContains(term)
          || work.category.localizedStandardContains(term)
          || work.id.localizedStandardContains(term))
    }
  }
}

private struct FeedManifest: Decodable {
  struct Item: Decodable {
    let id, title, category, creatorName, sourceUrl: String
    let aspectW, aspectH: Int
    let isVideo: Bool?
    let posterUrl, videoUrl, creatorAvatar: String?
  }

  let version: Int
  let mediaBaseUrl: String?
  let items: [Item]
}

private func webURL(_ value: String?, allowHTTP: Bool = false) -> URL? {
  guard let value, let parts = URLComponents(string: value), let host = parts.host, !host.isEmpty,
    parts.scheme == "https" || (allowHTTP && parts.scheme == "http"),
    parts.user == nil, parts.password == nil
  else { return nil }
  return parts.url
}

private func imageCacheName(for url: URL) -> String {
  let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
  let key = Data(digest).base64EncodedString()
    .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "+", with: "-")
  return "image-" + key
}

extension Library {
  public func inspirationFeed() throws -> InspirationFeed {
    let userFolder = root.appendingPathComponent("inspiration-feed")
    let userManifest = try checked(userFolder.appendingPathComponent("feed.json"))
    let isStarter = !FileManager.default.fileExists(atPath: userManifest.path)
    let folder = isStarter ? seedRoot.appendingPathComponent("inspiration-feed") : userFolder
    let data = try Data(contentsOf: folder.appendingPathComponent("feed.json"))
    return try decodeInspirationFeed(data, folder: folder, isStarter: isStarter)
  }

  public func bootstrapInspirationFeed() async throws -> InspirationFeed {
    let manifest = try checked(root.appendingPathComponent("inspiration-feed/feed.json"))
    if FileManager.default.fileExists(atPath: manifest.path) { return try inspirationFeed() }

    let source = URL(string: "https://pub-325bddd3e16a47439141ff316ce3df95.r2.dev/feed.json")!
    let request = URLRequest(url: source, timeoutInterval: 8)
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let response = response as? HTTPURLResponse,
      response.url?.scheme == "https", (200..<300).contains(response.statusCode)
    else { throw LibraryIssue("暂时无法获取在线灵感作品。") }
    try Task.checkCancellation()
    return try installInspirationFeedIfMissing(data)
  }

  func installInspirationFeedIfMissing(_ data: Data) throws -> InspirationFeed {
    try locked {
      let fm = FileManager.default
      let file = try checked(root.appendingPathComponent("inspiration-feed/feed.json"))
      if fm.fileExists(atPath: file.path) { return try inspirationFeed() }
      let folder = file.deletingLastPathComponent()
      let feed = try decodeInspirationFeed(data, folder: folder, isStarter: false)
      guard !feed.items.isEmpty else { throw LibraryIssue("在线灵感作品清单为空。") }
      try fm.createDirectory(at: folder, withIntermediateDirectories: true)
      try data.write(to: file, options: .atomic)
      return feed
    }
  }

  private func imageCacheFile(for remoteURL: URL) throws -> URL {
    guard webURL(remoteURL.absoluteString) != nil else { throw LibraryIssue("图片来源需要 HTTPS 网址。") }
    let folder = root.appendingPathComponent("inspiration-feed/media-cache")
    return try checked(folder.appendingPathComponent(imageCacheName(for: remoteURL)))
  }

  public func cachedInspirationImageURL(for remoteURL: URL) throws -> URL? {
    let file = try imageCacheFile(for: remoteURL)
    let metadata = try? file.resourceValues(forKeys: [.isRegularFileKey])
    return metadata?.isRegularFile == true ? file : nil
  }

  public func cacheInspirationImage(
    _ data: Data, for remoteURL: URL, replacingCorruptFile: URL? = nil
  ) throws {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let typeID = CGImageSourceGetType(source), let type = UTType(typeID as String),
      type.conforms(to: .image), CGImageSourceGetStatus(source) == .statusComplete,
      CGImageSourceCopyPropertiesAtIndex(source, 0, nil) != nil
    else { throw LibraryIssue("灵感预览数据无法识别为完整图片。") }
    try locked {
      var file = try imageCacheFile(for: remoteURL)
      let fm = FileManager.default
      if let damaged = replacingCorruptFile, damaged.isFileURL, !damaged.lastPathComponent.isEmpty,
        !damaged.lastPathComponent.hasPrefix("."),
        damaged.lastPathComponent == remoteURL.lastPathComponent
      {
        let migrated = try checked(
          file.deletingLastPathComponent().appendingPathComponent(damaged.lastPathComponent))
        if damaged.resolvingSymlinksInPath() == migrated.resolvingSymlinksInPath() {
          file = migrated
        }
      }
      if replacingCorruptFile == nil, fm.fileExists(atPath: file.path) { return }
      try fm.createDirectory(
        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try data.write(to: file, options: .atomic)
    }
  }

  private func cachedMedia(in folder: URL) throws -> [String: URL] {
    let fm = FileManager.default
    guard fm.fileExists(atPath: folder.path) else { return [:] }
    let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]
    let files = try fm.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)
    var media = [String: URL]()
    for url in files {
      let values = try? url.resourceValues(forKeys: keys)
      if values?.isRegularFile == true, values?.isSymbolicLink != true {
        media[url.lastPathComponent] = url
      }
    }
    return media
  }

  private func decodeInspirationFeed(_ data: Data, folder: URL, isStarter: Bool) throws
    -> InspirationFeed
  {
    let manifest = try JSONDecoder().decode(FeedManifest.self, from: data)
    guard manifest.version == 1 else { throw LibraryIssue("无法读取此版本的灵感作品清单。") }

    let cacheFolder = folder.appendingPathComponent("media-cache")
    let localCacheFolder = try checked(root.appendingPathComponent("inspiration-feed/media-cache"))
    let localMedia = try cachedMedia(in: localCacheFolder)
    let mediaFiles = isStarter ? try cachedMedia(in: cacheFolder) : localMedia
    let mediaBase = webURL(manifest.mediaBaseUrl)
    func mediaURLs(_ value: String?, image: Bool = true) -> (preferred: URL?, remote: URL?) {
      guard let value else { return (nil, nil) }
      let remote: URL?
      var bundledOrMigrated: URL?
      if value.hasPrefix("/media/") {
        let name = String(value.dropFirst("/media/".count))
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        guard !name.isEmpty, !name.hasPrefix("."), name.unicodeScalars.allSatisfy(allowed.contains)
        else { return (nil, nil) }
        bundledOrMigrated = mediaFiles[name]
        remote = mediaBase?.appendingPathComponent("media").appendingPathComponent(name)
      } else {
        remote = webURL(value)
      }
      let cached = image ? remote.flatMap { localMedia[imageCacheName(for: $0)] } : nil
      return (cached ?? bundledOrMigrated ?? remote, remote)
    }

    var ids = Set<String>()
    let works = try manifest.items.map { item in
      guard !item.id.isEmpty, ids.insert(item.id).inserted, !item.title.isEmpty,
        !item.category.isEmpty,
        let source = webURL(item.sourceUrl, allowHTTP: true), item.aspectW > 0, item.aspectH > 0
      else { throw LibraryIssue("灵感作品条目无效：\(item.id)") }
      let category =
        InspirationFeed.categoryNames.first { $0.0 == item.category }?.1 ?? item.category
      let poster = mediaURLs(item.posterUrl)
      let avatar = mediaURLs(item.creatorAvatar)
      return InspirationWork(
        id: item.id, title: item.title, category: category, creatorName: item.creatorName,
        sourceURL: source,
        aspectRatio: Double(item.aspectW) / Double(item.aspectH),
        posterURL: poster.preferred, remotePosterURL: poster.remote,
        videoURL: item.isVideo == false ? nil : mediaURLs(item.videoUrl, image: false).preferred,
        avatarURL: avatar.preferred, remoteAvatarURL: avatar.remote)
    }
    return InspirationFeed(items: works, isStarter: isStarter)
  }
}
