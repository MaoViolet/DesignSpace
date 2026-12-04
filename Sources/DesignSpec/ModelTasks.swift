import DesignLibrary
import Foundation

let modelHTMLInstructions = """
  返回完整单文件 HTML，以 <!doctype html> 开始并以 </html> 结束。内嵌样式、脚本和必要资源。
  设置 UTF-8、viewport 与标题。用本机字体，按指定平台实现关键操作和状态。
  保留仍适用的业务内容、数据、现有交互和相对页面导航。只返回 HTML，不加 Markdown 围栏和说明。
  """

func modelArtifact(_ output: String) throws -> String {
  let result = output.trimmingCharacters(in: .whitespacesAndNewlines)
  if result.hasPrefix("```"), result.hasSuffix("\n```") {
    let unwrapped = result.split(separator: "\n", omittingEmptySubsequences: false)
      .dropFirst().dropLast().joined(separator: "\n")
    guard !unwrapped.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw LibraryIssue("模型返回了空内容。")
    }
    return unwrapped
  }
  return result
}

func modelTextFile(_ url: URL) throws -> String {
  let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
  guard values.isRegularFile == true, values.isSymbolicLink != true,
    (values.fileSize ?? Int.max) <= 500_000
  else { throw LibraryIssue("模型输入文件需是小于 500 KB 的普通文本：\(url.lastPathComponent)") }
  return try String(contentsOf: url, encoding: .utf8)
}

@MainActor
func modelDestinationLabel() -> String {
  ModelSettings.destination.map { "将选定材料发送到 \($0)" } ?? "使用前请在「模型设置」配置服务。"
}
