import DesignLibrary
import Foundation
import MCP

do {
  let library = try Library()
  if CommandLine.arguments.dropFirst().first == "--prepare-browser",
    CommandLine.arguments.count == 3,
    let program = Bundle.main.executableURL
  {
    try Library.installBrowserHost(
      browser: CommandLine.arguments[2], executable: program, libraryRoot: library.root)
    print(
      program.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(
        "Resources/BrowserExtension"
      ).path)
    exit(0)
  }
  if CommandLine.arguments.dropFirst().first == "--browser-host" {
    guard
      CommandLine.arguments.dropFirst(2).first
        == "chrome-extension://" + Library.browserExtensionID + "/"
    else { throw LibraryIssue("浏览器扩展来源无效。") }
    try runBrowserHost(library)
    exit(0)
  }
  let server = Server(
    name: "designspec", version: "0.2.0", instructions: instructions,
    capabilities: .init(tools: .init(listChanged: false)))
  let service = ToolService(library: library)
  await server.withMethodHandler(ListTools.self) { _ in
    .init(tools: operations.map(\.tool))
  }
  await server.withMethodHandler(CallTool.self) { request in
    do {
      if request.name == "analyze_design" {
        return .init(content: try service.analyze(request.arguments ?? [:]))
      }
      let output = try await service.run(request.name, request.arguments ?? [:])
      return .init(content: [.text(text: output, annotations: nil, _meta: nil)])
    } catch {
      return .init(
        content: [.text(text: error.localizedDescription, annotations: nil, _meta: nil)],
        isError: true)
    }
  }
  try await server.start(transport: CodexTransport())
  await server.waitUntilCompleted()
} catch {
  FileHandle.standardError.write(Data("DesignSpec MCP: \(error.localizedDescription)\n".utf8))
  exit(1)
}
