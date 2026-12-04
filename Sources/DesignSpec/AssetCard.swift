import DesignLibrary
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

struct CoverFile: Equatable {
  let name: String
  let url: URL
  let modified: Date
  let bytes: Int

  init?(library: Library, asset: Asset) {
    let candidates: [String]
    switch asset.collection {
    case .styles:
      let images = (asset.meta.references ?? []).filter {
        UTType(filenameExtension: URL(fileURLWithPath: $0).pathExtension)?.conforms(to: .image)
          == true
      }
      if asset.meta.style != nil {
        candidates = ["preview.html"] + images + ["DESIGN.md"]
      } else {
        candidates = images + ["preview.html", "DESIGN.md"]
      }
    case .elements: candidates = ["preview.html", "ELEMENT.md"]
    case .inspirations: candidates = ["REFERENCE.md"]
    case .prototypes: candidates = ["index.html"]
    case .docs: candidates = ["doc.md"]
    case .templates: candidates = ["template.md"]
    }
    for name in candidates {
      guard let url = try? library.file(asset, name),
        let values = try? url.resourceValues(forKeys: [
          .isRegularFileKey, .contentModificationDateKey, .fileSizeKey,
        ]),
        values.isRegularFile == true, let modified = values.contentModificationDate
      else { continue }
      self.name = name
      self.url = url
      self.modified = modified
      self.bytes = values.fileSize ?? 0
      return
    }
    return nil
  }

  var cacheKey: NSString {
    "\(url.path)|\(modified.timeIntervalSinceReferenceDate)|\(bytes)" as NSString
  }

  enum Content {
    case image(CGImage)
    case html(String)
    case note(String, String)
    case unavailable
  }

  func read(from library: Library, asset: Asset) -> Content {
    guard let url = try? library.requiredFile(asset, name) else { return .unavailable }
    switch url.pathExtension.lowercased() {
    case "html":
      guard let html = try? String(contentsOf: url, encoding: .utf8) else { return .unavailable }
      return .html(html)
    case "md":
      guard var text = try? String(contentsOf: url, encoding: .utf8) else { return .unavailable }
      if text.hasPrefix("---\n"),
        let end = text.range(
          of: "\n---\n", range: text.index(text.startIndex, offsetBy: 3)..<text.endIndex)
      {
        text.removeSubrange(text.startIndex..<end.upperBound)
      }
      let lines = text.split(whereSeparator: \.isNewline).map {
        $0.trimmingCharacters(in: .whitespaces)
      }
      let first = lines.first ?? ""
      return .note(
        first.trimmingCharacters(in: CharacterSet(charactersIn: "# ")),
        lines.dropFirst().filter { !$0.hasPrefix("![") }.prefix(4).joined(separator: "  "))
    default:
      guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
        let image = CGImageSourceCreateThumbnailAtIndex(
          source, 0,
          [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 960,
          ] as CFDictionary)
      else { return .unavailable }
      return .image(image)
    }
  }
}

struct AssetCard: View {
  let library: Library
  let asset: Asset
  let file: CoverFile?
  var showsCaption = true
  @State private var hovered = false
  @State private var liveHTML: String?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var bitmap: NSImage?
  @State private var content: CoverFile.Content = .unavailable
  @Environment(\.colorScheme) private var scheme
  private static let snapshots: NSCache<NSString, NSImage> = {
    let cache = NSCache<NSString, NSImage>()
    cache.totalCostLimit = 48 * 1024 * 1024
    cache.countLimit = 100
    return cache
  }()

  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      Rectangle().fill(.clear).aspectRatio(1.64, contentMode: .fit)
        .overlay {
          GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
              Color(nsColor: .textBackgroundColor)
              if let liveHTML {
                htmlCover(liveHTML, size: geometry.size, onSnapshot: nil)
              } else if let bitmap {
                Image(nsImage: bitmap).resizable().aspectRatio(contentMode: .fill)
                  .frame(
                    width: geometry.size.width, height: geometry.size.height,
                    alignment: showsCaption ? .topLeading : .center
                  )
              } else {
                switch content {
                case .html(let html):
                  htmlCover(html, size: geometry.size) { image in
                    guard let file else { return }
                    store(image, for: file)
                  }
                case .note(let title, let excerpt): note(title, excerpt)
                default:
                  let pending =
                    asset.collection == .prototypes
                    ? ((asset.meta.missingResources ?? []).isEmpty ? "等待生成原型" : "待补资源")
                    : asset.collection == .docs ? "等待写入文档" : "暂无预览"
                  note(pending, asset.meta.requirement ?? "")
                }
              }
            }
          }.clipped().accessibilityHidden(true)
        }
        .clipShape(.rect(cornerRadius: 10))
        .overlay {
          RoundedRectangle(cornerRadius: 10).strokeBorder(.primary.opacity(hovered ? 0.32 : 0.12))
        }
      if showsCaption {
        HStack(alignment: .top, spacing: 8) {
          Image(systemName: asset.collection.symbol).font(.system(size: 13, weight: .medium))
            .frame(width: 23, height: 23)
            .background(.primary.opacity(0.055), in: .rect(cornerRadius: 6))
          VStack(alignment: .leading, spacing: 4) {
            Text(asset.meta.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            if let subtitle = asset.meta.subtitle ?? asset.meta.requirement ?? asset.meta.sourceURL {
              Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
          }.frame(maxWidth: .infinity, alignment: .leading)
        }
      }
    }
    .contentShape(.rect).onHover { hovered = $0 }
    .task(id: hovered && !reduceMotion && asset.collection == .elements && asset.meta.kind == "motion" ? file : nil) {
      liveHTML = nil
      guard hovered, !reduceMotion, asset.collection == .elements, asset.meta.kind == "motion",
        let file, file.name == "preview.html" else { return }
      let result = await Task.detached(priority: .userInitiated) {
        file.read(from: library, asset: asset)
      }.value
      if !Task.isCancelled, case .html(let html) = result {
        liveHTML = html.replacingOccurrences(of: "data-gallery=\"still\"", with: "data-gallery=\"playing\"")
      }
    }
    .task(id: file) {
      bitmap = nil
      content = .unavailable
      guard let file else { return }
      if let cached = Self.snapshots.object(forKey: file.cacheKey) {
        bitmap = cached
        return
      }
      let result = await Task.detached(priority: .utility) {
        file.read(from: library, asset: asset)
      }.value
      guard !Task.isCancelled else { return }
      if case .image(let cg) = result {
        store(NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)), for: file)
      } else {
        content = result
      }
    }
  }

  private func htmlCover(_ html: String, size: CGSize, onSnapshot: ((NSImage) -> Void)?) -> some View {
    let width: CGFloat = asset.collection == .elements ? 370 : 680
    let scale = size.width / width
    return OfflinePreview(html: html, onSnapshot: onSnapshot)
      .id(file?.cacheKey)
      .frame(width: width, height: size.height / max(scale, 0.01))
      .scaleEffect(scale, anchor: .topLeading)
      .frame(width: size.width, height: size.height, alignment: .topLeading)
      .allowsHitTesting(false)
  }

  private func store(_ image: NSImage, for file: CoverFile) {
    Self.snapshots.setObject(
      image, forKey: file.cacheKey,
      cost: image.representations.reduce(0) { $0 + $1.pixelsWide * $1.pixelsHigh * 4 })
    bitmap = image
    content = .unavailable
  }

  private func note(_ title: String, _ excerpt: String) -> some View {
    VStack(alignment: .leading, spacing: 9) {
      if let url = asset.meta.sourceURL, let host = URL(string: url)?.host {
        Text(host).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)
      }
      Text(title).font(.system(size: 18, weight: .semibold, design: .serif)).lineLimit(2)
      Divider()
      Text(excerpt).font(.system(size: 12)).lineSpacing(3).foregroundStyle(.secondary).lineLimit(3)
    }.padding(17).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(
        scheme == .light ? Color(red: 0.973, green: 0.963, blue: 0.933) : Color(white: 0.15))
  }
}
