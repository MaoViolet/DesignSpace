import DesignLibrary
import SwiftUI
import UniformTypeIdentifiers

enum ReferenceImport: String, Identifiable {
  case style = "提取风格"
  case prototype = "复刻页面"

  var id: Self { self }
  var saveLabel: String { self == .style ? "保存为个人风格" : "保存为原型" }
}

struct ReferenceImportView: View {
  let library: Library
  let kind: ReferenceImport
  var initialFile: URL? = nil
  var initialTitle = ""
  var referenceURL: URL? = nil
  let created: (Asset) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var fromBrowser = false
  @State private var file: URL?
  @State private var tabs: [SharedBrowserTab] = []
  @State private var tabKey = ""
  @State private var title = ""
  @State private var issue = ""
  @State private var busy = false

  private var selectedTab: SharedBrowserTab? { tabs.first { $0.key == tabKey } }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(kind.rawValue).font(.title2.weight(.semibold))
      VStack(alignment: .leading, spacing: 12) {
        Picker("素材来源", selection: $fromBrowser) {
          Text("本地图片或 HTML").tag(false)
          Text("浏览器标签页").tag(true)
        }.pickerStyle(.segmented)
        if fromBrowser {
          HStack {
            Picker("已共享的标签页", selection: $tabKey) {
              Text("选择页面").tag("")
              ForEach(tabs, id: \.key) { Text($0.title).tag($0.key) }
            }
            Button("刷新列表", action: refreshTabs)
          }
          if let selectedTab {
            Text(selectedTab.url).lineLimit(2).textSelection(.enabled)
              .font(.caption).foregroundStyle(.secondary)
          } else if tabs.isEmpty {
            Text("在目标页面点开 DesignSpec 扩展，选择「共享此页给 Codex」，然后刷新列表。")
              .font(.callout).foregroundStyle(.secondary)
          }
        } else {
          HStack {
            Button("选择图片或 HTML…", action: chooseFile)
            if let file { Text(file.lastPathComponent).lineLimit(1).textSelection(.enabled) }
          }
        }
        TextField("名称", text: $title, prompt: Text("可选"))
      }.disabled(busy)
      if busy { ProgressView("正在采集和保存…").controlSize(.small) }
      if !issue.isEmpty { Text(issue).foregroundStyle(.red).textSelection(.enabled) }
      HStack {
        Spacer()
        Button("取消") { dismiss() }.keyboardShortcut(.cancelAction).disabled(busy)
        Button(kind.saveLabel, action: save).keyboardShortcut(.defaultAction)
          .disabled(busy || (fromBrowser ? selectedTab == nil : file == nil))
      }
    }
    .padding(24).frame(width: 530)
    .interactiveDismissDisabled(busy)
    .onAppear { file = initialFile; title = initialTitle }
    .onChange(of: fromBrowser) { if fromBrowser { refreshTabs() } else { issue = "" } }
  }

  private func chooseFile() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image, .html]
    panel.begin { result in
      guard result == .OK else { return }
      file = panel.url
      issue = ""
    }
  }

  private func refreshTabs() {
    do {
      tabs = try library.sharedBrowserTabs()
      if selectedTab == nil { tabKey = tabs.count == 1 ? tabs[0].key : "" }
      issue = ""
    } catch { issue = error.localizedDescription }
  }

  private func save() {
    let tab = fromBrowser ? selectedTab?.key : nil
    let source = fromBrowser ? nil : file
    let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let style = kind == .style
    let origin = source == initialFile ? referenceURL : nil
    let library = library
    busy = true
    issue = ""
    Task {
      defer { busy = false }
      do {
        let asset = try await Task.detached(priority: .userInitiated) {
          let scoped = source?.startAccessingSecurityScopedResource() == true
          defer { if scoped { source?.stopAccessingSecurityScopedResource() } }
          let capture = try tab.map { try library.captureBrowserTab($0) }
          return try library.importReference(
            capture: capture, localPath: source?.path, style: style, title: name.isEmpty ? nil : name,
            referenceURL: origin)
        }.value
        created(asset)
        dismiss()
      } catch { issue = error.localizedDescription }
    }
  }
}
