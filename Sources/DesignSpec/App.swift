import DesignLibrary
import SwiftUI

@main
struct DesignSpecApp: App {
  private let store: Result<Library, Error> = Result { try Library() }

  var body: some Scene {
    WindowGroup("DesignSpec") {
      switch store {
      case .success(let library): LibraryView(library: library)
      case .failure(let error):
        ContentUnavailableView(
          "无法打开设计库", systemImage: "folder.badge.questionmark",
          description: Text(error.localizedDescription))
      }
    }
    .windowStyle(.hiddenTitleBar)
    .defaultSize(width: 1366, height: 913)
  }
}
