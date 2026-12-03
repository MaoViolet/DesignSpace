import AppKit
import DesignLibrary
import SwiftUI

struct ResourceDirectoryView: View {
  let library: Library
  let kind: ResourceDirectoryKind
  @State private var entries = [DirectoryEntry]()
  @State private var query = ""
  @State private var category: String?
  @State private var error: String?
  @State private var copied: String?
  @State private var reading: DirectoryEntry?
  @State private var toolIcons = [String: NSImage]()

  private var categories: [String] {
    entries.reduce(into: []) { list, entry in
      if !list.contains(entry.category) { list.append(entry.category) }
    }
  }

  var body: some View {
    let matches = entries.filter { $0.matches(query: query, category: category) }
    VStack(alignment: .leading, spacing: 0) {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 12) {
          filters.fixedSize()
          Spacer(minLength: 4)
          search
        }
        VStack(alignment: .trailing, spacing: 4) {
          search
          ScrollView(.horizontal) { filters }.scrollIndicators(.automatic)
        }
      }
      .padding(.horizontal, 18).padding(.vertical, 6)
      if let error {
        ContentUnavailableView {
          Label("无法读取目录", systemImage: "exclamationmark.circle")
        } description: {
          Text(error)
        } actions: {
          Button("重试", action: reload)
        }
      } else if matches.isEmpty {
        ContentUnavailableView {
          Label("没有匹配的条目", systemImage: "magnifyingglass")
        } actions: {
          if !query.isEmpty || category != nil {
            Button("清除筛选与搜索") {
              query = ""
              category = nil
            }
          }
        }
      } else {
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 22) {
            ForEach(categories, id: \.self) { group in
              let items = matches.filter { $0.category == group }
              if !items.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                  HStack(spacing: 7) {
                    Text(group).font(.headline)
                    Text("\(items.count)").font(.caption.monospacedDigit()).foregroundStyle(
                      .secondary)
                  }
                  LazyVGrid(columns: [GridItem(.adaptive(minimum: 216), spacing: 12)], spacing: 12)
                  {
                    ForEach(items) { item in card(item) }
                  }
                }
              }
            }
          }.padding(.horizontal, 24).padding(.vertical, 14)
        }
        .id([query, category ?? ""])
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .sheet(item: $reading) { item in
      VStack(alignment: .leading, spacing: 14) {
        HStack {
          Text(item.name).font(.title2.bold())
          Spacer()
          Button("完成") { reading = nil }.keyboardShortcut(.cancelAction)
        }
        if let author = item.author { Text(author).font(.subheadline).foregroundStyle(.secondary) }
        Text(item.summary)
        if let usage = item.usage {
          Divider()
          Text("使用建议").font(.headline)
          Text(usage).textSelection(.enabled)
        }
        if let url = item.instructionsURL {
          Link("阅读上游 SKILL.md", destination: url)
        }
      }.padding(22).frame(width: 440, alignment: .leading)
    }
    .onChange(of: kind, initial: true) {
      query = ""
      category = nil
      copied = nil
      reload()
    }
  }

  private var filters: some View {
    HStack(spacing: 2) {
      ForEach([nil] + categories.map(Optional.some), id: \.self) { item in
        Button {
          category = item
        } label: {
          Text(item ?? "全部").font(.system(size: 13, weight: item == category ? .semibold : .medium))
            .foregroundStyle(item == category ? .primary : .secondary)
            .padding(.horizontal, 10).frame(height: 28)
            .background(category == item ? Color.primary.opacity(0.07) : .clear, in: .capsule)
        }.buttonStyle(.plain).accessibilityAddTraits(item == category ? .isSelected : [])
      }
    }
  }

  private var search: some View {
    HStack(spacing: 6) {
      Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
      TextField(kind == .skills ? "搜索 Skill 或作者…" : "搜索工具或用途…", text: $query)
        .textFieldStyle(.plain)
    }.padding(.horizontal, 10).frame(width: 170, height: 28)
      .background(.primary.opacity(0.05), in: .rect(cornerRadius: 7))
  }

  private func card(_ item: DirectoryEntry) -> some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack(spacing: 9) {
        if let icon = toolIcons[item.id], kind == .tools {
          Image(nsImage: icon).resizable().scaledToFit().padding(5).frame(width: 32, height: 32)
            .background(item.id == "rive" ? Color.black : .white, in: .rect(cornerRadius: 8))
            .accessibilityHidden(true)
        } else {
          Text(String((item.author ?? item.name).prefix(1)).uppercased()).font(.headline)
            .foregroundStyle(.secondary).frame(width: 32, height: 32)
            .background(.primary.opacity(0.06), in: .rect(cornerRadius: 8)).accessibilityHidden(
              true)
        }
        VStack(alignment: .leading, spacing: 2) {
          Text(item.name).font(.system(size: 13, weight: .semibold)).lineLimit(2)
          Text(item.author ?? item.url.host() ?? "").font(.caption).foregroundStyle(.secondary)
        }
        Spacer(minLength: 0)
        if let stars = item.starsSnapshot {
          Label(stars, systemImage: "star").font(.caption2).foregroundStyle(.secondary)
            .help("目录记录的 GitHub Star 数，实时数值以仓库为准")
        }
      }
      Text(item.summary).font(.system(size: 12)).foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, minHeight: 32, alignment: .topLeading)
      if kind == .skills, item.url.host() == "github.com" {
        Text(item.url.pathComponents.dropFirst().prefix(2).joined(separator: "/"))
          .lineLimit(1).font(.caption.monospaced()).foregroundStyle(.secondary)
      }
      Divider()
      HStack {
        Link(destination: item.url) {
          Label(kind == .skills ? "GitHub" : "打开", systemImage: "arrow.up.right")
        }.help(item.url.absoluteString)
        if kind == .skills {
          Button("使用说明") { reading = item }
        }
        Spacer()
        Button {
          let pasteboard = NSPasteboard.general
          pasteboard.clearContents()
          if pasteboard.setString(item.agentReference, forType: .string) { copied = item.id }
        } label: {
          Label(
            copied == item.id ? "已复制" : "给 Agent",
            systemImage: copied == item.id ? "checkmark" : "doc.on.doc")
        }.help("复制\(item.name)的用途和来源")
      }.font(.caption).buttonStyle(.plain)
    }
    .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(.background, in: .rect(cornerRadius: 10))
    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.primary.opacity(0.12)) }
  }

  private func reload() {
    do {
      entries = try library.resourceDirectory(kind)
      if kind == .tools, toolIcons.isEmpty {
        let files = try? FileManager.default.contentsOfDirectory(
          at: library.toolIconsFolder, includingPropertiesForKeys: nil)
        for file in files ?? [] where file.pathExtension == "svg" {
          toolIcons[file.deletingPathExtension().lastPathComponent] = NSImage(contentsOf: file)
        }
      }
      error = nil
    } catch {
      entries = []
      self.error = error.localizedDescription
    }
  }
}
