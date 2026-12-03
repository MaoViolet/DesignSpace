import DesignLibrary
import SwiftUI
import UniformTypeIdentifiers

struct CreateAssetView: View {
  let library: Library
  let document: Bool
  let preferredTemplate: String?
  let created: (Asset) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var choices: [Asset] = []
  @State private var prototypes: [Asset] = []
  @State private var choice = ""
  @State private var prototype = ""
  @State private var title = ""
  @State private var requirement = ""
  @State private var platform = "web"
  @State private var mix = ""
  @State private var references: [URL] = []
  @State private var errorText = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(document ? "新建需求文档" : "新建原型").font(.title2.weight(.semibold))
      Form {
        Picker(document ? "模板" : "主风格", selection: $choice) {
          ForEach(choices) { Text($0.meta.name).tag($0.id) }
        }
        if document {
          Picker("关联原型", selection: $prototype) {
            Text("独立文档").tag("")
            ForEach(prototypes) { Text($0.meta.name).tag($0.id) }
          }
        } else {
          TextField("标题", text: $title, prompt: Text("可选"))
          Picker("平台", selection: $platform) {
            Text("网页").tag("web")
            Text("手机 App").tag("app")
            Text("小程序").tag("miniapp")
          }
          TextField("混搭", text: $mix, prompt: Text("可选，例如仅替换配色"))
        }
        TextField(document ? "范围" : "需求", text: $requirement, axis: .vertical).lineLimit(3...6)
        if !document {
          Button("添加参考图或 HTML…") {
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.image, .html]
            panel.allowsMultipleSelection = true
            panel.begin { result in
              if result == .OK { references.append(contentsOf: panel.urls) }
            }
          }
          ForEach(Array(references.enumerated()), id: \.offset) { i, url in
            HStack {
              Text(url.lastPathComponent)
              Button("移除") { references.remove(at: i) }
            }
          }
        }
      }
      if !errorText.isEmpty { Text(errorText).foregroundStyle(.red).textSelection(.enabled) }
      HStack {
        Spacer()
        Button("取消") { dismiss() }
        Button("创建并复制给 Codex", action: save).keyboardShortcut(.defaultAction)
          .disabled(
            choice.isEmpty
              || (!document && requirement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
      }
    }
    .padding(24).frame(width: 500)
    .onAppear {
      do {
        choices = try library.list(document ? .templates : .styles)
        let preferred = preferredTemplate ?? "prd"
        choice = (document ? choices.first { $0.id == preferred } : nil)?.id ?? choices.first?.id ?? ""
        prototypes = try library.list(.prototypes)
      } catch { errorText = error.localizedDescription }
    }
  }

  private func save() {
    do {
      let asset: Asset
      let command: String
      if document {
        let linked = prototypes.first { $0.id == prototype }
        asset = try library.createDocument(
          template: library.find(.templates, choice), prototype: linked, scope: requirement)
        command = "请用 DesignSpec 的 get_doc 读取 \(asset.id)，按关联的原型、范围和模板完成文档。"
      } else {
        asset = try library.createPrototype(
          requirement: requirement, style: library.find(.styles, choice), title: title, mix: mix,
          platform: platform, references: references)
        command = "请用 DesignSpec 的 get_prototype 读取 \(asset.id)，参考已附材料完成原型，离线验证后发布。"
      }
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(command, forType: .string)
      created(asset)
      dismiss()
    } catch { errorText = error.localizedDescription }
  }
}
