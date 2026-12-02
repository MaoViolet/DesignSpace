import DesignLibrary
import SwiftUI

extension CollectionKind {
  var title: String {
    switch self {
    case .styles: "风格库"
    case .elements: "元素库"
    case .inspirations: "灵感库"
    case .prototypes: "我的原型"
    case .docs, .templates: label
    }
  }

  var symbol: String {
    switch self {
    case .styles: "swatchpalette"
    case .elements: "square.grid.2x2"
    case .inspirations: "bookmark"
    case .prototypes: "macwindow.on.rectangle"
    case .docs: "doc.text"
    case .templates: "doc.on.doc"
    }
  }

  var filters: [(key: String, title: String)] {
    switch self {
    case .styles: [("", "全部"), ("web", "网页"), ("app", "App"), ("miniapp", "小程序")]
    case .elements:
      [
        ("", "全部"), ("component", "组件"), ("motion", "动效"), ("icon", "图标"), ("palette", "配色"),
        ("font", "字体"),
      ]
    default: []
    }
  }
}

struct LibraryView: View {
  let library: Library
  @Environment(\.colorScheme) private var scheme
  @State private var collection: CollectionKind = .styles
  @State private var items: [Asset] = []
  @State private var selection: String?
  @State private var query = ""
  @State private var filter = ""
  @State private var errorText = ""
  @State private var catalogWarning = ""
  @State private var showConnection = false
  @State private var showCreate = false
  @State private var version: Date?
  @State private var covers: [String: CoverFile] = [:]
  @FocusState private var searching: Bool
  private let refresh = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

  private var selected: Asset? { items.first { $0.id == selection } }

  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 26) {
        HStack(spacing: 8) {
          Image(systemName: "square.3.layers.3d")
            .font(.system(size: 21, weight: .medium)).accessibilityHidden(true)
          Text("DesignSpec").font(.system(size: 20, weight: .semibold)).tracking(-0.7)
        }.padding(.horizontal, 9)
        sidebarGroup("参考资料", [.inspirations, .styles, .elements])
        sidebarGroup("工作区", [.prototypes, .docs, .templates])
        Spacer()
        VStack(alignment: .leading, spacing: 5) {
          Divider().padding(.bottom, 7)
          Button {
            showConnection = true
          } label: {
            sidebarLabel("连接 Codex", "link")
          }
          Button {
            NSWorkspace.shared.open(library.root)
          } label: {
            sidebarLabel("打开资产目录", "folder")
          }
          .help(library.root.path)
        }
      }
      .buttonStyle(.plain)
      .padding(.top, 48).padding(.bottom, 14).padding(.horizontal, 13).frame(width: 184)
      .background(
        scheme == .light ? Color(red: 0.96, green: 0.956, blue: 0.945) : Color(white: 0.115))
      Divider()
      VStack(alignment: .leading, spacing: 0) {
        if let selected {
          Button {
            selection = nil
          } label: {
            Label("返回" + collection.title, systemImage: "chevron.left")
          }
          .buttonStyle(.plain).foregroundStyle(.secondary)
          .keyboardShortcut("[", modifiers: .command)
          .padding(.horizontal, 28).padding(.top, 26).padding(.bottom, 16)
          AssetDetail(
            library: library, asset: selected, version: version,
            openPrototype: { navigate(to: .prototypes, id: $0) }, reportError: { errorText = $0 }
          ).id(selected.collection.rawValue + selected.id)
        } else {
          galleryHeader
          Divider()
          if items.isEmpty {
            ContentUnavailableView {
              Label(
                query.isEmpty && filter.isEmpty ? "暂无" + collection.label : "没有匹配项",
                systemImage: query.isEmpty && filter.isEmpty ? collection.symbol : "magnifyingglass"
              )
            } actions: {
              if !query.isEmpty || !filter.isEmpty {
                Button("清除筛选与搜索") {
                  query = ""
                  filter = ""
                }
              }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
          } else {
            ScrollView {
              VStack(alignment: .leading, spacing: 30) {
                if collection == .styles {
                  shelf("内置风格", items.filter { $0.meta.isBuiltIn == true })
                  shelf("我的风格", items.filter { $0.meta.isBuiltIn != true })
                } else {
                  shelf(nil, items)
                }
              }.padding(.horizontal, 26).padding(.vertical, 22)
            }.id(collection).frame(maxWidth: .infinity, maxHeight: .infinity)
          }
        }
        if !errorText.isEmpty || !catalogWarning.isEmpty {
          HStack {
            Text(errorText.isEmpty ? catalogWarning : errorText).textSelection(.enabled)
            Spacer()
            if !errorText.isEmpty { Button("关闭") { errorText = "" } }
          }.padding(8).background(.regularMaterial)
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(scheme == .light ? Color.white : Color(white: 0.085))
    }
    .ignoresSafeArea(.container, edges: .top)
    .frame(minWidth: 780, minHeight: 470)
    .sheet(isPresented: $showConnection) { ConnectionView(library: library) }
    .sheet(isPresented: $showCreate) {
      CreateAssetView(library: library, document: collection == .docs) { asset in
        navigate(to: asset.collection, id: asset.id)
      }
    }
    .onAppear { reload() }
    .onChange(of: query) { reload() }
    .onChange(of: filter) { reload() }
    .onChange(of: selection) { reload() }
    .onReceive(refresh) { _ in reload() }
  }

  private var galleryHeader: some View {
    VStack(alignment: .leading, spacing: 17) {
      HStack(spacing: 10) {
        Text(collection.title).font(.system(size: 24, weight: .semibold))
        Spacer()
        HStack(spacing: 7) {
          Button {
            searching = true
          } label: {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
          }.buttonStyle(.plain).keyboardShortcut("f", modifiers: .command)
            .accessibilityLabel("搜索" + collection.title)
          TextField("搜索" + collection.title, text: $query)
            .textFieldStyle(.plain).focused($searching)
          if !query.isEmpty {
            Button {
              query = ""
            } label: {
              Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("清除搜索")
          }
        }.padding(.horizontal, 10).frame(width: 170, height: 29)
          .background(.primary.opacity(0.045), in: .capsule)
          .overlay { Capsule().strokeBorder(searching ? Color.accentColor : .clear) }
        if collection == .prototypes || collection == .docs {
          Button(collection == .docs ? "新建文档" : "新建原型", systemImage: "plus") {
            showCreate = true
          }.controlSize(.regular)
        }
      }
      if !collection.filters.isEmpty {
        HStack(spacing: 5) {
          ForEach(collection.filters, id: \.key) { option in
            Button {
              filter = option.key
            } label: {
              Text(option.title).font(
                .system(size: 12, weight: filter == option.key ? .semibold : .regular)
              )
              .padding(.horizontal, 12).frame(height: 25)
              .background(
                filter == option.key ? Color.primary.opacity(0.085) : .clear, in: .capsule
              )
              .contentShape(.capsule)
            }.buttonStyle(.plain)
              .accessibilityAddTraits(filter == option.key ? .isSelected : [])
          }
        }
      }
    }.padding(.horizontal, 26).padding(.top, 27).padding(.bottom, 16)
  }

  @ViewBuilder private func shelf(_ title: String?, _ assets: [Asset]) -> some View {
    if !assets.isEmpty {
      VStack(alignment: .leading, spacing: 12) {
        if let title {
          HStack(spacing: 7) {
            Text(title).font(.system(size: 14, weight: .semibold))
            Text(String(assets.count)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
          }
        }
        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: 230), spacing: 17)], alignment: .leading,
          spacing: 20
        ) {
          ForEach(assets) { asset in
            Button {
              selection = asset.id
            } label: {
              AssetCard(library: library, asset: asset, file: covers[asset.id])
            }.buttonStyle(.plain)
              .accessibilityLabel(
                [asset.meta.name, asset.meta.subtitle ?? asset.meta.requirement].compactMap { $0 }
                  .joined(separator: "，"))
          }
        }
      }
    }
  }

  private func sidebarGroup(_ title: String, _ kinds: [CollectionKind]) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
        .padding(.leading, 11).padding(.bottom, 4)
      ForEach(kinds, id: \.self) { kind in
        Button {
          navigate(to: kind)
        } label: {
          sidebarLabel(kind.title, kind.symbol)
            .background(
              collection == kind ? Color.primary.opacity(0.075) : .clear,
              in: .rect(cornerRadius: 7))
        }.accessibilityAddTraits(collection == kind ? .isSelected : [])
      }
    }
  }

  private func sidebarLabel(_ title: String, _ symbol: String) -> some View {
    HStack(spacing: 10) {
      Image(systemName: symbol).frame(width: 18)
      Text(title)
    }.font(.system(size: 13)).padding(.horizontal, 11).frame(
      maxWidth: .infinity, minHeight: 32, alignment: .leading
    )
    .contentShape(.rect)
  }

  private func navigate(to kind: CollectionKind, id: String? = nil) {
    collection = kind
    selection = id
    query = ""
    filter = ""
    searching = false
    reload()
  }

  private func reload() {
    do {
      let (assets, warnings) = try library.scan(
        collection, query: query,
        platform: collection == .styles && !filter.isEmpty ? filter : nil,
        kind: collection == .elements && !filter.isEmpty ? filter : nil)
      catalogWarning = warnings.joined(separator: "\n")
      if assets != items { items = assets }
      guard let selected else {
        selection = nil
        let files = assets.compactMap { asset in
          CoverFile(library: library, asset: asset).map { (asset.id, $0) }
        }
        let updated = Dictionary(uniqueKeysWithValues: files)
        if updated != covers { covers = updated }
        return
      }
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
