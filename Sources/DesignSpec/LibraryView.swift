import DesignLibrary
import SwiftUI
import UniformTypeIdentifiers

extension CollectionKind {
  fileprivate var symbol: String {
    switch self {
    case .styles: "swatchpalette"
    case .elements: "square.grid.2x2"
    case .inspirations: "bookmark"
    case .prototypes: "rectangle.3.group"
    case .docs, .templates: "doc.text"
    }
  }
}

struct LibraryView: View {
  let library: Library
  @State private var collection: CollectionKind? = .styles
  @State private var items: [Asset] = []
  @State private var selection: String?
  @State private var requestedPrototype: String?
  @State private var query = ""
  @State private var errorText = ""
  @State private var catalogWarning = ""
  @State private var showConnection = false
  @State private var showCreate = false
  @State private var version: Date?
  private let refresh = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

  private var selected: Asset? { items.first { $0.id == selection } }

  var body: some View {
    NavigationSplitView {
      List(selection: $collection) {
        Section("本地设计库") {
          ForEach(
            [CollectionKind.styles, .elements, .inspirations, .prototypes, .docs], id: \.self
          ) { kind in
            Label(kind.label, systemImage: kind.symbol).tag(kind)
          }
        }
      }
      .safeAreaInset(edge: .bottom) {
        VStack(alignment: .leading, spacing: 10) {
          Button("连接 Codex", systemImage: "link") { showConnection = true }
          Button("打开资产目录", systemImage: "folder") { NSWorkspace.shared.open(library.root) }
            .help(library.root.path)
        }
        .buttonStyle(.plain).padding().frame(maxWidth: .infinity, alignment: .leading)
      }
      .navigationSplitViewColumnWidth(min: 155, ideal: 178)
    } content: {
      List(items, selection: $selection) { asset in
        VStack(alignment: .leading, spacing: 5) {
          Text(asset.meta.name).font(.headline)
          if let note = asset.meta.subtitle ?? asset.meta.requirement {
            Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(2)
          }
        }.padding(.vertical, 5).tag(asset.id)
      }
      .overlay {
        if items.isEmpty {
          ContentUnavailableView(
            query.isEmpty ? "暂无\(collection?.label ?? "资产")" : "没有匹配项",
            systemImage: query.isEmpty ? "tray" : "magnifyingglass")
        }
      }
      .navigationTitle(collection?.label ?? "资产")
      .navigationSplitViewColumnWidth(min: 205, ideal: 250)
      .searchable(text: $query, placement: .toolbar, prompt: "搜索当前分类")
    } detail: {
      if let selected {
        AssetDetail(
          library: library, asset: selected, version: version,
          openPrototype: { id in
            requestedPrototype = id
            collection = .prototypes
          }, reportError: { errorText = $0 }
        )
        .id(selected.collection.rawValue + selected.id)
      } else {
        ContentUnavailableView("选择一项资产", systemImage: "sidebar.left")
      }
    }
    .toolbar {
      if collection == .prototypes || collection == .docs {
        Button(collection == .docs ? "新建文档" : "新建原型", systemImage: "plus") { showCreate = true }
      }
    }
    .sheet(isPresented: $showConnection) { ConnectionView(library: library) }
    .sheet(isPresented: $showCreate) {
      CreateAssetView(library: library, document: collection == .docs) { created in
        query = ""
        reload()
        selection = created.id
      }
    }
    .safeAreaInset(edge: .bottom) {
      if !errorText.isEmpty || !catalogWarning.isEmpty {
        HStack {
          Text(errorText.isEmpty ? catalogWarning : errorText).textSelection(.enabled)
          Spacer()
          if !errorText.isEmpty { Button("关闭") { errorText = "" } }
        }
        .padding(8).background(.regularMaterial)
      }
    }
    .onChange(of: collection, initial: true) { _, _ in
      query = ""
      selection = requestedPrototype
      requestedPrototype = nil
      reload()
    }
    .onChange(of: query) { reload() }
    .onChange(of: selection) { reload() }
    .onReceive(refresh) { _ in reload() }
    .frame(minWidth: 780, minHeight: 460)
  }

  private func reload() {
    do {
      let (assets, warnings) = try library.scan(collection ?? .styles, query: query)
      catalogWarning = warnings.joined(separator: "\n")
      if assets != items { items = assets }
      if !assets.contains(where: { $0.id == selection }) { selection = assets.first?.id }
      guard let selected else { return }
      let names: [String]
      switch selected.collection {
      case .styles: names = ["preview.html", "DESIGN.md"]
      case .inspirations: names = ["REFERENCE.md"]
      case .elements: names = ["preview.html", "ELEMENT.md"]
      case .prototypes: names = ["index.html"]
      case .docs: names = ["doc.md"]
      case .templates: names = ["template.md"]
      }
      version = try names.compactMap { name in
        let url = try library.file(selected, name)
        return (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
          .contentModificationDate
      }.max()
    } catch {
      items = []
      selection = nil
      catalogWarning = error.localizedDescription
    }
  }
}

private struct AssetDetail: View {
  let library: Library
  let asset: Asset
  let version: Date?
  let openPrototype: (String) -> Void
  let reportError: (String) -> Void
  @State private var showText = false
  @State private var confirmTrash = false
  @State private var bind = false
  @State private var content = ""
  @State private var linkedPages: [String: String] = [:]
  @State private var issue = ""
  @State private var checks: String?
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
        Picker("内容", selection: $showText) {
          Text("预览").tag(false)
          Text("使用说明").tag(true)
        }
        .labelsHidden().pickerStyle(.segmented).fixedSize()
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
        Button("绑定原型") { bind = true }
      }
      if asset.collection == .prototypes, issue.isEmpty {
        if let checks {
          DisclosureGroup("查看交互验证记录") { Text(checks).font(.callout).textSelection(.enabled) }
        } else {
          Text("尚无交互验证记录").font(.caption).foregroundStyle(.secondary)
        }
      }
      Divider()
      if !issue.isEmpty {
        Text(issue).foregroundStyle(.secondary).textSelection(.enabled)
      } else {
        OfflinePreview(html: content, linkedPages: linkedPages)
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
    .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
  }

  private func read() {
    do {
      if asset.collection == .prototypes {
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
            ? "等待生成并发布原型。可在 Codex 中按 ID 继续：\(asset.id)"
            : "待补资源：" + (asset.meta.missingResources ?? []).joined(separator: "、") + "。原型 ID："
              + asset.id)
          : asset.collection == .docs ? "等待写入需求文档。可在 Codex 中按 ID 继续：\(asset.id)" : "当前资产没有此预览。"
        content = ""
      } else {
        let source = try library.text(asset, filename)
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
