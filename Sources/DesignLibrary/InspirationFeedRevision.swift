import Foundation

package struct InspirationFeedRevision: Equatable, Sendable {
  fileprivate struct Entry: Equatable {
    let modified: Date
    let inode: UInt64

    init?(at url: URL) throws {
      do {
        let values = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let date = values[.modificationDate] as? Date,
          let number = values[.systemFileNumber] as? NSNumber
        else { throw LibraryIssue("无法读取灵感作品清单或媒体目录的更新时间。") }
        modified = date
        inode = number.uint64Value
      } catch let error as NSError
        where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError
      {
        return nil
      }
    }
  }

  fileprivate let manifest: Entry?
  fileprivate let media: Entry?
}

extension Library {
  package func inspirationFeedRevision() throws -> InspirationFeedRevision {
    let folder = root.appendingPathComponent("inspiration-feed")
    return try InspirationFeedRevision(
      manifest: .init(at: checked(folder.appendingPathComponent("feed.json"))),
      media: .init(at: checked(folder.appendingPathComponent("media-cache"))))
  }
}
