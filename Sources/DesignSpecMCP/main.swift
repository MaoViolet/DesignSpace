import DesignLibrary
import Foundation
import MCP

do {
  let library = try Library()
  let server = Server(
    name: "designspec", version: "0.1.0", instructions: instructions,
    capabilities: .init(tools: .init(listChanged: false)))
  await server.withMethodHandler(ListTools.self) { _ in
    .init(tools: operations.map(\.tool))
  }
  await server.withMethodHandler(CallTool.self) { request in
    do {
      let output = try ToolService(library: library).run(request.name, request.arguments ?? [:])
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
