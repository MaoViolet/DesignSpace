import AVKit
import DesignLibrary
import ImageIO
import SwiftUI

struct InspirationFeedView: View {
  let library: Library
  let openStyle: (Asset) -> Void
  @State private var feed: InspirationFeed?
  @State private var errorMessage: String?
  @State private var syncIssue: String?
  @State private var syncingStarter = false
  @State private var reloadID = 0
  @State private var category = ""
  @State private var query = ""
  @State private var visibleLimit = 96
  @State private var selected: InspirationWork?
  @FocusState private var searching: Bool
  private let rowSpacing: CGFloat = 20

  var body: some View {
    let matches = feed?.filtered(query: query, category: category) ?? []
    VStack(spacing: 0) {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 12) {
          filters.fixedSize()
          Spacer(minLength: 4)
          searchTools(count: matches.count)
        }
        VStack(alignment: .leading, spacing: 6) {
          HStack {
            Spacer()
            searchTools(count: matches.count)
          }
          filters
        }
      }
      .padding(.horizontal, 24).padding(.vertical, 9)

      if let errorMessage {
        ContentUnavailableView {
          Label("无法读取灵感库", systemImage: "exclamationmark.circle")
        } description: {
          Text(errorMessage)
        } actions: {
          Button("重新读取") { reloadID += 1 }
        }
      } else if feed == nil {
        ProgressView("正在读取作品").frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if matches.isEmpty {
        ContentUnavailableView {
          Label(
            query.isEmpty && category.isEmpty ? "暂无灵感作品" : "没有匹配的作品",
            systemImage: "magnifyingglass")
        } actions: {
          if !category.isEmpty || !query.isEmpty {
            Button("清除筛选与搜索") {
              category = ""
              query = ""
            }
          }
        }
      } else {
        GeometryReader { geometry in
          let gap: CGFloat = 18
          let available = max(1, geometry.size.width - 48)
          let count = min(4, max(1, Int((available + gap) / (200 + gap))))
          let width = (available - gap * CGFloat(count - 1)) / CGFloat(count)
          let columns = distribute(matches.prefix(visibleLimit), count: count, width: width)
          ScrollView {
            HStack(alignment: .top, spacing: gap) {
              ForEach(columns.indices, id: \.self) { column in
                LazyVStack(alignment: .leading, spacing: rowSpacing) {
                  ForEach(columns[column]) { work in
                    Button {
                      selected = work
                    } label: {
                      InspirationTile(library: library, work: work, width: width)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(work.title)，\(work.creatorName)，\(work.category)")
                  }
                }.frame(width: width)
              }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 22)
            if matches.count > visibleLimit {
              Button("加载更多（已显示 \(visibleLimit) / \(matches.count)）") {
                visibleLimit += 96
              }.padding(.bottom, 20)
            }
          }
          .id([category, query])
        }
      }
      if let syncIssue {
        HStack {
          Label("当前显示随附作品，完整作品流暂时无法下载。", systemImage: "icloud.slash")
          Spacer()
          Button("重试") { reloadID += 1 }
        }
        .font(.caption).padding(8).background(.regularMaterial)
        .help(syncIssue)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .overlay(alignment: .bottom) {
      if syncingStarter {
        HStack(spacing: 6) {
          ProgressView().controlSize(.small)
          Text("正在加载完整作品流").font(.caption)
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(.regularMaterial, in: .capsule)
        .padding(.bottom, 14).allowsHitTesting(false)
      }
    }
    .onChange(of: category) { visibleLimit = 96 }
    .onChange(of: query) { visibleLimit = 96 }
    .task(id: reloadID) {
      errorMessage = nil
      syncIssue = nil
      syncingStarter = false
      do {
        let loaded = try await Task.detached(priority: .userInitiated) { [library] in
          try library.inspirationFeed()
        }.value
        guard !Task.isCancelled else { return }
        feed = loaded
        if loaded.isStarter {
          syncingStarter = true
          defer { if !Task.isCancelled { syncingStarter = false } }
          do {
            let synced = try await library.bootstrapInspirationFeed()
            if !Task.isCancelled { feed = synced }
          } catch {
            if !Task.isCancelled { syncIssue = error.localizedDescription }
          }
        }
      } catch {
        if !Task.isCancelled { errorMessage = error.localizedDescription }
      }
    }
    .sheet(item: $selected) { work in
      InspirationPreview(library: library, work: work, openStyle: openStyle)
    }
  }

  private var filters: some View {
    HStack(spacing: 2) {
      ForEach([""] + InspirationFeed.categories, id: \.self) { option in
        Button {
          category = option
        } label: {
          Text(option.isEmpty ? "全部" : option)
            .font(.system(size: 13, weight: category == option ? .semibold : .medium))
            .foregroundStyle(category == option ? Color.accentColor : Color.secondary)
            .padding(.horizontal, 12).frame(height: 30)
            .background(category == option ? Color.accentColor.opacity(0.12) : .clear, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(category == option ? .isSelected : [])
      }
    }
  }

  private func searchTools(count: Int) -> some View {
    HStack(spacing: 8) {
      Text("共 \(count) 条")
        .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
        .padding(.horizontal, 10).frame(height: 27)
        .background(.primary.opacity(0.06), in: .capsule)
      HStack(spacing: 6) {
        Button {
          searching = true
        } label: {
          Image(systemName: "magnifyingglass").font(.system(size: 12))
        }.buttonStyle(.plain).keyboardShortcut("f", modifiers: .command)
          .accessibilityLabel("搜索灵感")
        TextField("搜索灵感…", text: $query)
          .textFieldStyle(.plain).font(.system(size: 12)).focused($searching)
        if !query.isEmpty {
          Button {
            query = ""
          } label: {
            Image(systemName: "xmark.circle.fill")
          }.buttonStyle(.plain).accessibilityLabel("清除搜索")
        }
      }
      .foregroundStyle(.secondary).padding(.horizontal, 10)
      .frame(width: 188, height: 28)
      .background(.primary.opacity(0.06), in: .capsule)
    }
  }

  private func distribute(_ works: ArraySlice<InspirationWork>, count: Int, width: CGFloat)
    -> [[InspirationWork]]
  {
    var columns = Array(repeating: [InspirationWork](), count: count)
    var heights = Array(repeating: CGFloat.zero, count: count)
    for work in works {
      let column = heights.indices.min { heights[$0] < heights[$1] } ?? 0
      columns[column].append(work)
      heights[column] +=
        InspirationTile.previewHeight(for: work, width: width)
        + InspirationTile.captionHeight + rowSpacing
    }
    return columns
  }
}

private struct InspirationTile: View {
  let library: Library
  let work: InspirationWork
  let width: CGFloat
  @State private var hovered = false
  @State private var player: AVPlayer?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  static let captionHeight: CGFloat = 45

  static func previewHeight(for work: InspirationWork, width: CGFloat) -> CGFloat {
    width / min(1.65, max(0.72, work.aspectRatio))
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ZStack {
        FeedImage(
          library: library, url: work.posterURL, remoteURL: work.remotePosterURL, maxPixelSize: 640
        )
        if hovered, !reduceMotion, let player {
          HoverMovie(player: player).allowsHitTesting(false).accessibilityHidden(true)
        }
      }
      .frame(width: width, height: Self.previewHeight(for: work, width: width))
      .clipShape(.rect(cornerRadius: 12))
      .overlay {
        RoundedRectangle(cornerRadius: 12)
          .strokeBorder(hovered ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.075))
      }
      VStack(alignment: .leading, spacing: 4) {
        Text(work.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
        HStack(spacing: 5) {
          FeedImage(
            library: library, url: work.avatarURL, remoteURL: work.remoteAvatarURL,
            maxPixelSize: 54, avatar: true
          )
          .frame(width: 17, height: 17).clipShape(.circle)
          Text(work.creatorName)
          Text("·")
          Text(work.category)
        }
        .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
      }
      .padding(.top, 8).padding(.horizontal, 2)
      .frame(height: Self.captionHeight, alignment: .topLeading)
    }
    .frame(width: width, alignment: .leading)
    .contentShape(.rect)
    .onHover { hovered = $0 }
    .task(id: hovered && !reduceMotion) {
      player?.pause()
      player = nil
      guard hovered, !reduceMotion, let url = work.videoURL else { return }
      do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
      guard !Task.isCancelled else { return }
      let preview = AVPlayer(url: url)
      preview.isMuted = true
      player = preview
      preview.play()
    }
    .onDisappear { player?.pause(); player = nil }
  }
}

private struct HoverMovie: NSViewRepresentable {
  let player: AVPlayer

  final class Surface: NSView {
    override func makeBackingLayer() -> CALayer { AVPlayerLayer() }
  }

  func makeNSView(context: Context) -> Surface {
    let view = Surface()
    view.wantsLayer = true
    (view.layer as? AVPlayerLayer)?.videoGravity = .resizeAspectFill
    return view
  }

  func updateNSView(_ view: Surface, context: Context) {
    (view.layer as? AVPlayerLayer)?.player = player
  }
}

private struct InspirationPreview: View {
  let library: Library
  let work: InspirationWork
  let openStyle: (Asset) -> Void
  @State private var player: AVPlayer?
  @State private var playbackIssue: String?
  @State private var analysis: DesignAnalysis?
  @State private var styleSource: URL?
  @State private var analysisIssue = ""
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        VStack(alignment: .leading, spacing: 3) {
          Text(work.title).font(.title2.bold()).textSelection(.enabled)
          Text("\(work.creatorName) · \(work.category)").foregroundStyle(.secondary)
        }
        Spacer()
        Button {
          dismiss()
        } label: {
          Image(systemName: "xmark")
        }.accessibilityLabel("关闭预览").keyboardShortcut(.cancelAction)
      }
      ZStack {
        if let player, let item = player.currentItem {
          VideoPlayer(player: player)
            .onReceive(item.publisher(for: \.status).receive(on: RunLoop.main)) { status in
              if status == .failed {
                playbackIssue = item.error?.localizedDescription ?? "视频暂时无法播放"
                self.player = nil
              }
            }
        } else {
          FeedImage(
            library: library, url: work.posterURL, remoteURL: work.remotePosterURL,
            maxPixelSize: 1440, fill: false)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .clipShape(.rect(cornerRadius: 9))
      HStack {
        if let video = work.videoURL, player == nil {
          Button("播放视频", systemImage: "play.fill") {
            playbackIssue = nil
            let playback = AVPlayer(url: video)
            player = playback
            playback.play()
          }
        }
        if let playbackIssue {
          Text(playbackIssue).font(.caption).foregroundStyle(.secondary)
        }
        Spacer()
        Button("解读作品") {
          do {
            analysis = try library.designAnalysis(for: work)
            analysisIssue = ""
          } catch { analysisIssue = error.localizedDescription }
        }
        Button("提取风格") {
          do {
            styleSource = try library.designAnalysis(for: work).file
            analysisIssue = ""
          } catch { analysisIssue = error.localizedDescription }
        }
        Link(destination: work.sourceURL) { Label("打开原站", systemImage: "arrow.up.right") }
      }
      if !analysisIssue.isEmpty { Text(analysisIssue).font(.caption).foregroundStyle(.secondary) }
    }
    .padding(20).frame(minWidth: 540, idealWidth: 740, minHeight: 370, idealHeight: 530)
    .onDisappear { player?.pause() }
    .sheet(isPresented: Binding(get: { analysis != nil }, set: { if !$0 { analysis = nil } })) {
      if let analysis {
        DesignAnalysisView(
          library: library, initialSource: analysis, codexArgument: "work=\(work.id)", allowStyleExtraction: true)
      }
    }
    .sheet(isPresented: Binding(get: { styleSource != nil }, set: { if !$0 { styleSource = nil } })) {
      if let styleSource {
        ReferenceImportView(
          library: library, kind: .style, initialFile: styleSource, initialTitle: work.title, referenceURL: work.sourceURL,
          created: openStyle)
      }
    }
  }
}

private struct FeedImage: View {
  let library: Library
  let url: URL?
  let remoteURL: URL?
  let maxPixelSize: Int
  var avatar = false
  var fill = true
  @State private var image: CGImage?
  @State private var loading = true

  private static let cache: NSCache<NSString, CGImage> = {
    let cache = NSCache<NSString, CGImage>()
    cache.totalCostLimit = 80 * 1024 * 1024
    return cache
  }()

  var body: some View {
    Rectangle().fill(.primary.opacity(0.04))
      .overlay {
        if let image {
          Image(decorative: image, scale: 1)
            .resizable().aspectRatio(contentMode: fill ? .fill : .fit)
        } else if avatar {
          Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(.tertiary)
        } else if loading {
          ProgressView().controlSize(.small)
        } else {
          Label("预览暂不可用", systemImage: "photo")
            .font(.caption).foregroundStyle(.secondary)
        }
      }
      .clipped().accessibilityHidden(true)
      .task(id: url) {
        image = nil
        guard let url else {
          loading = false
          return
        }
        let key = "\(maxPixelSize)|\(url.absoluteString)" as NSString
        if let cached = Self.cache.object(forKey: key) {
          image = cached
          return
        }
        loading = true
        do {
          let (decoded, attemptedFile) = await Task.detached(priority: .utility) {
            [maxPixelSize, library] in
            let file = url.isFileURL ? url : try? library.cachedInspirationImageURL(for: url)
            let image = file.flatMap {
              Self.thumbnail(CGImageSourceCreateWithURL($0 as CFURL, nil), size: maxPixelSize)
            }
            return (image, file)
          }.value
          var thumbnail = decoded
          if thumbnail == nil, let remoteURL {
            try Task.checkCancellation()
            let (data, response) = try await URLSession.shared.data(from: remoteURL)
            guard let http = response as? HTTPURLResponse,
              http.url?.scheme == "https", (200..<300).contains(http.statusCode)
            else { throw URLError(.badServerResponse) }
            thumbnail = await Task.detached(priority: .utility) { [maxPixelSize, library] in
              let bitmap = Self.thumbnail(
                CGImageSourceCreateWithData(data as CFData, nil), size: maxPixelSize)
              if bitmap != nil {
                try? library.cacheInspirationImage(
                  data, for: remoteURL, replacingCorruptFile: attemptedFile)
              }
              return bitmap
            }.value
          }
          try Task.checkCancellation()
          if let thumbnail {
            Self.cache.setObject(
              thumbnail, forKey: key, cost: thumbnail.bytesPerRow * thumbnail.height)
            image = thumbnail
          }
        } catch {
          if Task.isCancelled { return }
          image = nil
        }
        if !Task.isCancelled { loading = false }
      }
  }

  nonisolated private static func thumbnail(_ source: CGImageSource?, size: Int) -> CGImage? {
    guard let source, CGImageSourceGetStatus(source) == .statusComplete else { return nil }
    let image = CGImageSourceCreateThumbnailAtIndex(
      source, 0,
      [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: size,
      ] as CFDictionary)
    return CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete ? image : nil
  }
}
