import DesignLibrary
import SwiftUI

struct PrototypeFeedbackView: View {
  let library: Library
  let prototype: Asset
  let content: String
  let pages: [String: String]
  let onEdited: () -> Void
  @StateObject private var session = PrototypePreviewSession()
  @State private var comments: CommentList?

  private struct CommentList: Identifiable {
    let id = UUID()
    let entries: [PrototypeComment]
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Button(session.picking ? "取消点选" : "点选元素", systemImage: "cursorarrow") {
          session.togglePicking()
        }
        Button("批注", systemImage: "text.bubble") {
          do {
            comments = CommentList(entries: try library.prototypeComments(prototype))
          } catch { session.error = error.localizedDescription }
        }
        .popover(item: $comments) { commentsView($0.entries) }
        if session.picking {
          Text("点击元素，或按 Tab 聚焦后按回车。")
            .font(.caption).foregroundStyle(.secondary)
        }
      }
      if !session.error.isEmpty {
        HStack {
          Text(session.error).font(.caption).textSelection(.enabled)
          Spacer()
          Button("关闭提示") { session.error = "" }
        }
      }
      OfflinePreview(html: content, linkedPages: pages, feedback: session)
        .clipShape(.rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.primary.opacity(0.09)) }
    }
    .sheet(item: $session.selection, onDismiss: session.dismissSelection) { pick in
      PrototypeElementEditor(
        library: library, prototype: prototype, pick: pick, session: session, onEdited: onEdited)
    }
  }

  private func commentsView(_ entries: [PrototypeComment]) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      if entries.isEmpty { Text("暂无批注").foregroundStyle(.secondary) }
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          ForEach(entries) { entry in
            VStack(alignment: .leading, spacing: 5) {
              Text(entry.comment).textSelection(.enabled)
              Text(entry.filename + " · " + (entry.element.text.isEmpty ? entry.element.tag : entry.element.text))
                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
              HStack {
                Button("定位元素") {
                  comments = nil
                  session.reveal(entry, pages: pages)
                }
                Button("复制给 Codex") {
                  NSPasteboard.general.clearContents()
                  NSPasteboard.general.setString(
                    "请用 DesignSpec 的 list_comments 读取原型 \(prototype.id) 的批注 \(entry.id)，核对元素位置后按批注修改。",
                    forType: .string)
                }
              }
            }
            Divider()
          }
        }
      }
    }.padding(16).frame(width: 355, height: entries.isEmpty ? 75 : 320)
  }
}

private struct PrototypeElementEditor: View {
  let library: Library
  let prototype: Asset
  let pick: PrototypePreviewSession.Selection
  let session: PrototypePreviewSession
  let onEdited: () -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var replacement = ""
  @State private var note = ""
  @State private var issue = ""
  @State private var saving = false

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(pick.element.text.isEmpty ? pick.element.tag : pick.element.text)
        .font(.headline).lineLimit(3).textSelection(.enabled)
      Text(pick.filename).font(.caption).foregroundStyle(.secondary)
      if pick.element.editable {
        TextField("显示文字", text: $replacement)
        Button("保存改字", action: saveText)
          .disabled(saving || replacement == pick.element.text || replacement.utf8.count > 2048)
      }
      TextField("给这个元素添加批注", text: $note, axis: .vertical).lineLimit(2...5)
      if !issue.isEmpty { Text(issue).foregroundStyle(.red).textSelection(.enabled) }
      HStack {
        Spacer()
        Button("取消") { dismiss() }.keyboardShortcut(.cancelAction).disabled(saving)
        Button("保存批注", action: saveNote)
          .disabled(saving || note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
    }
    .padding(22).frame(width: 450)
    .onAppear { replacement = pick.element.text }
    .interactiveDismissDisabled(saving)
  }

  private func saveText() {
    saving = true
    Task {
      defer { saving = false }
      do {
        let html = try await session.editedHTML(pick, replacement: replacement)
        try library.savePrototypeTextEdit(
          prototype, filename: pick.filename, expectedDigest: prototypeSourceDigest(pick.source), editedHTML: html)
        onEdited()
        dismiss()
      } catch { issue = error.localizedDescription }
    }
  }

  private func saveNote() {
    do {
      try library.addPrototypeComment(
        prototype, pageURL: pick.url,
        expectedDigest: prototypeSourceDigest(pick.source),
        element: pick.element, comment: note)
      dismiss()
    } catch { issue = error.localizedDescription }
  }
}
