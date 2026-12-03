import Foundation
import UniformTypeIdentifiers

func htmlEscaped(_ value: String) -> String {
  value.replacingOccurrences(of: "&", with: "&amp;")
    .replacingOccurrences(of: "<", with: "&lt;")
    .replacingOccurrences(of: ">", with: "&gt;")
    .replacingOccurrences(of: "\"", with: "&quot;")
}

extension Library {
  /// Foundation parses Markdown. The preview receives only text and document-local image bytes.
  public func markdownPreview(_ markdown: String, for asset: Asset) throws -> String {
    let parsed = try AttributedString(markdown: markdown)
    var blocks: [(id: Int, tag: String)] = []
    var body = ""
    for run in parsed.runs {
      let path = (run.presentationIntent?.components ?? []).reversed().map {
        item -> (id: Int, tag: String) in
        let tag: String
        switch item.kind {
        case .header(let level): tag = "h\(level)"
        case .paragraph: tag = "p"
        case .orderedList: tag = "ol"
        case .unorderedList: tag = "ul"
        case .listItem: tag = "li"
        case .codeBlock: tag = "pre"
        case .blockQuote: tag = "blockquote"
        case .table: tag = "table"
        case .tableHeaderRow, .tableRow: tag = "tr"
        case .tableCell:
          tag =
            run.presentationIntent?.components.contains(where: { $0.kind == .tableHeaderRow })
              == true ? "th" : "td"
        default: tag = "div"
        }
        return (item.identity, tag)
      }
      let shared = zip(path, blocks).prefix(while: { $0.0.id == $0.1.id }).count
      for block in blocks.dropFirst(shared).reversed() { body += "</\(block.tag)>" }
      for block in path.dropFirst(shared) { body += "<\(block.tag)>" }
      blocks = path
      var text = htmlEscaped(String(parsed[run.range].characters))
      if let url = run.imageURL {
        let relative = url.path(percentEncoded: false)
        if url.scheme == nil, url.host == nil, !relative.hasPrefix("/"),
          let image = try? file(
            asset, relative.split(separator: "/").filter { $0 != "." }.joined(separator: "/")),
          let type = UTType(filenameExtension: image.pathExtension), type.conforms(to: .image),
          let mime = type.preferredMIMEType, let bytes = try? Data(contentsOf: image)
        {
          text = "<img alt=\"\(text)\" src=\"data:\(mime);base64,\(bytes.base64EncodedString())\">"
        } else {
          text = "<span>无法预览图片 · \(htmlEscaped(relative))</span>"
        }
      } else if let style = run.inlinePresentationIntent {
        if style.contains(.stronglyEmphasized) { text = "<strong>\(text)</strong>" }
        if style.contains(.emphasized) { text = "<em>\(text)</em>" }
        if style.contains(.code) { text = "<code>\(text)</code>" }
        if style.contains(.strikethrough) { text = "<del>\(text)</del>" }
        if style.contains(.lineBreak) { text = "<br>" }
      }
      body += text
    }
    for block in blocks.reversed() { body += "</\(block.tag)>" }
    return """
      <!doctype html><html lang="zh"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
      <style>:root{color-scheme:light dark}body{font:15px/1.65 -apple-system,sans-serif;padding:0 14px;overflow-wrap:anywhere}
      img{display:block;max-width:100%;height:auto}pre{overflow:auto}table{border-collapse:collapse}td,th{border:1px solid gray;padding:.35em .7em}
      blockquote{border-left:3px solid gray;margin-left:0;padding-left:1em}</style><body>\(body)</body></html>
      """
  }
}
