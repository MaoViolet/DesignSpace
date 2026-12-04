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
  @State private var saving = false
  private var canCreate: Bool {
    !choice.isEmpty && (document || !requirement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
  }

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
      .disabled(saving)
      if !errorText.isEmpty { Text(errorText).foregroundStyle(.red).textSelection(.enabled) }
      if saving { ProgressView("正在生成…").controlSize(.small) }
      Text(modelDestinationLabel()).font(.caption).foregroundStyle(.secondary)
      HStack {
        Spacer()
        Button("取消") { dismiss() }
          .disabled(saving)
        Button("用已配置模型生成") { save(useModel: true) }.disabled(!canCreate || saving)
        Button("创建并复制给 Codex") { save(useModel: false) }.keyboardShortcut(.defaultAction)
          .disabled(!canCreate || saving)
      }
    }
    .padding(24).frame(width: 560)
    .interactiveDismissDisabled(saving)
    .onAppear {
      do {
        choices = try library.list(document ? .templates : .styles)
        let preferred = preferredTemplate ?? "prd"
        choice = (document ? choices.first { $0.id == preferred } : nil)?.id ?? choices.first?.id ?? ""
        prototypes = try library.list(.prototypes)
      } catch { errorText = error.localizedDescription }
    }
  }

  private func save(useModel: Bool) {
    saving = true
    errorText = ""
    Task {
      defer { saving = false }
      do {
        let client = useModel ? try ModelSettings.client() : nil
        let asset: Asset
        let command: String
        if document {
          let linked = prototypes.first { $0.id == prototype }
          let template = try library.find(.templates, choice)
          var markdown: String?
          if let client {
            var material = "模板：\n" + (try modelTextFile(library.requiredFile(template, "template.md")))
            if let linked {
              let pages = try library.pages(linked)
              guard !pages.isEmpty else { throw LibraryIssue("请先发布关联原型。") }
              for page in pages {
                material += "\n\n原型页面 \(page.title)\n"
                  + (try modelTextFile(library.requiredFile(linked, page.filename)))
              }
            }
            markdown = try modelArtifact(await client.complete(
              "按模板和已有页面编写中文需求文档。范围：\(requirement)。区分已确认信息和待定事项，只返回 Markdown。",
              material: material))
          }
          asset = try library.createDocument(template: template, prototype: linked, scope: requirement, markdown: markdown)
          command = "请用 DesignSpec 的 get_doc 读取 \(asset.id)，按关联的原型、范围和模板完成文档。"
        } else {
          let style = try library.find(.styles, choice)
          var html: String?
          if let client {
            var material = "风格规范：\n" + (try modelTextFile(library.requiredFile(style, "DESIGN.md")))
            var images: [DesignImage] = []
            for reference in references {
              if ["html", "htm"].contains(reference.pathExtension.lowercased()) {
                material += "\n\n所选参考 HTML：\n" + (try modelTextFile(reference))
              } else {
                images.append(try DesignImage(file: reference))
              }
            }
            html = try modelArtifact(await client.complete(
              "为\(platform)平台制作原型。标题：\(title)。需求：\(requirement)。混搭：\(mix)。\n" + modelHTMLInstructions,
              material: material, images: images))
          }
          asset = try library.createPrototype(
            requirement: requirement, style: style, title: title, mix: mix,
            platform: platform, references: references, generatedHTML: html)
          command = "请用 DesignSpec 的 get_prototype 读取 \(asset.id)，参考已附材料完成原型，离线验证后发布。"
        }
        if !useModel {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(command, forType: .string)
        }
        created(asset)
        dismiss()
      } catch {
        errorText = error.localizedDescription
      }
    }
  }
}
