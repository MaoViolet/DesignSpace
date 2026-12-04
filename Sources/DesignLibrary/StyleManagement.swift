import Foundation

extension Library {
  public func favoriteStyleIDs() throws -> Set<String> {
    let url = try checked(root.appendingPathComponent("style-favorites.json"))
    guard FileManager.default.fileExists(atPath: url.path) else {
      return ["ant-design-web", "vant-mobile-app", "weui-miniapp"]
    }
    return try JSONDecoder().decode(Set<String>.self, from: Data(contentsOf: url))
  }

  private func writeFavorites(_ favorites: Set<String>) throws {
    try JSONEncoder().encode(favorites.sorted()).write(
      to: checked(root.appendingPathComponent("style-favorites.json")), options: .atomic)
  }

  public func setStyleFavorite(_ style: Asset, favorite: Bool) throws {
    guard style.collection == .styles else { throw LibraryIssue("请选择风格卡。") }
    try locked {
      _ = try requiredFile(style, "meta.json")
      var favorites = try favoriteStyleIDs()
      if favorite { favorites.insert(style.id) } else { favorites.remove(style.id) }
      try writeFavorites(favorites)
    }
  }

  public func saveStyle(
    _ base: Asset, name: String, paletteFrom: Asset? = nil, element: Asset? = nil,
    design: String? = nil
  ) throws -> Asset {
    let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty, base.collection == .styles,
      paletteFrom == nil || paletteFrom?.collection == .styles,
      element == nil || element?.collection == .elements
    else { throw LibraryIssue("请提供新卡名称，并选择对应的风格或元素。") }
    return try locked {
      var meta = base.meta
      meta.name = title
      meta.slug = UUID().uuidString.lowercased()
      meta.isBuiltIn = false
      meta.style = base.id
      meta.migrationOrigin = nil
      meta.migrationPending = nil
      var rules = try design ?? text(base, "DESIGN.md")
      guard !rules.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        throw LibraryIssue("风格规范不能为空。")
      }
      let previewFile = try file(base, "preview.html")
      var preview =
        try FileManager.default.fileExists(atPath: previewFile.path)
        ? text(base, "preview.html") : markdownPreview(rules, for: base)
      let photoReference =
        preview.contains("<title>风格参考</title>")
        && preview.contains("<img style='max-width:100%' alt='风格参考' src='data:image/")
      if photoReference && (paletteFrom != nil || element != nil) {
        // Imported screenshots remain unchanged in source/. Build the new sample as editable HTML.
        preview = """
          <!doctype html><html lang="zh"><meta charset="utf-8"><title>\(htmlEscaped(title))</title>
          <style>:root{--bg:Canvas;--fg:CanvasText}body{margin:0;padding:24px;background:var(--bg);
          color:var(--fg);font:16px/1.5 system-ui}h1{font-size:24px}</style>
          <body><h1>\(htmlEscaped(title))</h1></body></html>
          """
      }
      var addition = ""
      var mixNotes: [String] = []
      // An explicitly chosen donor style takes precedence over an attached color study.
      let elementPalette = element?.meta.kind == "palette" && element?.meta.palette != nil ? element : nil
      let paletteDonor = paletteFrom ?? elementPalette
      let proposedPalette = (paletteDonor ?? base).meta.palette ?? []
      let palette = proposedPalette.filter { $0.wholeMatch(of: /#[0-9A-Fa-f]{6}/) != nil }
      if let donor = paletteDonor {
        guard !palette.isEmpty, palette.count == proposedPalette.count
        else { throw LibraryIssue("所选风格没有可替换的六位十六进制色板。") }
        meta.palette = palette
        var colors: [String: String] = [:]
        for (index, old) in (base.meta.palette ?? []).enumerated() {
          colors[old.lowercased()] = palette[index % palette.count]
        }
        func recolor(_ original: String) -> String {
          original.replacing(/#[A-Fa-f0-9]{6}\b/) { match in
            colors[match.output.lowercased()] ?? String(match.output)
          }
        }
        rules = recolor(rules)
        preview = recolor(preview)
        mixNotes.append(
          "使用「\(donor.meta.name)」的配色 " + palette.joined(separator: "、") + "。保留基础风格的布局和字体。")
      }
      if paletteDonor != nil || (photoReference && element != nil),
        let canvas = palette.first
      {
        let ink = readableInk(on: canvas, palette: palette)
        let surfaceIndex = paletteDonor?.collection == .elements ? 2 : 3
        let surface = palette.indices.contains(surfaceIndex) && contrast(palette[surfaceIndex], ink) >= 4.5 ? palette[surfaceIndex] : canvas
        var roles = ":root{--bg:\(canvas);--fg:\(ink);--surface:\(surface)}"
        // Existing first-release previews predate palette variables. Keep their layout and artwork.
        if preview.contains("<title>Form Studies · Graphic workshop</title>") {
          roles +=
            "body{background:var(--bg);color:var(--fg)}header,footer{background:var(--surface)}"
        } else if preview.contains("<title>Delivery report · Mailroom</title>") {
          roles +=
            "body{background:var(--bg);color:var(--fg)}section{background:var(--surface)}header span,dt,figcaption{color:inherit}"
        }
        addition += "<style>\(roles)</style>"
        let swatches = palette.map { "<span style='flex:1;background:\($0)'></span>" }.joined()
        addition += "<div aria-label='混搭色板' style='display:flex;height:14px'>\(swatches)</div>"
        mixNotes.append("本卡的页面背景使用 \(canvas)，正文使用 \(ink)，内容表面使用 \(surface)。")
      }
      if let element {
        var example = try text(element, "preview.html")
        if element.meta.kind == "component",
          let surface = palette.max(by: { contrast("#000000", $0) < contrast("#000000", $1) })
        {
          let ink = readableInk(on: surface, palette: palette)
          example = insertingBeforeBodyEnd(
            """
            <style>body{color:\(ink);background:\(surface)}select,button,input{color:inherit;background-color:inherit}
            tbody tr:nth-child(2n){background:color-mix(in srgb,\(ink) 7%,\(surface))}
            td,th{border-color:color-mix(in srgb,\(ink) 22%,\(surface))}</style>
            """, into: example)
        }
        let instructions = try text(element, "ELEMENT.md")
        let label = htmlEscaped(element.meta.name)
        addition += """
          <section style="padding:16px"><h2>\(label)</h2>
          <iframe sandbox="allow-scripts" title="\(label)" style="display:block;width:100%;height:220px;border:0"
          srcdoc="\(htmlEscaped(example))"></iframe></section>
          """
        mixNotes.append("套用「\(element.meta.name)」中的元素。\n\n" + instructions)
      }
      if !addition.isEmpty {
        preview = insertingBeforeBodyEnd(addition, into: preview)
        rules += "\n\n## 混搭要求\n\n" + mixNotes.joined(separator: "\n\n") + "\n"
      }
      rules = try personalStyleHeader(rules, meta: meta)
      return try create(.styles, meta) { stage in
        let fm = FileManager.default
        func copyContents(_ source: URL, to destination: URL, skip: Set<String> = []) throws {
          for child in try fm.contentsOfDirectory(at: source, includingPropertiesForKeys: nil) {
            let name = child.lastPathComponent
            guard !skip.contains(name) else { continue }
            let item = try checked(child)
            let attrs = try item.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])
            let output = destination.appendingPathComponent(name)
            if attrs.isDirectory == true {
              try fm.createDirectory(at: output, withIntermediateDirectories: false)
              try copyContents(item, to: output)
            } else if attrs.isRegularFile == true {
              try fm.copyItem(at: item, to: output)
            } else {
              throw LibraryIssue("资产包含无法复制的文件：\(item.path)")
            }
          }
        }
        try copyContents(
          try folder(base), to: stage, skip: ["meta.json", "DESIGN.md", "preview.html"])
        // Keep imported metadata extensions that the app does not interpret.
        let sourceMeta = try Data(contentsOf: requiredFile(base, "meta.json"))
        if var fields = try JSONSerialization.jsonObject(with: sourceMeta) as? [String: Any],
          let changed = try JSONSerialization.jsonObject(with: JSONEncoder().encode(meta))
            as? [String: Any]
        {
          fields.removeValue(forKey: "migrationOrigin")
          fields.removeValue(forKey: "migrationPending")
          fields.merge(changed) { _, new in new }
          try JSONSerialization.data(
            withJSONObject: fields, options: [.prettyPrinted, .sortedKeys]
          )
          .write(to: stage.appendingPathComponent("meta.json"))
        }
        for donor in [paletteFrom, element].compactMap({ $0 }) {
          let dest = stage.appendingPathComponent("source/mix-" + UUID().uuidString.lowercased())
          try fm.createDirectory(at: dest, withIntermediateDirectories: true)
          try fm.copyItem(
            at: requiredFile(donor, "meta.json"), to: dest.appendingPathComponent("meta.json"))
          for path in try referenceFiles(donor) {
            let original = URL(fileURLWithPath: path)
            let filename = original.lastPathComponent.lowercased()
            guard filename.hasPrefix("license") || filename.hasPrefix("copying") else { continue }
            let suffix = String(path.dropFirst(try folder(donor).path.count + 1))
            let target = dest.appendingPathComponent(suffix)
            try fm.createDirectory(
              at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: original, to: target)
          }
          if donor.collection == .elements {
            for filename in ["preview.html", "ELEMENT.md"] {
              try fm.copyItem(
                at: requiredFile(donor, filename), to: dest.appendingPathComponent(filename))
            }
          }
        }
        try rules.write(
          to: stage.appendingPathComponent("DESIGN.md"), atomically: false, encoding: .utf8)
        try preview.write(
          to: stage.appendingPathComponent("preview.html"), atomically: false, encoding: .utf8)
      }
    }
  }

  private func requirePersonalStyle(_ asset: Asset) throws {
    guard asset.collection == .styles else { throw LibraryIssue("请选择风格卡。") }
    let metadata = try JSONDecoder().decode(
      Metadata.self, from: Data(contentsOf: requiredFile(asset, "meta.json")))
    guard metadata.isBuiltIn != true
    else { throw LibraryIssue("内置风格只读。请先复制到我的风格。") }
  }

  public func refineStyle(_ style: Asset, design: String, original: String? = nil) throws {
    guard !design.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw LibraryIssue("风格规范不能为空。")
    }
    try locked {
      try requirePersonalStyle(style)
      let current = try text(style, "DESIGN.md")
      if let original, current != original {
        throw LibraryIssue("规范在编辑期间已更新。请先复制当前改动，重新打开最新规范后合并。")
      }
      let updated: String
      if let incoming = try StyleFrontMatter(design) {
        let existing = try StyleFrontMatter(current)
        guard incoming.managed == (existing?.managed ?? []) else {
          throw LibraryIssue("名称、slug、平台和色板由卡片管理。请保留这些字段，修改规范正文或其他字段。")
        }
        updated = design
      } else if let existing = try StyleFrontMatter(current) {
        let header = current.components(separatedBy: "\n").dropLast(existing.body.count - 1)
        updated = header.joined(separator: "\n") + "\n\n" + design
      } else {
        updated = try personalStyleHeader(design, meta: style.meta)
      }
      try updated.write(to: file(style, "DESIGN.md"), atomically: true, encoding: .utf8)
    }
  }

  @discardableResult
  public func trashStyle(_ style: Asset) throws -> URL? {
    try locked {
      try requirePersonalStyle(style)
      var favorites = try favoriteStyleIDs()
      let wasFavorite = favorites.remove(style.id) != nil
      if wasFavorite { try writeFavorites(favorites) }
      var trashed: NSURL?
      do {
        try FileManager.default.trashItem(at: folder(style), resultingItemURL: &trashed)
      } catch {
        if wasFavorite {
          favorites.insert(style.id)
          try writeFavorites(favorites)
        }
        throw error
      }
      return trashed as URL?
    }
  }
}

private func contrast(_ lhs: String, _ rhs: String) -> Double {
  func luminance(_ hex: String) -> Double {
    // The palette is validated at saveStyle's boundary.
    let value = Int(hex.dropFirst(), radix: 16)!
    func channel(_ shift: Int) -> Double {
      let c = Double((value >> shift) & 255) / 255
      return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
  }
  let a = luminance(lhs)
  let b = luminance(rhs)
  return (max(a, b) + 0.05) / (min(a, b) + 0.05)
}

private func readableInk(on canvas: String, palette: [String]) -> String {
  if let ink = palette.first(where: { contrast($0, canvas) >= 4.5 }) { return ink }
  return contrast("#000000", canvas) >= contrast("#FFFFFF", canvas) ? "#000000" : "#FFFFFF"
}

private func insertingBeforeBodyEnd(_ addition: String, into html: String) -> String {
  let end =
    html.range(of: "</body", options: [.backwards, .caseInsensitive])
    ?? html.range(of: "</html", options: [.backwards, .caseInsensitive])
  var output = html
  output.insert(contentsOf: addition, at: end?.lowerBound ?? html.endIndex)
  return output
}

private func personalStyleHeader(_ text: String, meta: Metadata) throws -> String {
  func quoted<T: Encodable>(_ value: T) throws -> String {
    String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
  }
  let canonical =
    try "name: " + quoted(meta.name) + "\nslug: " + quoted(meta.slug)
    + "\nplatform: " + quoted(meta.platform ?? "web") + "\npalette: " + quoted(meta.palette ?? [])
  guard let header = try StyleFrontMatter(text) else {
    return "---\n" + canonical + "\n---\n\n" + text
  }
  return (["---", canonical] + header.other + header.body).joined(separator: "\n")
}

private struct StyleFrontMatter {
  var managed: [String] = []
  var other: [String] = []
  let body: [String]

  init?(_ markdown: String) throws {
    let lines = markdown.components(separatedBy: "\n")
    guard lines.first?.trimmingCharacters(in: .whitespacesAndNewlines) == "---" else { return nil }
    guard
      let end = lines.dropFirst().firstIndex(where: {
        $0.trimmingCharacters(in: .whitespacesAndNewlines) == "---"
      })
    else { throw LibraryIssue("规范开头的元数据缺少结束分隔符 ---。") }
    body = Array(lines[end...])
    var managedField = false
    for line in lines[1..<end] {
      if let first = line.first, !first.isWhitespace, first != "-", first != "#" {
        managedField = ["name:", "slug:", "platform:", "palette:"].contains { line.hasPrefix($0) }
      }
      let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
      if managedField && !trimmed.isEmpty && !trimmed.hasPrefix("#") {
        managed.append(line)
      } else {
        other.append(line)
      }
    }
  }
}
