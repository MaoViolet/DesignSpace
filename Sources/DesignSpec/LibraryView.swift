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
    case .styles: [("", "全部"), ("web", "网页/PPT"), ("app", "APP"), ("miniapp", "小程序")]
    case .elements:
      [
        ("", "全部"), ("motion", "动效"), ("component", "组件"), ("icon", "图标"), ("palette", "配色"),
        ("font", "字体"),
      ]
    default: []
    }
  }
}

private enum LibraryPage: Equatable {
  case feed
  case directory(ResourceDirectoryKind)
  case newPrototype
  case personalStyles
  case assets(CollectionKind)

  var collection: CollectionKind? {
    switch self {
    case .feed, .directory, .newPrototype: nil
    case .personalStyles: .styles
    case .assets(let kind): kind
    }
  }
}

private struct DocumentCreation: Identifiable {
  var template: String?
  let id = UUID()
}

struct LibraryView: View {
  let library: Library
  @Environment(\.colorScheme) private var scheme
  @State private var page: LibraryPage = .feed
  private var collection: CollectionKind? { page.collection }
  @State private var favorites = Set<String>()
  @State private var items: [Asset] = []
  @State private var selection: String?
  @State private var query = ""
  @State private var filter = ""
  @State private var errorText = ""
  @State private var catalogWarning = ""
  @State private var showConnection = false
  @State private var showModelSettings = false
  @State private var showScreenshotAnalysis = false
  @State private var showMigration = false
  @State private var sidebarVisible = true
  @State private var referenceImport: ReferenceImport?
  @State private var creation: DocumentCreation?
  @State private var creatingPrototype = false
  @State private var version: Date?
  @State private var covers: [String: CoverFile] = [:]
  @FocusState private var searching: Bool
  private let refresh = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

  private var selected: Asset? { items.first { $0.id == selection } }

  var body: some View {
    HStack(spacing: 0) {
      if sidebarVisible {
        VStack(alignment: .leading, spacing: 10) {
          HStack(spacing: 6) {
            Image(systemName: "square.3.layers.3d")
              .font(.system(size: 17, weight: .semibold)).frame(width: 22).foregroundStyle(Color.accentColor)
              .accessibilityHidden(true)
            Text("DesignSpec").font(.system(size: 16, weight: .semibold)).fixedSize()
            Spacer(minLength: 2)
            sidebarToggle
          }.padding(.horizontal, 7).frame(height: 31)
          ScrollView {
            VStack(alignment: .leading, spacing: 11) {
              sidebarGroup("素材", "square.grid.2x2") {
                sidebarItem("灵感库", "lightbulb", .feed)
                sidebarItem("风格库", "swatchpalette", .assets(.styles))
                sidebarItem("元素库", "square.3.layers.3d", .assets(.elements))
                sidebarItem("Skill 库", "books.vertical", .directory(.skills))
                sidebarItem("工具库", "wrench.and.screwdriver", .directory(.tools))
                sidebarItem("站点参考", "bookmark", .assets(.inspirations))
              }
              sidebarGroup("风格", "swatchpalette") {
                Button { referenceImport = .style } label: { sidebarLabel("提取风格", "eyedropper") }
                sidebarItem("我的风格", "folder", .personalStyles)
              }
              sidebarGroup("设计", "rectangle.on.rectangle") {
                sidebarItem("新建设计", "square.and.pencil", .newPrototype)
                Button { referenceImport = .prototype } label: { sidebarLabel("复刻页面", "document.on.document") }
                sidebarItem("我的设计", "folder", .assets(.prototypes))
              }
              sidebarGroup("文档", "doc.text") {
                Button {
                  navigate(to: .docs)
                  creation = DocumentCreation()
                } label: {
                  sidebarLabel("新建文档", "square.and.pencil")
                }
                sidebarItem("模板管理", "doc.on.doc", .assets(.templates))
                sidebarItem("我的文档", "doc.text", .assets(.docs))
              }
            }
          }
          .scrollIndicators(.never)
          VStack(alignment: .leading, spacing: 3) {
            Divider().padding(.bottom, 4)
            Button {
              showConnection = true
            } label: {
              sidebarLabel("连接 Codex", "link")
            }
            Menu {
              Button("模型设置", systemImage: "slider.horizontal.3") { showModelSettings = true }
              Button("解读截图", systemImage: "photo.badge.magnifyingglass") { showScreenshotAnalysis = true }
              Divider()
              Button("迁移旧资料库", systemImage: "square.and.arrow.down") { showMigration = true }
              Button("打开资产目录", systemImage: "folder") { NSWorkspace.shared.open(library.root) }
            } label: {
              sidebarLabel("设置与工具", "gearshape")
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).padding(.leading, 6)
          }
        }
        .buttonStyle(.plain)
        .padding(.top, 36).padding(.bottom, 10).padding(.horizontal, 8).frame(width: 190)
        .background(
          scheme == .light ? Color(red: 0.958, green: 0.965, blue: 0.977) : Color(white: 0.115))
        .disabled(creatingPrototype)
        Divider()
      }
      VStack(alignment: .leading, spacing: 0) {
        if !sidebarVisible {
          sidebarToggle.padding(.leading, 20).padding(.top, 34).padding(.bottom, 3)
        }
        if page == .feed {
          InspirationFeedView(library: library) { asset in select(.personalStyles, id: asset.id) }
        } else if page == .newPrototype {
          CreatePrototypeView(library: library, saving: $creatingPrototype) { asset in
            navigate(to: .prototypes, id: asset.id)
          }
        } else if case .directory(let kind) = page {
          ResourceDirectoryView(library: library, kind: kind).id(kind)
        } else if let selected {
          Button {
            selection = nil
          } label: {
            Label("返回" + pageTitle, systemImage: "chevron.left")
          }
          .buttonStyle(.plain).foregroundStyle(.secondary)
          .keyboardShortcut("[", modifiers: .command)
          .padding(.horizontal, 28).padding(.top, 26).padding(.bottom, 16)
          AssetDetail(
            library: library, asset: selected, version: version,
            openPrototype: { navigate(to: .prototypes, id: $0) },
            openStyle: { select(.personalStyles, id: $0) },
            useTemplate: { id in
              creation = DocumentCreation(template: id)
            },
            isFavorite: favorites.contains(selected.id),
            toggleFavorite: { toggleFavorite(selected) }, reportError: { errorText = $0 }
          ).id(selected.collection.rawValue + selected.id)
        } else if let collection {
          galleryHeader(collection)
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
                if (collection == .styles || collection == .elements) && filter.isEmpty {
                  let categories = collection.filters.dropFirst()
                  let key: (Asset) -> String? = { collection == .styles ? $0.meta.platform : $0.meta.kind }
                  ForEach(Array(categories), id: \.key) { category in
                    shelf(category.title, items.filter { key($0) == category.key })
                  }
                  shelf(
                    collection == .styles ? "其他平台" : "其他元素",
                    items.filter { asset in !categories.contains { $0.key == key(asset) } })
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
    .sheet(isPresented: $showModelSettings) { ModelSettingsView() }
    .sheet(isPresented: $showScreenshotAnalysis) { DesignAnalysisView(library: library) }
    .sheet(isPresented: $showMigration, onDismiss: reload) { MigrationView(library: library) }
    .sheet(item: $referenceImport) { kind in
      ReferenceImportView(library: library, kind: kind) { asset in
        if kind == .style { select(.personalStyles, id: asset.id) }
        else { navigate(to: .prototypes, id: asset.id) }
      }
    }
    .sheet(item: $creation) { request in
      CreateDocumentView(library: library, preferredTemplate: request.template) { asset in
        navigate(to: .docs, id: asset.id)
      }
    }
    .onAppear { reload() }
    .onChange(of: query) { reload() }
    .onChange(of: filter) { reload() }
    .onChange(of: selection) { reload() }
    .onReceive(refresh) { _ in reload() }
  }

  @ViewBuilder private func galleryHeader(_ collection: CollectionKind) -> some View {
    if collection == .styles || collection == .elements {
      HStack {
        galleryFilters(collection)
        Spacer(minLength: 4)
        gallerySearch
      }.padding(.horizontal, 22).padding(.vertical, 12)
    } else {
      VStack(alignment: .leading, spacing: 17) {
        HStack(spacing: 10) {
          Text(pageTitle).font(.system(size: 24, weight: .semibold))
          Spacer()
          gallerySearch
          if collection == .prototypes || collection == .docs {
            Button(collection == .docs ? "新建文档" : "新建原型", systemImage: "plus") {
              if collection == .prototypes { select(.newPrototype) }
              else { creation = DocumentCreation() }
            }.controlSize(.regular)
          }
        }
        if !collection.filters.isEmpty {
          galleryFilters(collection)
        }
      }.padding(.horizontal, 26).padding(.top, 27).padding(.bottom, 16)
    }
  }

  private var gallerySearch: some View {
    HStack(spacing: 7) {
      Button {
        searching = true
      } label: {
        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
      }.buttonStyle(.plain).keyboardShortcut("f", modifiers: .command)
        .accessibilityLabel("搜索" + pageTitle)
      TextField("搜索" + pageTitle, text: $query)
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
  }

  private func galleryFilters(_ collection: CollectionKind) -> some View {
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
                  .joined(separator: "，")
              )
              .overlay(alignment: .topTrailing) {
                if asset.collection == .styles {
                  let favorite = favorites.contains(asset.id)
                  Button {
                    toggleFavorite(asset)
                  } label: {
                    Image(systemName: favorite ? "bookmark.fill" : "bookmark")
                      .frame(width: 27, height: 27).background(.regularMaterial, in: .circle)
                  }.buttonStyle(.plain).padding(7)
                    .accessibilityLabel((favorite ? "取消收藏" : "收藏") + asset.meta.name)
                }
              }
          }
        }
      }
    }
  }

  private func toggleFavorite(_ asset: Asset) {
    do {
      try library.setStyleFavorite(asset, favorite: !favorites.contains(asset.id))
      reload()
    } catch { errorText = error.localizedDescription }
  }

  private var pageTitle: String {
    switch page {
    case .feed: "灵感库"
    case .newPrototype: "新建设计"
    case .directory(let kind): kind == .skills ? "Skill 库" : "工具库"
    case .personalStyles: "我的风格"
    case .assets(.inspirations): "站点参考"
    case .assets(let kind): kind.title
    }
  }

  private var sidebarToggle: some View {
    Button {
      sidebarVisible.toggle()
    } label: {
      Image(systemName: "sidebar.left").frame(width: 25, height: 25).contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(sidebarVisible ? "隐藏侧栏" : "显示侧栏")
    .help(sidebarVisible ? "隐藏侧栏" : "显示侧栏")
  }

  private func sidebarGroup<Content: View>(
    _ title: String, _ symbol: String, @ViewBuilder items: () -> Content
  ) -> some View {
    VStack(alignment: .leading, spacing: 1) {
      Label(title, systemImage: symbol)
        .font(.system(size: 13, weight: .semibold))
        .padding(.leading, 9).padding(.bottom, 4)
      items()
    }
  }

  private func sidebarItem(_ title: String, _ symbol: String, _ destination: LibraryPage)
    -> some View
  {
    Button {
      select(destination)
    } label: {
      sidebarLabel(title, symbol)
        .foregroundStyle(page == destination ? Color.accentColor : Color.primary)
        .background(
          page == destination ? Color.accentColor.opacity(0.11) : .clear,
          in: .rect(cornerRadius: 7))
    }.accessibilityAddTraits(page == destination ? .isSelected : [])
  }

  private func sidebarLabel(_ title: String, _ symbol: String) -> some View {
    HStack(spacing: 10) {
      Image(systemName: symbol).frame(width: 18)
      Text(title)
    }.font(.system(size: 13)).padding(.horizontal, 10).frame(
      maxWidth: .infinity, minHeight: 26, alignment: .leading
    )
    .contentShape(.rect)
  }

  private func navigate(to kind: CollectionKind, id: String? = nil) {
    select(.assets(kind), id: id)
  }

  private func select(_ destination: LibraryPage, id: String? = nil) {
    page = destination
    selection = id
    query = ""
    filter = ""
    searching = false
    errorText = ""
    reload()
  }

  private func reload() {
    guard let collection else {
      catalogWarning = ""
      return
    }
    do {
      let (assets, warnings) = try library.scan(
        collection, query: query,
        platform: collection == .styles && !filter.isEmpty ? filter : nil,
        scope: page == .personalStyles ? "mine" : nil,
        kind: collection == .elements && !filter.isEmpty ? filter : nil)
      if collection == .styles {
        let saved = try library.favoriteStyleIDs()
        if saved != favorites { favorites = saved }
      }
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
