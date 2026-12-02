import Foundation
import Logging
import MCP

/// SDK 0.12.1 decodes experimental capabilities as [String: String]. Codex
/// advertises object-valued extensions. This server uses no experimental features.
actor CodexTransport: Transport {
  private let stdio = StdioTransport()
  nonisolated var logger: Logger { stdio.logger }

  func connect() async throws { try await stdio.connect() }
  func disconnect() async { await stdio.disconnect() }
  func send(_ data: Data) async throws { try await stdio.send(data) }

  func receive() -> AsyncThrowingStream<Data, any Error> {
    AsyncThrowingStream { continuation in
      let task = Task {
        do {
          var initialized = false
          for try await bytes in await stdio.receive() {
            if !initialized,
              var envelope = (try? JSONSerialization.jsonObject(with: bytes)) as? [String: Any],
              envelope["method"] as? String == "initialize",
              var params = envelope["params"] as? [String: Any],
              var capabilities = params["capabilities"] as? [String: Any]
            {
              initialized = true
              capabilities.removeValue(forKey: "experimental")
              params["capabilities"] = capabilities
              envelope["params"] = params
              continuation.yield(try JSONSerialization.data(withJSONObject: envelope))
            } else {
              continuation.yield(bytes)
            }
          }
          continuation.finish()
        } catch { continuation.finish(throwing: error) }
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }
}
