import Foundation
import ImageIO
import Testing

@testable import DesignLibrary

struct InspirationFeedTests {
  private let png = Data(
    base64Encoded:
      "iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAIAAACQkWg2AAAAFklEQVR4nGNQqfMnCTGMahjVMHw1AAD1oPEBvP3S8AAAAABJRU5ErkJggg=="
  )!

  @Test func localManifestKeepsOrderAndUsesCachedPreviews() throws {
    let library = try Library(
      root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    defer { try? FileManager.default.removeItem(at: library.root) }
    let folder = library.root.appendingPathComponent("inspiration-feed")
    let cache = folder.appendingPathComponent("media-cache")
    try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
    let poster = cache.appendingPathComponent("example.jpg")
    try png.write(to: poster)
    try FileManager.default.createSymbolicLink(
      at: cache.appendingPathComponent("avatar.jpg"), withDestinationURL: poster)
    let rows = """
      {"version":1,"mediaBaseUrl":"https://media.example.org","items":[
        {"id":"first","title":"Navigation","category":"Product","creatorName":"@tang",
         "sourceUrl":"https://example.org/first","aspectW":960,"aspectH":540,
         "posterUrl":"/media/example.jpg","creatorAvatar":"/media/avatar.jpg",
         "isVideo":true,"videoUrl":"/media/example.mp4"},
        {"id":"second","title":"Motion Study","category":"Motion","creatorName":"@tang",
         "sourceUrl":"https://example.org/second","aspectW":300,"aspectH":600,
         "posterUrl":"file:///tmp/private.png","creatorAvatar":"/media/../private.jpg"}
      ]}
      """
    try rows.write(
      to: folder.appendingPathComponent("feed.json"), atomically: true, encoding: .utf8)

    let feed = try library.inspirationFeed()
    #expect(feed.items.map(\.id) == ["first", "second"])
    #expect(feed.filtered(query: " TANG ", category: "动效").map(\.id) == ["second"])
    #expect(feed.filtered(query: "nav", category: "Product").map(\.id) == ["first"])
    #expect(feed.filtered(query: "平面").isEmpty)
    let first = try #require(feed.items.first)
    let preview = try #require(first.posterURL)
    #expect(preview.isFileURL)
    #expect(preview.resolvingSymlinksInPath() == poster.resolvingSymlinksInPath())
    #expect(first.videoURL?.absoluteString == "https://media.example.org/media/example.mp4")
    #expect(first.avatarURL?.absoluteString == "https://media.example.org/media/avatar.jpg")
    #expect(first.aspectRatio == 960.0 / 540.0)
    let second = try #require(feed.items.last)
    #expect(second.posterURL == nil)
    #expect(second.avatarURL == nil)
  }

  @Test func rejectsManifestSymlinkBeforeReadingIt() throws {
    let library = try Library(
      root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    defer { try? FileManager.default.removeItem(at: library.root) }
    let folder = library.root.appendingPathComponent("inspiration-feed")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(
      at: folder.appendingPathComponent("feed.json"),
      withDestinationURL: folder.appendingPathComponent("missing.json"))
    #expect(throws: LibraryIssue.self) { try library.inspirationFeed() }
  }

  @Test func bootstrapKeepsTheFirstValidManifestAndReadsItOffline() async throws {
    let library = try Library(
      root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    defer { try? FileManager.default.removeItem(at: library.root) }
    let file = library.root.appendingPathComponent("inspiration-feed/feed.json")

    let invalid = Data(#"{"version":1,"items":[]}"#.utf8)
    #expect(throws: LibraryIssue.self) { try library.installInspirationFeedIfMissing(invalid) }
    #expect(!FileManager.default.fileExists(atPath: file.path))
    let valid = Data(
      """
      {"version":1,"items":[{"id":"work","title":"Light","category":"3D","creatorName":"Jane",
      "sourceUrl":"https://example.org/light","aspectW":400,"aspectH":300}]}
      """.utf8)
    let installed = try library.installInspirationFeedIfMissing(valid)
    #expect(!installed.isStarter)
    #expect(installed.items.map(\.id) == ["work"])
    #expect(try library.installInspirationFeedIfMissing(invalid).items == installed.items)
    #expect(try await library.bootstrapInspirationFeed().items == installed.items)
    #expect(try Data(contentsOf: file) == valid)
  }

  @Test func downloadedPostersAndAvatarsReopenOfflineWithoutFilenameCollisions() throws {
    let library = try Library(
      root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    defer { try? FileManager.default.removeItem(at: library.root) }
    let manifest = Data(
      """
      {"version":1,"mediaBaseUrl":"https://media.example.org","items":[
        {"id":"work","title":"Brand","category":"Branding","creatorName":"@j",
        "sourceUrl":"https://example.org/brand","aspectW":400,"aspectH":300,
        "posterUrl":"/media/cover.png","creatorAvatar":"https://avatars.example.org/cover.png"}]}
      """.utf8)
    let work = try #require(try library.installInspirationFeedIfMissing(manifest).items.first)
    let poster = try #require(work.posterURL)
    let avatar = try #require(work.avatarURL)
    #expect(try library.cachedInspirationImageURL(for: poster) == nil)
    #expect(throws: LibraryIssue.self) {
      try library.cacheInspirationImage(Data("服务器错误".utf8), for: poster)
    }
    #expect(try library.cachedInspirationImageURL(for: poster) == nil)

    try library.cacheInspirationImage(png, for: poster)
    try library.cacheInspirationImage(png, for: avatar)
    let reopened = try Library(root: library.root)
    let cached = try #require(try reopened.inspirationFeed().items.first)
    let cachedPoster = try #require(cached.posterURL)
    let cachedAvatar = try #require(cached.avatarURL)
    #expect(cachedPoster.isFileURL && cachedAvatar.isFileURL)
    #expect(cachedPoster != cachedAvatar)
    #expect(try Data(contentsOf: cachedPoster) == png)
    #expect(try Data(contentsOf: cachedAvatar) == png)
    let saved = try #require(try reopened.cachedInspirationImageURL(for: avatar))
    #expect(saved.resolvingSymlinksInPath() == cachedAvatar.resolvingSymlinksInPath())
  }

  @Test func corruptionInMigratedAndDownloadedPreviewsCanBeRepaired() throws {
    let library = try Library(
      root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    defer { try? FileManager.default.removeItem(at: library.root) }
    let manifest = Data(
      """
      {"version":1,"mediaBaseUrl":"https://media.example.org","items":[
        {"id":"work","title":"Motion","category":"Motion","creatorName":"@j",
         "sourceUrl":"https://example.org/work","aspectW":400,"aspectH":300,
         "posterUrl":"/media/first.png","creatorAvatar":"https://avatars.example.org/portrait.png"}]}
      """.utf8)
    let uncached = try #require(try library.installInspirationFeedIfMissing(manifest).items.first)
    let remotePoster = try #require(uncached.remotePosterURL)
    let remoteAvatar = try #require(uncached.remoteAvatarURL)
    try library.cacheInspirationImage(png, for: remoteAvatar)
    let hashed = try #require(try library.cachedInspirationImageURL(for: remoteAvatar))
    let migrated = hashed.deletingLastPathComponent().appendingPathComponent("first.png")
    let damaged = Data("broken image".utf8)
    for file in [migrated, hashed] { try damaged.write(to: file) }

    let cached = try #require(try library.inspirationFeed().items.first)
    #expect(cached.remotePosterURL == remotePoster && cached.remoteAvatarURL == remoteAvatar)
    let poster = try #require(cached.posterURL)
    let avatar = try #require(cached.avatarURL)
    for (file, remote) in [(poster, remotePoster), (avatar, remoteAvatar)] {
      let unreadable = CGImageSourceCreateWithURL(file as CFURL, nil)
      #expect(unreadable.flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) } == nil)
      #expect(throws: LibraryIssue.self) {
        try library.cacheInspirationImage(damaged, for: remote, replacingCorruptFile: file)
      }
      #expect(try Data(contentsOf: file) == damaged)
      try library.cacheInspirationImage(png, for: remote, replacingCorruptFile: file)
      #expect(try Data(contentsOf: file) == png)
    }

    let repaired = try #require(try Library(root: library.root).inspirationFeed().items.first)
    for file in [repaired.posterURL, repaired.avatarURL] {
      let local = try #require(file)
      #expect(local.isFileURL)
      let source = try #require(CGImageSourceCreateWithURL(local as CFURL, nil))
      #expect(CGImageSourceCreateImageAtIndex(source, 0, nil)?.width == 16)
    }
  }
}
