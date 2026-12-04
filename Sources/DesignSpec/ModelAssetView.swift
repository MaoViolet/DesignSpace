import DesignLibrary
import SwiftUI

enum ModelAssetAction: String, Identifiable {
  case revise = "用模型修改原型"
  case refine = "用模型精修风格"
  case template = "用模型提取模板"
  var id: Self { self }
}

struct ModelAssetView: View {
  let library: Library
  let asset: Asset
  let action: ModelAssetAction
  let saved: () -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var pages: [PrototypePage] = []
  @State private var pageID = "home"
  @State private var request = ""
  @State private var status = ""
  @State private var busy = false
  @State private var done = false

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(action.rawValue).font(.title2.weight(.semibold))
      Text(asset.meta.name).foregroundStyle(.secondary)
      if action == .revise {
        Picker("修改页面", selection: $pageID) {
          ForEach(pages, id: \.id) { Text($0.title).tag($0.id) }
        }
      }
      TextField(
        action == .template ? "模板名称" : "修改要求", text: $request,
        axis: .vertical
      ).lineLimit(2...5)
      Text(modelDestinationLabel()).font(.caption).foregroundStyle(.secondary)
      if busy { ProgressView("模型正在处理…").controlSize(.small) }
      if !status.isEmpty { Text(status).textSelection(.enabled) }
      HStack {
        Spacer()
        Button("完成") { dismiss() }.keyboardShortcut(.cancelAction).disabled(busy)
        Button("生成并保存", action: run)
          .disabled(busy || done || (action == .revise && pages.isEmpty)
            || request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
    }
    .padding(24).frame(width: 520)
    .onAppear {
      guard action == .revise else { return }
      do { pages = try library.pages(asset, draft: true) }
      catch { status = error.localizedDescription }
    }
    .interactiveDismissDisabled(busy)
  }

  private func run() {
    busy = true
    status = ""
    let request = request.trimmingCharacters(in: .whitespacesAndNewlines)
    let page = pages.first { $0.id == pageID }
    Task {
      defer { busy = false }
      do {
        let client = try ModelSettings.client()
        switch action {
        case .revise:
          guard let page, let original = try library.prototypeWorkingHTML(asset, page: page) else {
            throw LibraryIssue("这一页还没有可修改的 HTML。")
          }
          guard original.utf8.count <= 500_000 else { throw LibraryIssue("页面超过 500 KB，请在 Codex 中修改。") }
          let html = try modelArtifact(await client.complete(
            "按要求修改原型页面「\(page.title)」：\(request)。\n" + modelHTMLInstructions,
            material: original))
          try library.saveModelRevision(asset, page: page, original: original, html: html)
          status = "已保存工作稿。请打开「预览工作稿」，检查后发布。"
        case .refine:
          let original = try modelTextFile(library.requiredFile(asset, "DESIGN.md"))
          let rules = try modelArtifact(await client.complete(
            "按要求精修现有设计规范：\(request)。保留仍适用的约束和出处，返回完整 Markdown 正文，不加 YAML 头。",
            material: original))
          try library.refineStyle(asset, design: rules, original: original)
          status = "已保存风格规范，可在「使用说明」查看。"
        case .template:
          let source = try modelTextFile(library.requiredFile(asset, "doc.md"))
          let markdown = try modelArtifact(await client.complete(
            "提炼可复用的需求模板。保留章节、填写要求和表格结构，将实际数据、权限结论和附件替换成填写说明。只返回 Markdown。",
            material: source))
          _ = try library.createTemplate(from: asset, title: request, markdown: markdown)
          status = "已保存到「模板管理」 · " + request
        }
        done = true
        saved()
      } catch { status = error.localizedDescription }
    }
  }
}
