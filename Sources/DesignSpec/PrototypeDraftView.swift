import DesignLibrary
import SwiftUI

struct PrototypeDraftView: View {
  let library: Library
  let asset: Asset
  let published: () -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var pages: [String: String] = [:]
  @State private var digest: String?
  @State private var checks = ""
  @State private var resolved: [String: String] = [:]
  @State private var issue = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("原型工作稿").font(.title2.weight(.semibold))
        Text(asset.meta.name).foregroundStyle(.secondary)
        Spacer()
        if digest != nil {
          Button("在浏览器打开") {
            do { NSWorkspace.shared.open(try library.requiredFile(asset, "draft/index.html")) }
            catch { issue = error.localizedDescription }
          }
        }
        Button("关闭") { dismiss() }.keyboardShortcut(.cancelAction)
      }
      if let home = pages["index.html"] {
        OfflinePreview(html: home, linkedPages: pages).clipShape(.rect(cornerRadius: 8))
        TextField("交互验证记录", text: $checks, prompt: Text("实际操作后填写验证结果"))
        if let missing = asset.meta.missingResources, !missing.isEmpty {
          ScrollView {
            ForEach(missing, id: \.self) { key in
              TextField(key, text: Binding(get: { resolved[key] ?? "" }, set: { resolved[key] = $0 }))
            }
          }.frame(maxHeight: 110)
        }
        HStack {
          Spacer()
          Button("发布工作稿") { publish() }
            .disabled(checks.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }
      if !issue.isEmpty { Text(issue).textSelection(.enabled) }
    }
    .padding(20).frame(minWidth: 780, idealWidth: 1000, minHeight: 580)
    .onAppear {
      do {
        let preview = try library.prototypeDraftPreview(asset)
        pages = preview.html
        digest = preview.digest
      } catch { issue = error.localizedDescription }
    }
  }

  private func publish() {
    guard let digest else { return }
    do {
      try library.publish(asset, expectedDigest: digest, checks: checks, resolvedResources: resolved)
      published()
      dismiss()
    } catch { issue = error.localizedDescription }
  }
}
