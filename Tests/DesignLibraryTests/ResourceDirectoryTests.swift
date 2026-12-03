import Foundation
import Testing

@testable import DesignLibrary

struct ResourceDirectoryTests {
  @Test func firstOpenRetainsOrderAndReadsSpecificSkillInstructions() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let library = try Library(root: root)
    defer { try? FileManager.default.removeItem(at: root) }

    let skills = try library.resourceDirectory(.skills)
    #expect(
      Dictionary(grouping: skills, by: \.category).mapValues(\.count)
        == ["审美与风格": 19, "动效与特效": 21, "审查与无障碍": 10])
    let author = try library.resourceDirectory(.skills, query: "  aNTHropic ", category: "审美与风格")
    #expect(author.map(\.id) == ["frontend-design", "theme-factory"])
    #expect(skills.allSatisfy { $0.instructionsURL?.lastPathComponent == "SKILL.md" })
    let entry = try #require(author.first)
    let url = try #require(entry.instructionsURL)
    #expect(url.path.hasSuffix("/skills/frontend-design/SKILL.md"))
    #expect(entry.agentReference.contains(url.absoluteString))
    let usage = try #require(entry.usage)
    #expect(entry.agentReference.contains(usage))

    let tools = try library.resourceDirectory(.tools)
    #expect(
      Dictionary(grouping: tools, by: \.category).mapValues(\.count)
        == ["设计素材": 24, "组件库": 16, "动效 3D": 20, "AI 编程": 11, "录屏效率": 26])
    #expect(tools.prefix(4).map(\.name) == ["Figma", "Framer", "Rive", "Paper"])
    let icons = try library.resourceDirectory(.tools, query: "图标", category: "设计素材")
    #expect(icons.contains { $0.name == "Lucide" && $0.url.host == "lucide.dev" })
  }

  @Test func personalDirectoryIsRetainedAndUnsafeEntriesCannotBeOpened() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let library = try Library(root: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appendingPathComponent("library/catalog/tools.json")
    let custom =
      #"[{"id":"notes","name":"工作笔记","summary":"记录设计决策","category":"自用","url":"https://example.org/notes"}]"#
    try Data(custom.utf8).write(to: file)
    #expect(try Library(root: root).resourceDirectory(.tools, query: "设计").map(\.id) == ["notes"])
    #expect(try Data(contentsOf: file) == Data(custom.utf8))
    try Data(
      custom.replacingOccurrences(of: "https://example.org/notes", with: "file:///etc/hosts").utf8
    ).write(to: file)
    #expect(throws: LibraryIssue.self) { try library.resourceDirectory(.tools) }
  }
}
