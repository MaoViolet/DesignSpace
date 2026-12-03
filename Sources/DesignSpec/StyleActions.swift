import DesignLibrary
import SwiftUI

private enum StyleAction: String, Identifiable {
  case compare = "比较风格"
  case copy = "复制到我的风格"
  case mix = "混搭另存"
  case edit = "编辑规范"
  var id: Self { self }
}

struct StyleActions: View {
  let library: Library
  let asset: Asset
  let isFavorite: Bool
  let toggleFavorite: () -> Void
  let openStyle: (String) -> Void
  let reportError: (String) -> Void
  @State private var action: StyleAction?
  @State private var trash = false

  var body: some View {
    HStack {
      if asset.collection == .elements {
        Button("套入风格") { action = .mix }
      } else {
        Button(
          isFavorite ? "取消收藏" : "收藏",
          systemImage: isFavorite ? "bookmark.fill" : "bookmark", action: toggleFavorite)
        Button("比较") { action = .compare }
        Button("混搭另存") { action = .mix }
        Menu("更多") {
          Button("复制到我的风格") { action = .copy }
          if asset.meta.isBuiltIn != true {
            Button("编辑规范") { action = .edit }
            Button("移到废纸篓", role: .destructive) { trash = true }
          }
        }.fixedSize()
      }
    }
    .sheet(item: $action) { choice in
      StyleSheet(library: library, asset: asset, action: choice, openStyle: openStyle)
    }
    .confirmationDialog("将「\(asset.meta.name)」移到废纸篓？", isPresented: $trash) {
      Button("移到废纸篓", role: .destructive) {
        do { try library.trashStyle(asset) } catch { reportError(error.localizedDescription) }
      }
    } message: {
      Text("已生成的原型可以继续预览。要再次使用这张卡的规范，可从废纸篓恢复。")
    }
  }
}

private struct StyleSheet: View {
  let library: Library
  let asset: Asset
  let action: StyleAction
  let openStyle: (String) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var styles: [Asset] = []
  @State private var elements: [Asset] = []
  @State private var baseID = ""
  @State private var otherID = ""
  @State private var elementID = ""
  @State private var title = ""
  @State private var design = ""
  @State private var initialDesign = ""
  @State private var error = ""
  @State private var loaded = false

  private var base: Asset? { styles.first { $0.id == baseID } }
  private var other: Asset? { styles.first { $0.id == otherID } }
  private var element: Asset? { elements.first { $0.id == elementID } }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(action.rawValue).font(.title2.weight(.semibold))
      if action == .compare {
        observedStylePicker
        if let other {
          HStack(spacing: 12) {
            StyleComparison(library: library, asset: asset)
            StyleComparison(library: library, asset: other)
          }
        }
      } else if action == .edit {
        Text("名称、slug、平台和色板由卡片管理，可在下方编辑其他规范。")
          .font(.caption).foregroundStyle(.secondary)
        TextEditor(text: $design).font(.body.monospaced()).border(.separator)
          .accessibilityLabel("风格规范 Markdown")
      } else {
        if asset.collection == .elements {
          Picker("基础风格", selection: $baseID) {
            ForEach(styles) { Text($0.meta.name).tag($0.id) }
          }
        }
        if action == .mix {
          observedStylePicker
          if asset.collection == .styles {
            Picker("套入元素", selection: $elementID) {
              Text("不添加").tag("")
              ForEach(elements) { Text($0.meta.name).tag($0.id) }
            }
          }
        }
        TextField("新卡名称", text: $title)
      }
      if !error.isEmpty { Text(error).foregroundStyle(.red).textSelection(.enabled) }
      HStack {
        Spacer()
        Button(action == .compare ? "完成" : "取消") { dismiss() }.keyboardShortcut(.cancelAction)
        if action != .compare {
          Button(action == .edit ? "保存规范" : "保存新卡", action: save)
            .keyboardShortcut(.defaultAction)
            .disabled(
              !loaded || (action == .edit ? design.isEmpty : title.isEmpty || base == nil)
                || (action == .mix && other == nil && element == nil))
        }
      }
    }
    .padding(24)
    .frame(
      minWidth: action == .compare ? 660 : 440,
      minHeight: action == .compare ? 460 : action == .edit ? 400 : nil
    )
    .onAppear {
      do {
        styles = try library.list(.styles)
        baseID = asset.collection == .styles ? asset.id : styles.first?.id ?? ""
        title = asset.meta.name + (action == .copy ? " 副本" : " 混搭")
        if action == .compare { otherID = styles.first { $0.id != asset.id }?.id ?? "" }
        if action == .mix {
          elements = try library.list(.elements)
          if asset.collection == .elements { elementID = asset.id }
        }
        if action == .edit {
          initialDesign = try library.text(asset, "DESIGN.md")
          design = initialDesign
        }
        loaded = true
      } catch { self.error = error.localizedDescription }
    }
    .onChange(of: baseID) { _, id in
      if action == .mix, otherID == id { otherID = "" }
    }
  }

  private var observedStylePicker: some View {
    Picker(action == .compare ? "对照风格" : "配色来源", selection: $otherID) {
      if action == .mix { Text("沿用基础风格").tag("") }
      ForEach(styles.filter { $0.id != baseID }) { Text($0.meta.name).tag($0.id) }
    }
  }

  private func save() {
    do {
      if action == .edit {
        try library.refineStyle(asset, design: design, original: initialDesign)
        dismiss()
      } else if let base {
        let saved = try library.saveStyle(base, name: title, paletteFrom: other, element: element)
        dismiss()
        openStyle(saved.id)
      }
    } catch { self.error = error.localizedDescription }
  }
}

private struct StyleComparison: View {
  let library: Library
  let asset: Asset
  @State private var preview = ""
  @State private var error = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(asset.meta.name).font(.headline)
      Text((asset.meta.palette ?? []).joined(separator: "  ")).font(.caption.monospaced())
        .foregroundStyle(.secondary).textSelection(.enabled)
      if error.isEmpty {
        OfflinePreview(html: preview)
      } else {
        Text(error).foregroundStyle(.secondary)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .task(id: asset.id) {
      do {
        preview = try library.text(asset, "preview.html")
        error = ""
      } catch { self.error = error.localizedDescription }
    }
  }
}
