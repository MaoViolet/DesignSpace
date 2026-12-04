import DesignLibrary
import SwiftUI

struct CreateDocumentView: View {
  let library: Library
  let preferredTemplate: String?
  let created: (Asset) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var templates: [Asset] = []
  @State private var prototypes: [Asset] = []
  @State private var templateID = ""
  @State private var prototypeID = ""
  @State private var scope = ""
  @State private var issue = ""
  @State private var saving = false

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("新建需求文档").font(.title2.weight(.semibold))
      Form {
        Picker("模板", selection: $templateID) {
          ForEach(templates) { Text($0.meta.name).tag($0.id) }
        }
        Picker("关联原型", selection: $prototypeID) {
          Text("独立文档").tag("")
          ForEach(prototypes) { Text($0.meta.name).tag($0.id) }
        }
        TextField("范围", text: $scope, axis: .vertical).lineLimit(3...6)
      }.disabled(saving)
      if !issue.isEmpty { Text(issue).foregroundStyle(.red).textSelection(.enabled) }
      if saving { ProgressView("正在生成…").controlSize(.small) }
      Text(modelDestinationLabel()).font(.caption).foregroundStyle(.secondary)
      HStack {
        Spacer()
        Button("取消") { dismiss() }.disabled(saving)
        Button("用已配置模型生成") { save(useModel: true) }.disabled(templateID.isEmpty || saving)
        Button("创建并复制给 Codex") { save(useModel: false) }
          .keyboardShortcut(.defaultAction).disabled(templateID.isEmpty || saving)
      }
    }
    .padding(24).frame(width: 560)
    .interactiveDismissDisabled(saving)
    .onAppear {
      do {
        templates = try library.list(.templates)
        templateID = templates.first { $0.id == (preferredTemplate ?? "prd") }?.id
          ?? templates.first?.id ?? ""
        prototypes = try library.list(.prototypes)
      } catch { issue = error.localizedDescription }
    }
  }

  private func save(useModel: Bool) {
    saving = true
    issue = ""
    Task {
      defer { saving = false }
      do {
        let linked = prototypes.first { $0.id == prototypeID }
        let template = try library.find(.templates, templateID)
        var markdown: String?
        if useModel {
          let client = try ModelSettings.client()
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
            "按模板和已有页面编写中文需求文档。范围：\(scope)。区分已确认信息和待定事项，只返回 Markdown。",
            material: material))
        }
        let asset = try library.createDocument(template: template, prototype: linked, scope: scope, markdown: markdown)
        if !useModel {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(
            "请用 DesignSpec 的 get_doc 读取 \(asset.id)，按关联的原型、范围和模板完成文档。",
            forType: .string)
        }
        created(asset)
        dismiss()
      } catch { issue = error.localizedDescription }
    }
  }
}
