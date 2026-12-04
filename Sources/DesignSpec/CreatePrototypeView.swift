import DesignLibrary
import SwiftUI
import UniformTypeIdentifiers

struct CreatePrototypeView: View {
  let library: Library
  @Binding var saving: Bool
  let created: (Asset) -> Void
  @Environment(\.colorScheme) private var scheme
  @State private var styles: [Asset] = []
  @State private var personalStyles = Set<String>()
  @State private var elements: [Asset] = []
  @State private var source: StyleSource = .personal
  @State private var platform = "web"
  @State private var styleID = ""
  @State private var inspectedStyle: Asset?
  @State private var title = ""
  @State private var requirement = ""
  @State private var mixing = false
  @State private var mixSelection: [String: String] = [:]
  @State private var mixNote = ""
  @State private var attachments: [Attachment] = []
  @State private var dropTarget = false
  @State private var issue = ""

  private enum StyleSource: String, CaseIterable { case personal = "我的风格", library = "全部风格" }

  private struct Attachment: Identifiable {
    let id = UUID()
    let name: String
    var file: URL?
    var image: DesignImage?
  }

  private let platforms = CollectionKind.styles.filters.dropFirst()
  private let parts = [
    (key: "palette", title: "配色"), (key: "font", title: "字体"), (key: "icon", title: "图标"),
    (key: "component", title: "组件"), (key: "motion", title: "动效"),
  ]
  private var canCreate: Bool {
    !saving && !styleID.isEmpty && !requirement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
  private var scopedStyles: [Asset] {
    source == .personal ? styles.filter { personalStyles.contains($0.id) } : styles
  }
  private var platformStyles: [Asset] { scopedStyles.filter { $0.meta.platform == platform } }
  private var borrowedStyle: Asset? {
    styles.first { $0.id == styleID && $0.meta.platform != platform }
  }
  private let workspaceWidth: CGFloat = 770
  private let accent = Color(red: 0.19, green: 0.35, blue: 0.31)
  private var selectionInk: Color { scheme == .light ? accent : Color(red: 0.64, green: 0.81, blue: 0.74) }
  private var paper: Color { scheme == .light ? .white : Color(white: 0.09) }
  private var panel: Color {
    scheme == .light ? Color(red: 0.969, green: 0.957, blue: 0.934) : Color(white: 0.15)
  }
  private var hairline: Color { Color.primary.opacity(0.12) }

  var body: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 23) {
          Text("新建设计").font(.system(size: 25, weight: .semibold)).accessibilityAddTraits(.isHeader)
          deliveryOverview
          platformSection
          styleSection
          mixSection
          requirementSection
          referencesSection
        }
        .disabled(saving)
        .frame(maxWidth: workspaceWidth)
        .padding(.horizontal, 28).padding(.top, 42).padding(.bottom, 24)
        .frame(maxWidth: .infinity)
      }.background(paper)
      Divider()
      actions
    }
    .onAppear(perform: load)
    .onChange(of: platform) { choosePlatformStyle() }
    .onChange(of: source) { if borrowedStyle == nil { choosePlatformStyle() } }
    .onChange(of: styleID) {
      if mixSelection["palette"] == "style/" + styleID { mixSelection["palette"] = "" }
    }
    .sheet(item: $inspectedStyle) { style in
      VStack(alignment: .leading, spacing: 14) {
        AssetCard(library: library, asset: style, file: CoverFile(library: library, asset: style))
        HStack {
          Spacer()
          Button("关闭") { inspectedStyle = nil }.keyboardShortcut(.cancelAction)
          Button("使用此风格") { styleID = style.id; inspectedStyle = nil }.buttonStyle(.borderedProminent)
        }
      }.padding(18).frame(width: 680)
    }
  }

  private var deliveryOverview: some View {
    HStack(alignment: .top, spacing: 18) {
      deliveryItem("交给 Codex", "复制任务，在 Codex 中继续制作。", symbol: "terminal")
      deliveryItem("在 App 内生成", "工作稿会保存在「我的设计」，预览后可发布。", symbol: "macwindow")
    }
    .padding(.horizontal, 17).padding(.vertical, 15)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(panel, in: .rect(cornerRadius: 12))
  }

  private func deliveryItem(_ title: String, _ detail: String, symbol: String) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      Image(systemName: symbol).font(.system(size: 15, weight: .medium))
        .foregroundStyle(selectionInk).frame(width: 30, height: 29)
        .background(paper, in: .rect(cornerRadius: 7)).accessibilityHidden(true)
      Text(title).font(.system(size: 13, weight: .semibold))
      Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }

  private var platformSection: some View {
    VStack(alignment: .leading, spacing: 9) {
      Text("目标平台").font(.headline).accessibilityAddTraits(.isHeader)
      HStack(spacing: 7) {
        ForEach(platforms, id: \.key) { entry in
          let selected = platform == entry.key
          Button { platform = entry.key } label: {
            Label(entry.title, systemImage: entry.key == "web" ? "globe" : entry.key == "app" ? "iphone" : "square.grid.2x2")
              .font(.system(size: 13, weight: selected ? .semibold : .medium))
              .foregroundStyle(selected ? selectionInk : Color.secondary)
              .frame(maxWidth: .infinity, minHeight: 34)
              .background(selected ? panel : paper, in: .rect(cornerRadius: 7))
              .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(selected ? selectionInk.opacity(0.28) : hairline) }
              .contentShape(.rect)
          }
          .buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
        }
      }
    }
  }

  private var styleSection: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: .firstTextBaseline) {
        Text("主风格").font(.headline).accessibilityAddTraits(.isHeader)
        Spacer()
        Menu {
          ForEach(StyleSource.allCases, id: \.self) { item in
            Button(item.rawValue, systemImage: item == source ? "checkmark" : "tray") { source = item }
          }
        } label: {
          Label(source.rawValue + " · \(platformStyles.count) 张", systemImage: "line.3.horizontal.decrease")
        }.menuStyle(.borderlessButton).fixedSize().accessibilityLabel("风格范围：" + source.rawValue)
      }
      if platformStyles.isEmpty, borrowedStyle == nil {
        Text("当前范围内暂无这个平台的风格。").font(.callout).foregroundStyle(.secondary)
      } else {
        ScrollView(.horizontal) {
          LazyHStack(alignment: .top, spacing: 12) {
            ForEach(platformStyles) { styleCard($0) }
            if let borrowedStyle { styleCard(borrowedStyle) }
          }.padding(2)
        }
        .scrollIndicators(.automatic)
      }
      Menu("借用其他平台风格") {
        ForEach(platforms.filter { $0.key != platform }, id: \.key) { entry in
          Menu(entry.title) {
            ForEach(styles.filter { $0.meta.platform == entry.key }) { style in
              Button(style.meta.name) { styleID = style.id }
            }
          }
        }
      }.menuStyle(.borderlessButton).fixedSize()
    }
  }

  private func styleCard(_ asset: Asset) -> some View {
    let selected = styleID == asset.id
    return Button {
      styleID = asset.id
    } label: {
      VStack(alignment: .leading, spacing: 7) {
        AssetCard(
          library: library, asset: asset, file: CoverFile(library: library, asset: asset),
          showsCaption: false
        )
        .overlay {
          if selected { RoundedRectangle(cornerRadius: 10).strokeBorder(selectionInk, lineWidth: 1.5) }
        }
        .overlay(alignment: .topLeading) {
          if selected {
            Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
              .foregroundStyle(.white, accent).font(.system(size: 17)).padding(8)
              .accessibilityHidden(true)
          }
        }
        Text(asset.meta.name).font(.system(size: 12, weight: selected ? .semibold : .medium))
          .lineLimit(1).padding(.horizontal, 2)
      }.frame(width: 177, alignment: .leading)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(asset.meta.name)
    .accessibilityAddTraits(selected ? .isSelected : [])
    .overlay(alignment: .topTrailing) {
      Button { inspectedStyle = asset } label: {
        Image(systemName: "arrow.up.left.and.arrow.down.right")
          .frame(width: 25, height: 25).background(.regularMaterial, in: .circle)
      }
      .buttonStyle(.plain)
      .accessibilityLabel("放大预览 " + asset.meta.name)
      .padding(7)
    }
  }

  private var mixSection: some View {
    DisclosureGroup(isExpanded: $mixing) {
      Form {
        ForEach(parts, id: \.key) { part in
          Picker(part.title, selection: Binding(
            get: { mixSelection[part.key] ?? "" }, set: { mixSelection[part.key] = $0 })
          ) {
            Text("沿用主风格").tag("")
            ForEach(mixOptions(part.key), id: \.self) { choice in
              Text(choice.name).tag(choice.id)
            }
          }
        }
        TextField("额外说明（可选）", text: $mixNote)
      }.padding(.top, 9)
    } label: {
      HStack(spacing: 7) {
        Text("混搭").font(.subheadline.weight(.semibold))
        if !mixing {
          Text(mixSelection.values.contains { !$0.isEmpty } || !mixNote.isEmpty ? "已设置" : "调整主风格的局部元素（可选）")
            .font(.caption).foregroundStyle(.secondary)
        }
      }
    }
    .padding(11)
    .background(panel, in: .rect(cornerRadius: 8))
  }

  private var requirementSection: some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack {
        Text("设计需求").font(.headline).accessibilityAddTraits(.isHeader)
        Spacer()
        TextField("设计名称（可选）", text: $title, prompt: Text("默认从需求取名"))
          .font(.caption).frame(width: 158)
      }
      TextField("描述使用者、要展示的内容和需要完成的操作", text: $requirement, axis: .vertical)
        .lineLimit(5...10).padding(11).textFieldStyle(.plain)
        .background(paper, in: .rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(hairline) }
    }
  }

  private struct MixOption: Hashable {
    let id: String
    let name: String
  }

  private func mixOptions(_ kind: String) -> [MixOption] {
    let materials = elements.filter { $0.meta.kind == kind }.map {
      MixOption(id: "element/" + $0.id, name: $0.meta.name)
    }
    guard kind == "palette" else { return materials }
    return styles.filter { $0.id != styleID && $0.meta.palette?.isEmpty == false }.map {
      MixOption(id: "style/" + $0.id, name: $0.meta.name + "（风格色板）")
    } + materials
  }

  private var referencesSection: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("参考资料").font(.headline).accessibilityAddTraits(.isHeader)
        Spacer()
        Text("图片或 HTML · 可直接拖入").font(.caption).foregroundStyle(.secondary)
      }
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 10) {
          Button("选择图片或 HTML…", systemImage: "plus", action: chooseFiles)
          Button("粘贴截图", systemImage: "document.on.clipboard", action: pasteScreenshot)
        }
        ForEach(attachments) { entry in
          HStack {
            Text(entry.name).lineLimit(1)
            Spacer()
            Button { attachments.removeAll { $0.id == entry.id } } label: {
              Image(systemName: "xmark").frame(width: 21, height: 20)
            }.buttonStyle(.plain).accessibilityLabel("移除 " + entry.name)
          }.padding(.top, 2)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(14)
      .background(dropTarget ? selectionInk.opacity(0.10) : panel.opacity(0.45), in: .rect(cornerRadius: 9))
      .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(hairline, style: StrokeStyle(dash: [4, 4])) }
      .dropDestination(for: URL.self) { urls, _ in
        !saving && addFiles(urls)
      } isTargeted: { dropTarget = $0 }
      .focusable()
      .onPasteCommand(of: [.image]) { _ in if !saving { pasteScreenshot() } }
    }
  }

  private var actions: some View {
    VStack(alignment: .leading, spacing: 8) {
      if !issue.isEmpty { Text(issue).foregroundStyle(.red).textSelection(.enabled) }
      ViewThatFits(in: .horizontal) {
        HStack {
          modelStatus
          Spacer()
          generationButtons
        }
        VStack(alignment: .trailing, spacing: 9) {
          modelStatus.frame(maxWidth: .infinity, alignment: .leading)
          generationButtons
        }
      }
    }
    .frame(maxWidth: workspaceWidth)
    .padding(.horizontal, 28).padding(.vertical, 11)
    .frame(maxWidth: .infinity).background(paper)
  }

  private var modelStatus: some View {
    Group {
      if saving { ProgressView("正在生成…").controlSize(.small) }
      else { Text(modelDestinationLabel()).font(.caption).foregroundStyle(.secondary) }
    }
  }

  private var generationButtons: some View {
    HStack(spacing: 9) {
      Button("用已配置模型生成") { save(useModel: true) }
      Button("创建并复制给 Codex") { save(useModel: false) }
        .keyboardShortcut(.return, modifiers: .command)
        .buttonStyle(.borderedProminent)
        .tint(accent)
    }.disabled(!canCreate).fixedSize()
  }

  private func load() {
    do {
      styles = try library.list(.styles)
      personalStyles = Set(try library.list(.styles, scope: "mine").map(\.id))
      elements = try library.list(.elements)
      choosePlatformStyle()
    } catch { issue = error.localizedDescription }
  }

  private func choosePlatformStyle() {
    if !platformStyles.contains(where: { $0.id == styleID }) {
      styleID = platformStyles.first?.id ?? ""
    }
  }

  private func chooseFiles() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image, .html]
    panel.allowsMultipleSelection = true
    panel.begin { result in
      if result == .OK { _ = addFiles(panel.urls) }
    }
  }

  private func addFiles(_ urls: [URL]) -> Bool {
    var accepted = false
    issue = ""
    for url in urls {
      guard url.isFileURL,
        let type = UTType(filenameExtension: url.pathExtension),
        type.conforms(to: .image) || type.conforms(to: .html)
      else {
        issue = "请选择本地图片或 HTML。"
        continue
      }
      if !attachments.contains(where: { $0.file == url }) {
        attachments.append(Attachment(name: url.lastPathComponent, file: url))
      }
      accepted = true
    }
    return accepted
  }

  private func pasteScreenshot() {
    do {
      guard let image = NSImage(pasteboard: .general), let bytes = image.tiffRepresentation else {
        throw LibraryIssue("剪贴板中没有可读取的截图。")
      }
      attachments.append(Attachment(
        name: "截图-\(attachments.count + 1).png", image: try DesignImage(bytes: bytes)))
      issue = ""
    } catch { issue = error.localizedDescription }
  }

  private func save(useModel: Bool) {
    guard canCreate else { return }
    saving = true
    issue = ""
    Task {
      defer { saving = false }
      do {
        let style = try library.find(.styles, styleID)
        let client = useModel ? try ModelSettings.client() : nil
        let temporary = FileManager.default.temporaryDirectory
          .appendingPathComponent("designspec-reference-" + UUID().uuidString)
        let scoped = attachments.compactMap(\.file).filter { $0.startAccessingSecurityScopedResource() }
        defer {
          scoped.forEach { $0.stopAccessingSecurityScopedResource() }
          try? FileManager.default.removeItem(at: temporary)
        }
        var references: [URL] = []
        var images: [DesignImage] = []
        var material: [String] = []
        for entry in attachments {
          if let image = entry.image {
            try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
            let file = temporary.appendingPathComponent(entry.id.uuidString + "-" + entry.name)
            try image.png.write(to: file, options: .atomic)
            references.append(file)
            if client != nil { images.append(image) }
          } else if let file = entry.file {
            references.append(file)
            if client != nil {
              if ["html", "htm"].contains(file.pathExtension.lowercased()) {
                material.append("所选参考 HTML：\n" + (try modelTextFile(file)))
              } else {
                images.append(try DesignImage(file: file))
              }
            }
          }
        }
        var mixInstructions: [String] = []
        for part in parts {
          guard let selection = mixSelection[part.key], !selection.isEmpty else { continue }
          if selection.hasPrefix("style/") {
            let other = try library.find(.styles, String(selection.dropFirst("style/".count)))
            guard other.id != style.id else { continue }
            mixInstructions.append("\(part.title)采用 \(other.meta.name) [\(other.id)] 的色板：\((other.meta.palette ?? []).joined(separator: "、"))。")
          } else {
            let element = try library.find(.elements, String(selection.dropFirst("element/".count)))
            let guide = try library.requiredFile(element, "ELEMENT.md")
            references.append(guide)
            mixInstructions.append("\(part.title)采用 \(element.meta.name) [\(element.id)]。")
            if client != nil { material.append("\(part.title)参考：\n" + (try modelTextFile(guide))) }
          }
        }
        let note = mixNote.trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty { mixInstructions.append(note) }
        let mix = mixInstructions.joined(separator: "\n")
        var html: String?
        if let client {
          material.insert(
            "主风格规范：\n" + (try modelTextFile(library.requiredFile(style, "DESIGN.md"))), at: 0)
          html = try modelArtifact(await client.complete(
            "为\(platform)平台制作原型。标题：\(title)。需求：\(requirement)。混搭仅用于相应部分：\(mix)。\n" + modelHTMLInstructions,
            material: material.joined(separator: "\n\n"), images: images))
        }
        let asset = try library.createPrototype(
          requirement: requirement, style: style, title: title, mix: mix.isEmpty ? nil : mix,
          platform: platform, references: references, generatedHTML: html)
        if !useModel {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(
            "请用 DesignSpec 的 get_prototype 读取 \(asset.id)，按主风格和指定混搭制作。参考文件里有已选的版式或素材，完成后离线验证再发布。",
            forType: .string)
        }
        created(asset)
      } catch { issue = error.localizedDescription }
    }
  }
}
