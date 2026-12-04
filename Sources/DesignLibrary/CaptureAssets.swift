import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public struct WebCapture: Codable, Sendable {
  public let url: String
  public let title: String
  public let html: String
  public let colors: [String]
  public let fonts: [String]
  public let missing: [String]
  public let screenshot: String
}

struct CaptureSource: Codable {
  let title: String
  let url: String?
  let colors: [String]
  let fonts: [String]
  let missing: [String]
}

extension Library {
  public func captureFolder(_ id: String) throws -> URL {
    guard UUID(uuidString: id) != nil else { throw LibraryIssue("采集 ID 无效。") }
    return try checked(root.appendingPathComponent("library/captures/" + id))
  }

  public func storeCapture(_ capture: WebCapture) throws -> String {
    guard let url = URLComponents(string: capture.url), ["http", "https"].contains(url.scheme),
      url.host != nil,
      url.user == nil, url.password == nil,
      !capture.title.isEmpty, capture.html.utf8.count <= 14_000_000, !capture.html.isEmpty,
      capture.screenshot.hasPrefix("data:image/png;base64,"),
      let image = Data(base64Encoded: String(capture.screenshot.dropFirst(22))),
      image.count <= 12_000_000,
      let source = CGImageSourceCreateWithData(image as CFData, nil),
      CGImageSourceGetType(source) as String? == UTType.png.identifier
    else { throw LibraryIssue("网页采集资料不完整，请重新采集同一页面。") }
    let id = UUID().uuidString.lowercased()
    let folder = try captureFolder(id)
    let parent = folder.deletingLastPathComponent()
    let fm = FileManager.default
    try fm.createDirectory(at: parent, withIntermediateDirectories: true)
    let stage = parent.appendingPathComponent(".new-" + id)
    try fm.createDirectory(at: stage, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: stage) }
    let metadata = CaptureSource(
      title: capture.title, url: capture.url, colors: capture.colors, fonts: capture.fonts,
      missing: capture.missing)
    try JSONEncoder().encode(metadata).write(to: stage.appendingPathComponent("capture.json"))
    try capture.html.write(
      to: stage.appendingPathComponent("snapshot.html"), atomically: true, encoding: .utf8)
    try image.write(to: stage.appendingPathComponent("screenshot.png"))
    try fm.moveItem(at: stage, to: folder)
    return id
  }

  public func importReference(
    capture: String?, localPath: String?, style: Bool, title: String?, extractedRules: String? = nil,
    referenceURL: URL? = nil
  )
    throws -> Asset
  {
    let fm = FileManager.default
    let source: CaptureSource
    var html: String?
    var image: Data?
    var imageType = UTType.png
    guard (capture == nil) != (localPath == nil) else {
      throw LibraryIssue("请选择一个采集 ID 或一个本地 HTML、图片文件。")
    }
    if let capture {
      let dir = try captureFolder(capture)
      source = try JSONDecoder().decode(
        CaptureSource.self,
        from: Data(contentsOf: checked(dir.appendingPathComponent("capture.json"))))
      html = try String(
        contentsOf: checked(dir.appendingPathComponent("snapshot.html")), encoding: .utf8)
      image = try Data(contentsOf: checked(dir.appendingPathComponent("screenshot.png")))
    } else if let localPath, localPath.hasPrefix("/") {
      let url = URL(fileURLWithPath: localPath)
      let attrs = try url.resourceValues(forKeys: [
        .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey,
      ])
      guard attrs.isRegularFile == true, attrs.isSymbolicLink != true,
        (attrs.fileSize ?? Int.max) <= 20_000_000
      else { throw LibraryIssue("请选择小于 20 MB 的普通 HTML 或图片文件。") }
      var colors: [String] = []
      var fonts: [String] = []
      var missing: [String] = []
      let bytes = try Data(contentsOf: url)
      if ["htm", "html"].contains(url.pathExtension.lowercased()),
        let text = String(data: bytes, encoding: .utf8)
      {
        html = text
        for match in text.matches(of: /#[a-fA-F0-9]{6}\b/) {
          let hex = String(match.output).uppercased()
          if !colors.contains(hex), colors.count < 8 { colors.append(hex) }
        }
        for match in text.matches(of: /(?i)font-family\s*:\s*([^;}<]+)/) {
          let font = String(match.1.prefix(160))
          if !fonts.contains(font), fonts.count < 6 { fonts.append(font) }
        }
        missing = externalReferences(in: text)
      } else if let src = CGImageSourceCreateWithData(bytes as CFData, nil),
        let identifier = CGImageSourceGetType(src) as String?,
        let type = UTType(identifier), type.conforms(to: .image),
        type.preferredFilenameExtension != nil
      {
        image = bytes
        imageType = type
        if let thumb = CGImageSourceCreateThumbnailAtIndex(
          src, 0,
          [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 64,
          ] as CFDictionary)
        {
          var rgba = [UInt8](repeating: 0, count: thumb.width * thumb.height * 4)
          if let ctx = CGContext(
            data: &rgba, width: thumb.width, height: thumb.height, bitsPerComponent: 8,
            bytesPerRow: thumb.width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
          {
            ctx.draw(thumb, in: CGRect(x: 0, y: 0, width: thumb.width, height: thumb.height))
            var counts: [String: Int] = [:]
            for i in stride(from: 0, to: rgba.count, by: 4) where rgba[i + 3] > 240 {
              let color = String(format: "#%02X%02X%02X", rgba[i], rgba[i + 1], rgba[i + 2])
              counts[color, default: 0] += 1
            }
            colors = counts.keys.sorted {
              counts[$0] == counts[$1] ? $0 < $1 : counts[$0]! > counts[$1]!
            }.prefix(8).map { $0 }
          }
        }
      } else {
        throw LibraryIssue("目前接受 UTF-8 HTML 或可解码的图片。")
      }
      source = CaptureSource(
        title: url.deletingPathExtension().lastPathComponent, url: referenceURL?.absoluteString, colors: colors,
        fonts: fonts, missing: missing)
    } else {
      throw LibraryIssue("请提供所选本地文件的绝对路径。")
    }
    let slug = UUID().uuidString.lowercased()
    var meta = Metadata(name: title ?? source.title, slug: slug)
    meta.platform = "web"
    meta.sourceURL = source.url
    meta.license = "用户选定的设计参考，按来源许可使用"
    let imageName = "reference." + (imageType.preferredFilenameExtension ?? "png")
    let htmlName = "reference.html"
    let subfolder = style ? "source" : "references"
    meta.references = [
      html == nil ? nil : subfolder + "/" + htmlName,
      image == nil ? nil : subfolder + "/" + imageName,
    ].compactMap { $0 }
    if style {
      meta.palette = source.colors.filter { $0.wholeMatch(of: /#[a-fA-F0-9]{6}/) != nil }
      meta.subtitle = "从选定页面或图片提取的风格参考"
    } else {
      meta.requirement = "依据所附参考完成离线原型，保留主要内容、布局并验证用户所需交互。"
      meta.missingResources =
        capture != nil
        ? Set(source.missing + externalReferences(in: html ?? "")).sorted() : source.missing
    }
    return try create(style ? .styles : .prototypes, meta) { dir in
      let refs = dir.appendingPathComponent(subfolder)
      try fm.createDirectory(at: refs, withIntermediateDirectories: false)
      if let image { try image.write(to: refs.appendingPathComponent(imageName)) }
      if let html {
        try html.write(to: refs.appendingPathComponent(htmlName), atomically: true, encoding: .utf8)
      }
      if style {
        let quote: (String) throws -> String = {
          String(decoding: try JSONEncoder().encode($0), as: UTF8.self)
        }
        let rules =
          try "---\nname: " + quote(meta.name) + "\nplatform: web\npalette: "
          + String(decoding: JSONEncoder().encode(meta.palette ?? []), as: UTF8.self)
          + "\n---\n\n# " + meta.name + "\n\n## 参考依据\n" + (source.url ?? "本地参考文件") + "\n\n## 色板\n"
          + (meta.palette ?? []).joined(separator: " · ") + "\n\n## 字体\n"
          + (source.fonts.isEmpty ? "请对照原始参考确认字体。" : source.fonts.joined(separator: "\n"))
          + "\n\n完整布局见 source/ 中的原始参考。\n"
        let design = extractedRules.map { rules + "\n## 布局与组件规范\n\n" + $0 + "\n" } ?? rules
        try design.write(
          to: dir.appendingPathComponent("DESIGN.md"), atomically: true, encoding: .utf8)
        let preview: String
        if let image, let mime = imageType.preferredMIMEType {
          preview =
            "<!doctype html><html><meta charset=utf-8><title>风格参考</title><body style='margin:0'><img style='max-width:100%' alt='风格参考' src='data:\(mime);base64,\(image.base64EncodedString())'></body></html>"
        } else {
          let swatches = (meta.palette ?? []).map {
            "<li style='border-left:24px solid " + $0 + ";padding:.4rem'>" + $0 + "</li>"
          }.joined()
          preview =
            "<!doctype html><html><meta charset=utf-8><title>风格参考</title><body style='font:16px system-ui'><h1>参考色板</h1><ul>"
            + swatches + "</ul></body></html>"
        }
        try preview.write(
          to: dir.appendingPathComponent("preview.html"), atomically: true, encoding: .utf8)
      } else if let html {
        // A complete browser snapshot is immediately viewable. Only a later verified publish writes a check receipt.
        if capture != nil, meta.missingResources?.isEmpty == true {
          try html.write(
            to: dir.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)
        }
        try html.write(
          to: dir.appendingPathComponent("draft/index.html"), atomically: true, encoding: .utf8)
      }
    }
  }

  func validateModelHTML(_ html: String) throws {
    let document = html.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard document.hasPrefix("<!doctype html>"), document.contains("<html"),
      document.contains("<body"), document.hasSuffix("</html>")
    else { throw LibraryIssue("模型没有返回完整的单文件 HTML。请重试或缩小生成范围。") }
    let missing = externalReferences(in: html)
    guard missing.isEmpty else {
      throw LibraryIssue("模型返回的 HTML 含外部资源：\(missing.prefix(3).joined(separator: "、"))")
    }
  }

  func externalReferences(in html: String) -> [String] {
    var result = Set<String>()
    // Parse HTML without loading it. Include only render dependencies; ordinary links are navigation.
    if let doc = try? XMLDocument(
      xmlString: html, options: [.documentTidyHTML, .nodeLoadExternalEntitiesNever])
    {
      let attributes =
        (try? doc.nodes(
          forXPath:
            "//@src | //@poster | //@srcset | //link[contains(translate(@rel,'ABCDEFGHIJKLMNOPQRSTUVWXYZ','abcdefghijklmnopqrstuvwxyz'),'stylesheet')]/@href"
        )) ?? []
      for attribute in attributes {
        let value = (attribute.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if attribute.name?.lowercased() == "srcset" {
          for match in value.matches(of: /(?:^|,\s*)([^\s,]+(?:,[^\s,]+)?)\s*(?:[0-9.]+[wx])?/) {
            let candidate = String(match.1)
            if !candidate.lowercased().hasPrefix("data:") {
              result.insert(String(candidate.prefix(220)))
            }
          }
          continue
        }
        if !value.isEmpty && !value.lowercased().hasPrefix("data:") {
          result.insert(String(value.prefix(220)))
        }
      }
    }
    for match in html.matches(of: /(?i)(?:url\(\s*|@import\s+)["']?([^\s'")<>;]+)/) {
      let value = String(match.1)
      if !value.lowercased().hasPrefix("data:") && !value.hasPrefix("#") {
        result.insert(String(value.prefix(220)))
      }
    }
    return result.sorted()
  }
}
