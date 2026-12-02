import DesignLibrary
import SwiftUI

struct ConnectionView: View {
  let library: Library
  @Environment(\.dismiss) private var dismiss
  @State private var message = ""
  @State private var busy = false
  @State private var browser = "Chrome"

  private var server: URL {
    Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("designspec-mcp")
  }
  private var config: String {
    func quoted(_ value: String) -> String {
      String(decoding: try! JSONEncoder().encode(value), as: UTF8.self).replacingOccurrences(
        of: "\\/", with: "/")
    }
    return
      "[mcp_servers.designspec]\ncommand = \(quoted(server.path))\n[mcp_servers.designspec.env]\nDESIGNSPEC_LIBRARY = \(quoted(library.root.path))"

  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("连接 Codex").font(.title2.weight(.semibold))
      Text("在 Codex 新会话中使用本地设计库。").foregroundStyle(.secondary)
      Text(config).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(
          .quaternary, in: RoundedRectangle(cornerRadius: 8))
      HStack {
        Button("一键接入") { run(add: true) }.disabled(busy)
        Button("复制配置") {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(config, forType: .string)
          message = "已复制。合并到 Codex 的 config.toml 后打开新会话。"
        }
        Button("检查配置") { run(add: false) }.disabled(busy)
      }
      Divider()
      Text("浏览器采集").font(.headline)
      HStack {
        Picker("浏览器", selection: $browser) {
          ForEach(["Chrome", "Edge", "Arc", "Chromium", "Ego"], id: \.self) { Text($0) }
        }
        Button("准备扩展") {
          do {
            try Library.installBrowserHost(
              browser: browser, executable: server,
              libraryRoot: library.root)
            guard let folder = Bundle.main.url(forResource: "BrowserExtension", withExtension: nil)
            else { throw LibraryIssue("安装缺少扩展。") }
            NSWorkspace.shared.activateFileViewerSelecting([folder])
            message =
              "已登记本机连接。在浏览器扩展管理页开启开发者模式，选择「加载已解压的扩展」和刚显示的 BrowserExtension 文件夹。打开目标网页，点击扩展即可共享、保存或提取。"
          } catch { message = error.localizedDescription }
        }
      }
      if !message.isEmpty { Text(message).textSelection(.enabled) }
      Text("资产目录　\(library.root.path)").font(.caption).foregroundStyle(.secondary)
      HStack {
        Spacer()
        Button("完成") { dismiss() }.keyboardShortcut(.defaultAction)
      }
    }.frame(width: 500).padding(24)
  }

  private func run(add: Bool) {
    let path = server.path
    let root = library.root.path
    busy = true
    Task {
      do {
        let result = try await Task.detached {
          try Self.configure(path: path, root: root, add: add)
        }.value
        message = result
      } catch { message = error.localizedDescription }
      busy = false
    }
  }

  nonisolated private static func configure(path: String, root: String, add: Bool) throws -> String
  {
    let fm = FileManager.default
    let candidates =
      (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map {
        "\($0)/codex"
      } + [
        "/opt/homebrew/bin/codex", "/usr/local/bin/codex",
        "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
        "/Applications/Codex.app/Contents/Resources/codex",
      ]
    guard let cli = candidates.first(where: fm.isExecutableFile(atPath:)),
      fm.isExecutableFile(atPath: path)
    else {
      throw LibraryIssue("未找到 Codex CLI 或本机 MCP 程序。可用复制配置手动接入。")
    }
    func execute(_ args: [String]) throws -> (Int32, Data) {
      let p = Process()
      p.executableURL = URL(fileURLWithPath: cli)
      p.arguments = args
      let pipe = Pipe()
      p.standardOutput = pipe
      p.standardError = FileHandle.nullDevice
      try p.run()
      let output = pipe.fileHandleForReading.readDataToEndOfFile()
      p.waitUntilExit()
      return (p.terminationStatus, output)
    }
    let (code, data) = try execute(["mcp", "get", "designspec", "--json"])
    if code == 0 {
      guard let entry = try JSONSerialization.jsonObject(with: data) as? [String: Any],
        let transport = entry["transport"] as? [String: Any],
        transport["command"] as? String == path,
        (transport["args"] as? [String] ?? []).isEmpty,
        ((transport["env"] as? [String: String])?["DESIGNSPEC_LIBRARY"]
          ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Documents/DesignSpec").path)
          == root,
        entry["enabled"] as? Bool != false
      else {
        throw LibraryIssue("同名配置的程序、参数、资产目录或启用状态与当前安装不符。请核对后使用上方配置。")
      }
      return "已登记此安装位置。请在新会话中调用 list_styles 检查资产。"
    }
    guard add else { throw LibraryIssue("Codex 尚未登记 DesignSpec。") }
    guard
      try execute(["mcp", "add", "designspec", "--env", "DESIGNSPEC_LIBRARY=\(root)", "--", path]).0
        == 0
    else {
      throw LibraryIssue("Codex 未能写入配置，请使用手动配置。")
    }
    return "已接入。在 Codex 新会话中可查找本地风格。"
  }
}
