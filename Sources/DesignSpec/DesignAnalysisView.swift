import DesignLibrary
import SwiftUI
import UniformTypeIdentifiers

struct DesignAnalysisView: View {
  let library: Library
  var initialSource: DesignAnalysis?
  var codexArgument: String?
  var allowStyleExtraction = false
  @Environment(\.dismiss) private var dismiss
  @State private var selected: DesignAnalysis?
  @State private var image: DesignImage?
  @State private var html: String?
  @State private var focus = ""
  @State private var styleTitle = ""
  @State private var output = ""
  @State private var status = ""
  @State private var busy = false
  @State private var copied = false

  private var source: DesignAnalysis? { selected ?? initialSource }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("解读设计").font(.title2.weight(.semibold))
      HStack {
        if let source { Text(source.title).lineLimit(1).textSelection(.enabled) }
        Spacer()
        if initialSource == nil {
          Button("选择截图…", action: choose)
        }
      }
      if let html {
        OfflinePreview(html: html, allowsSnapshotScripts: true, onSnapshot: record)
          .frame(height: 260).clipShape(.rect(cornerRadius: 8))
      } else if let image, let preview = NSImage(data: image.png) {
        Image(nsImage: preview).resizable().scaledToFit().frame(maxWidth: 610, maxHeight: 260)
          .accessibilityLabel(source?.title ?? "参考截图")
      }
      TextField("希望关注什么", text: $focus, prompt: Text("可选，如信息层级和状态提示"))
      Text(modelDestinationLabel()).font(.caption).foregroundStyle(.secondary)
      HStack {
        Button(copied ? "已复制给 Codex" : "复制解读任务给 Codex", action: copyForCodex)
          .disabled(source == nil || busy)
        Button("用已配置模型解读") { run(extract: false) }.disabled(image == nil || busy)
      }
      if image != nil, initialSource == nil || allowStyleExtraction {
        HStack {
          TextField("风格名称", text: $styleTitle, prompt: Text("可选"))
          Button("用模型提取风格") { run(extract: true) }.disabled(busy)
        }
      }
      if busy { ProgressView("模型正在处理…").controlSize(.small) }
      if !status.isEmpty { Text(status).textSelection(.enabled) }
      if !output.isEmpty {
        ScrollView { Text(output).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
          .frame(minHeight: 130, maxHeight: 240)
      }
      HStack {
        Spacer()
        Button("完成") { dismiss() }.keyboardShortcut(.cancelAction).disabled(busy)
      }
    }
    .padding(24).frame(width: 660)
    .onAppear { if let initialSource { prepare(initialSource) } }
    .interactiveDismissDisabled(busy)
  }

  private func choose() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image]
    panel.begin { response in
      guard response == .OK, let url = panel.url else { return }
      let item = DesignAnalysis(title: url.lastPathComponent, file: url)
      selected = item
      prepare(item)
    }
  }

  private func prepare(_ item: DesignAnalysis) {
    image = nil
    html = nil
    status = ""
    output = ""
    copied = false
    do {
      if item.isHTML { html = try String(contentsOf: item.file, encoding: .utf8) }
      else { image = try DesignImage(file: item.file) }
    } catch { status = error.localizedDescription }
  }

  private func record(_ snapshot: NSImage) {
    do {
      guard let bytes = snapshot.tiffRepresentation else { throw LibraryIssue("无法截取页面预览。") }
      image = try DesignImage(bytes: bytes)
    } catch { status = error.localizedDescription }
  }

  private func copyForCodex() {
    guard let source else { return }
    let argument = codexArgument ?? "file=\(source.file.path)"
    NSPasteboard.general.clearContents()
    copied = NSPasteboard.general.setString(
      "请通过 DesignSpec 的 analyze_design 解读我选的材料（\(argument)）。\n\(source.prompt(focus: focus))",
      forType: .string)
  }

  private func run(extract: Bool) {
    guard let source, let image else { return }
    busy = true
    status = ""
    output = ""
    let name = styleTitle.trimmingCharacters(in: .whitespacesAndNewlines)
    let prompt = extract
      ? """
        综合截图可见的层级、色彩、字重、间距和组件，提炼可复用的设计规范。
        输出中文 Markdown 正文，写明适用条件。只依据图片所支持的内容，避免编造字体名称和业务规则。
        \(focus)
        """
      : source.prompt(focus: focus)
    Task {
      defer { busy = false }
      do {
        let client = try ModelSettings.client()
        let result = try await client.complete(prompt, images: [image])
        if extract {
          let card = try library.importReference(
            capture: nil, localPath: source.file.path, style: true,
            title: name.isEmpty ? source.title : name, extractedRules: try modelArtifact(result))
          status = "已保存到「我的风格」 · " + card.meta.name
        }
        output = result
      } catch { status = error.localizedDescription }
    }
  }
}
