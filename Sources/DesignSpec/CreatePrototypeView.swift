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
  private var surface: Color {
    scheme == .light ? Color(red: 0.986, green: 0.981, blue: 0.972) : Color(white: 0.108)
  }

  var body: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 22) {
          Text("新建设计").font(.system(size: 26, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
          platformSection
          styleSection
          mixSection
          VStack(alignment: .leading, spacing: 9) {
            Text("设计需求").font(.headline)
            TextField("描述使用者、要展示的内容和需要完成的操作", text: $requirement, axis: .vertical)
              .lineLimit(4...9).padding(9).textFieldStyle(.plain)
              .background(.background, in: .rect(cornerRadius: 7))
              .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.secondary.opacity(0.25)) }
            TextField("设计名称（可选）", text: $title, prompt: Text("默认从需求取名"))
          }
          referencesSection
        }
        .disabled(saving)
        .frame(maxWidth: 860)
        .padding(.horizontal, 30).padding(.top, 30).padding(.bottom, 26)
        .frame(maxWidth: .infinity)
      }.background(surface)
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

  private var platformSection: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("目标平台").font(.headline)
      Picker("目标平台", selection: $platform) {
        ForEach(platforms, id: \.key) { Text($0.title).tag($0.key) }
      }.pickerStyle(.segmented).labelsHidden()
    }
  }

  private var styleSection: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("主风格").font(.headline)
        Spacer()
        Picker("风格范围", selection: $source) {
          ForEach(StyleSource.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.segmented).labelsHidden().fixedSize()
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
      }.fixedSize()
    }
  }

  private func styleCard(_ asset: Asset) -> some View {
    let selected = styleID == asset.id
    return Button {
      styleID = asset.id
    } label: {
      AssetCard(library: library, asset: asset, file: CoverFile(library: library, asset: asset))
        .padding(8)
        .frame(width: 190)
        .background(.background, in: .rect(cornerRadius: 10))
        .overlay {
          RoundedRectangle(cornerRadius: 10)
            .strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.19), lineWidth: selected ? 2 : 1)
        }
        .overlay(alignment: .topTrailing) {
          if selected {
            Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
              .foregroundStyle(.white, Color.accentColor).font(.system(size: 19)).padding(13)
              .accessibilityHidden(true)
          }
        }
    }
    .buttonStyle(.plain)
    .accessibilityLabel(asset.meta.name)
    .accessibilityAddTraits(selected ? .isSelected : [])
    .overlay(alignment: .topLeading) {
      Button { inspectedStyle = asset } label: {
        Image(systemName: "arrow.up.left.and.arrow.down.right")
          .frame(width: 25, height: 25).background(.regularMaterial, in: .circle)
      }
      .buttonStyle(.plain)
      .accessibilityLabel("放大预览 " + asset.meta.name)
      .padding(14)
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
      Text("混搭").font(.headline)
    }
    .padding(13)
    .background(.background, in: .rect(cornerRadius: 9))
    .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(.secondary.opacity(0.18)) }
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
      Text("参考资料").font(.headline)
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 10) {
          Button("选择图片或 HTML…", systemImage: "plus", action: chooseFiles)
          Button("粘贴截图", systemImage: "document.on.clipboard", action: pasteScreenshot)
        }
        Text("可将图片或 HTML 拖到这里。参考影响布局和内容，样式采用所选风格。")
          .font(.caption).foregroundStyle(.secondary)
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
      .background(dropTarget ? Color.accentColor.opacity(0.10) : Color.secondary.opacity(0.04), in: .rect(cornerRadius: 9))
      .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(.secondary.opacity(0.35), style: StrokeStyle(dash: [4, 4])) }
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
    .frame(maxWidth: 860)
    .padding(.horizontal, 30).padding(.vertical, 11)
    .frame(maxWidth: .infinity).background(surface)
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
