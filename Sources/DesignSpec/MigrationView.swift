import DesignLibrary
import SwiftUI
import UniformTypeIdentifiers

struct MigrationView: View {
  let library: Library
  @Environment(\.dismiss) private var dismiss
  @State private var preview: MigrationPreview?
  @State private var choices: [String: MigrationChoice] = [:]
  @State private var outcomes: [MigrationOutcome]?
  @State private var query = ""
  @State private var busy = false
  @State private var error = ""
  private var defaultSource: URL {
    FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents/SpaceDesign")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      HStack {
        Text("迁移旧资产库").font(.title2.weight(.semibold))
        Spacer()
        Button("选择旧库目录…", action: chooseDirectory).disabled(busy)
      }
      if let preview {
        Text(preview.source.path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
        if let outcomes {
          let imported = outcomes.count { $0.status == .imported }
          let failed = outcomes.count { $0.status == .failed }
          Text("已导入 \(imported) 项 · 跳过 \(outcomes.count - imported - failed) 项 · 失败 \(failed) 项")
            .font(.headline)
        } else {
          HStack {
            Text("发现 \(preview.items.count) 项，选中 \(choices.count) 项").font(.headline)
            Spacer()
            Menu("批量选择") {
              Button("冲突全部保留两份") {
                for item in preview.items where item.isConflict { choices[item.id] = .keep }
              }.disabled(!preview.items.contains(where: \.isConflict))
              Button("清除选择") { choices = [:] }
            }.fixedSize().disabled(busy)
          }
        }
        ForEach(preview.warnings, id: \.self) { warning in
          Text(warning).foregroundStyle(.secondary).textSelection(.enabled)
        }
        TextField("搜索名称、标识或类别", text: $query).textFieldStyle(.roundedBorder)
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 0) {
            if let outcomes {
              ForEach(outcomes.filter { matches($0.item) }) { outcome in
                HStack(alignment: .top) {
                  itemName(outcome.item)
                  Spacer()
                  VStack(alignment: .trailing) {
                    switch outcome.status {
                    case .imported: Text("已导入").foregroundStyle(.green)
                    case .skipped: Text("已跳过").foregroundStyle(.secondary)
                    case .failed: Text("失败").foregroundStyle(.red)
                    }
                    if let id = outcome.localID { Text(id).font(.caption).textSelection(.enabled) }
                  }
                }.padding(.top, 8)
                ForEach(outcome.notes, id: \.self) { note in
                  Text(note).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                }
                Divider().padding(.top, 8)
              }
            } else {
              ForEach(preview.items.filter(matches)) { item in
                HStack {
                  itemName(item)
                  Spacer()
                  switch item.status {
                  case .imported: Text("已导入").foregroundStyle(.secondary)
                  case .invalid(let error):
                    Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)
                  case .ready, .conflict:
                    Picker(item.name + "的导入方式", selection: Binding(
                      get: { choices[item.id] }, set: { choices[item.id] = $0 }
                    )) {
                      Text("跳过").tag(nil as MigrationChoice?)
                      if case .conflict = item.status {
                        Text("保留两份").tag(MigrationChoice.keep as MigrationChoice?)
                      } else {
                        Text("导入").tag(MigrationChoice.keep as MigrationChoice?)
                      }
                      if item.canReplace {
                        Text("替换并备份原条目").tag(MigrationChoice.replace as MigrationChoice?)
                      }
                    }.labelsHidden().frame(minWidth: 128)
                  }
                }.padding(.vertical, 8)
                Divider()
              }
            }
          }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).disabled(busy)
      } else {
        ContentUnavailableView {
          Label("选择 SpaceDesign 资料库", systemImage: "folder")
        } actions: {
          Button("检查默认的 SpaceDesign 资料库") { load(defaultSource) }.disabled(busy)
        }
      }
      if !error.isEmpty { Text(error).foregroundStyle(.red).textSelection(.enabled) }
      HStack {
        if busy { ProgressView().controlSize(.small) }
        Spacer()
        Button("关闭") { dismiss() }.keyboardShortcut(.cancelAction).disabled(busy)
        if let preview {
          if outcomes != nil {
            Button("重新检查") { load(preview.source) }.disabled(busy)
          } else {
            Button("导入所选条目") { runImport(preview) }
              .keyboardShortcut(.defaultAction).disabled(choices.isEmpty || busy)
          }
        }
      }
    }
    .padding(24).frame(width: 660, height: 530).interactiveDismissDisabled(busy)
  }

  private func itemName(_ item: MigrationItem) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(item.name).font(.body.weight(.medium))
      Text(item.collection.label + " · " + item.sourceID)
        .font(.caption).foregroundStyle(.secondary)
      if case .conflict(let targets) = item.status {
        Text("冲突 · " + targets.joined(separator: "、")).font(.caption).foregroundStyle(.secondary)
      }
    }
  }

  private func matches(_ item: MigrationItem) -> Bool {
    query.isEmpty || [item.name, item.sourceID, item.collection.label].contains {
      $0.localizedCaseInsensitiveContains(query)
    }
  }

  private func chooseDirectory() {
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.directoryURL = preview?.source ?? defaultSource
    panel.prompt = "检查资料库"
    panel.begin { response in
      if response == .OK, let folder = panel.url { load(folder) }
    }
  }

  private func load(_ folder: URL) {
    busy = true
    error = ""
    Task {
      defer { busy = false }
      do {
        let next = try await Task.detached { try library.previewMigration(from: folder) }.value
        preview = next
        outcomes = nil
        query = ""
        choices = Dictionary(uniqueKeysWithValues: next.items.compactMap {
          $0.status == .ready ? ($0.id, .keep) : nil
        })
      } catch { self.error = error.localizedDescription }
    }
  }

  private func runImport(_ preview: MigrationPreview) {
    busy = true
    error = ""
    let selected = choices
    Task {
      defer { busy = false }
      do {
        outcomes = try await Task.detached { try library.importMigration(preview, choices: selected) }.value
        query = ""
      } catch { self.error = error.localizedDescription }
    }
  }
}

private extension MigrationItem {
  var isConflict: Bool {
    if case .conflict = status { return true }
    return false
  }
}
