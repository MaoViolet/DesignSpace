import DesignLibrary
import SwiftUI

struct AssetDetail: View {
  let library: Library
  let asset: Asset
  let version: Date?
  let openPrototype: (String) -> Void
  let openStyle: (String) -> Void
  let useTemplate: (String) -> Void
  let isFavorite: Bool
  let toggleFavorite: () -> Void
  let reportError: (String) -> Void
  @State private var showText = false
  @State private var confirmTrash = false
  @State private var bind = false
  @State private var content = ""
  @State private var linkedPages: [String: String] = [:]
  @State private var issue = ""
  @State private var checks: String?
  @State private var copiedTemplateRequest = false
  @State private var modelAction: ModelAssetAction?
  @State private var analysis: AnalysisRequest?
  @State private var showDraft = false
  @State private var hasDraft = false
  @State private var publishedPages: [PrototypePage] = []

  private struct AnalysisRequest: Identifiable {
    let id = UUID()
    let source: DesignAnalysis
    let argument: String
  }
  private var filename: String {
    switch asset.collection {
    case .styles: showText ? "DESIGN.md" : "preview.html"
    case .elements: showText ? "ELEMENT.md" : "preview.html"
    case .inspirations: "REFERENCE.md"
    case .prototypes: "index.html"
    case .docs: "doc.md"
    case .templates: "template.md"
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(asset.meta.name).font(.system(size: 28, weight: .semibold)).textSelection(.enabled)
      if let palette = asset.meta.palette {
        HStack(spacing: 6) {
          ForEach(Array(palette.enumerated()), id: \.offset) { _, hex in
            if let value = Int(
              hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16)
            {
              Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(hex, forType: .string)
              } label: {
                RoundedRectangle(cornerRadius: 4)
                  .fill(
                    Color(
                      red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255,
                      blue: Double(value & 255) / 255)
                  )
                  .frame(width: 32, height: 17).overlay(
                    RoundedRectangle(cornerRadius: 4).stroke(.secondary.opacity(0.3)))
              }.buttonStyle(.plain).help("复制 \(hex)").accessibilityLabel("复制色值 \(hex)")
            }
          }
        }
      }
      if asset.collection == .styles || asset.collection == .elements {
        StyleActions(
          library: library, asset: asset, isFavorite: isFavorite, toggleFavorite: toggleFavorite,
          openStyle: openStyle,
          reportError: reportError)
        Picker("内容", selection: $showText) {
          Text("预览").tag(false)
          Text("使用说明").tag(true)
        }
        .labelsHidden().pickerStyle(.segmented).fixedSize()
      }
      if asset.collection == .styles {
        HStack {
          Button("解读设计") { analyze(page: nil) }
          if asset.meta.isBuiltIn != true {
            Button("用模型精修") { modelAction = .refine }
          }
        }
      }
      if asset.collection == .inspirations, let url = URL(string: asset.meta.sourceURL ?? ""),
        ["https", "http"].contains(url.scheme)
      {
        Link("打开原站", destination: url)
      }
      if asset.collection == .docs {
        if let id = asset.meta.prototype, let proto = try? library.find(.prototypes, id) {
          Button("打开关联原型 · \(proto.meta.name)") { openPrototype(id) }
        }
        HStack {
          Button("绑定原型") { bind = true }
          Button(copiedTemplateRequest ? "已复制给 Codex" : "提取模板 · 复制给 Codex") {
            NSPasteboard.general.clearContents()
            copiedTemplateRequest = NSPasteboard.general.setString(
              "请从 DesignSpec 文档 \(asset.id) 提取章节、填写要求和可复用的表格结构，并用 create_template 保存个人模板。",
              forType: .string)
          }.disabled(!issue.isEmpty || content.isEmpty)
          Button("用模型提取模板") { modelAction = .template }
            .disabled(!issue.isEmpty || content.isEmpty)
        }
      }
      if asset.collection == .templates {
        Button("用此模板写文档") { useTemplate(asset.id) }.disabled(!issue.isEmpty || content.isEmpty)
      }
      if asset.collection == .prototypes, issue.isEmpty {
        if let checks {
          DisclosureGroup("查看交互验证记录") { Text(checks).font(.callout).textSelection(.enabled) }
        } else {
          Text("尚无交互验证记录").font(.caption).foregroundStyle(.secondary)
        }
      }
      if asset.collection == .prototypes {
        HStack {
          if !publishedPages.isEmpty {
            Menu("解读页面") {
              ForEach(publishedPages, id: \.id) { page in
                Button(page.title) { analyze(page: page.id) }
              }
            }.fixedSize()
          }
          if hasDraft || !publishedPages.isEmpty {
            Button("用模型修改") { modelAction = .revise }
          }
          if hasDraft {
            Button("预览工作稿") { showDraft = true }
          }
          if publishedPages.isEmpty {
            Button("复制给 Codex") {
              NSPasteboard.general.clearContents()
              NSPasteboard.general.setString(
                "请用 DesignSpec 的 get_prototype 读取 \(asset.id)，查看已保存的参考，完成工作稿并在离线验证后发布。",
                forType: .string)
            }
          }
        }
      }
      if !asset.meta.migrationNotes.isEmpty {
        Text(asset.meta.migrationNotes.joined(separator: "\n")).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
      }
      if !issue.isEmpty {
        Text(issue).foregroundStyle(.secondary).textSelection(.enabled)
      } else if asset.collection == .prototypes, !linkedPages.isEmpty {
        PrototypeFeedbackView(library: library, prototype: asset, content: content, pages: linkedPages, onEdited: read)
      } else {
        OfflinePreview(html: content, linkedPages: linkedPages)
          .clipShape(.rect(cornerRadius: 10))
          .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.primary.opacity(0.09)) }
      }
      Spacer(minLength: 0)
      HStack {
        Button("在访达中显示", systemImage: "folder") {
          do { NSWorkspace.shared.activateFileViewerSelecting([try library.folder(asset)]) } catch {
            reportError(error.localizedDescription)
          }
        }
        if asset.collection == .prototypes {
          Button("在浏览器打开") {
            do { NSWorkspace.shared.open(try library.file(asset, "index.html")) } catch {
              reportError(error.localizedDescription)
            }
          }.disabled(!issue.isEmpty)
          Spacer()
          Button("移到废纸篓", systemImage: "trash", role: .destructive) { confirmTrash = true }
            .labelStyle(.iconOnly)
        }
      }.controlSize(.small)
    }
    .padding(.horizontal, 28).padding(.bottom, 20).frame(
      maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading
    )
    .onChange(of: filename, initial: true) { read() }
    .onChange(of: version) { read() }
    .confirmationDialog("将这个原型移到废纸篓？", isPresented: $confirmTrash) {
      Button("移到废纸篓", role: .destructive) {
        do {
          try FileManager.default.trashItem(at: library.folder(asset), resultingItemURL: nil)
        } catch { reportError(error.localizedDescription) }
      }
    }
    .sheet(isPresented: $bind) {
      PrototypeBindingView(library: library, document: asset, reportError: reportError)
    }
    .sheet(item: $analysis) { item in
      DesignAnalysisView(library: library, initialSource: item.source, codexArgument: item.argument)
    }
    .sheet(item: $modelAction) { action in
      ModelAssetView(library: library, asset: asset, action: action, saved: read)
    }
    .sheet(isPresented: $showDraft) {
      PrototypeDraftView(library: library, asset: asset, published: read)
    }
  }

  private func analyze(page: String?) {
    do {
      let source = try library.designAnalysis(for: asset, page: page)
      let argument = page.map { "prototype=\(asset.id), page=\($0)" } ?? "style=\(asset.id)"
      analysis = AnalysisRequest(source: source, argument: argument)
    } catch { reportError(error.localizedDescription) }
  }

  private func read() {
    do {
      if asset.collection == .prototypes {
        hasDraft = (try? library.draftDigest(asset)) != nil
        publishedPages = try library.pages(asset)
        let preview = try library.publishedPreview(asset)
        checks = preview.checks
        linkedPages = preview.html
        if let home = preview.html["index.html"] {
          content = home
          issue = ""
          return
        }
      }
      let url = try library.file(asset, filename)
      if !FileManager.default.fileExists(atPath: url.path) {
        issue =
          asset.collection == .prototypes
          ? ((asset.meta.missingResources ?? []).isEmpty
            ? (hasDraft ? "已有工作稿，检查交互后即可发布。" : "等待生成并发布原型。可在 Codex 中按 ID 继续：\(asset.id)")
            : "待补资源：" + (asset.meta.missingResources ?? []).joined(separator: "、") + "。原型 ID："
              + asset.id)
          : asset.collection == .docs ? "等待写入需求文档。可在 Codex 中按 ID 继续：\(asset.id)" : "当前资产没有此预览。"
        content = ""
      } else {
        let source = try library.text(asset, filename)
        if asset.collection == .docs, source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
          content = ""
          issue = "文档尚未填写内容。可在 Codex 中按 ID 继续：\(asset.id)"
          return
        }
        content =
          filename.hasSuffix(".md") ? try library.markdownPreview(source, for: asset) : source
        issue = ""
      }
    } catch { issue = error.localizedDescription }
  }
}

private struct PrototypeBindingView: View {
  let library: Library
  let document: Asset
  let reportError: (String) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var candidates: [Asset] = []
  @State private var chosen = ""
  @State private var loaded = false

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("绑定原型").font(.title2)
      Picker("原型", selection: $chosen) {
        Text("独立文档").tag("")
        ForEach(candidates) { Text($0.meta.name).tag($0.id) }
      }
      HStack {
        Button("取消") { dismiss() }
        Button("保存") {
          do {
            try library.bind(document, to: candidates.first { $0.id == chosen })
            dismiss()
          } catch { reportError(error.localizedDescription) }
        }.disabled(!loaded)
      }
    }.padding(24).frame(minWidth: 300)
      .onAppear {
        do {
          candidates = try library.list(.prototypes)
          chosen =
            candidates.contains(where: { $0.id == document.meta.prototype })
            ? document.meta.prototype ?? "" : ""
          loaded = true
        } catch { reportError(error.localizedDescription) }
      }
  }
}
