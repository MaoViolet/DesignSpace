import SwiftUI
import WebKit

struct OfflinePreview: NSViewRepresentable {
  let html: String
  final class Coordinator: NSObject, WKNavigationDelegate {
    var source: String?
    var ready = false
    func webView(
      _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
      decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
      guard action.targetFrame?.isMainFrame == true,
        action.request.url?.scheme == "about"
      else {
        decisionHandler(.cancel)
        return
      }
      decisionHandler(.allow)
    }
  }

  func makeCoordinator() -> Coordinator { Coordinator() }
  func makeNSView(context: Context) -> WKWebView {
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    let view = WKWebView(frame: .zero, configuration: config)
    let state = context.coordinator
    view.navigationDelegate = state
    let rules = """
      [{"trigger":{"url-filter":".*"},"action":{"type":"block"}},
       {"trigger":{"url-filter":"^about:blank"},"action":{"type":"ignore-previous-rules"}},
       {"trigger":{"url-filter":"^data:"},"action":{"type":"ignore-previous-rules"}},
       {"trigger":{"url-filter":"^blob:"},"action":{"type":"ignore-previous-rules"}}]
      """
    WKContentRuleListStore.default().compileContentRuleList(
      forIdentifier: "DesignSpecOffline1", encodedContentRuleList: rules
    ) { list, _ in
      guard let list else {
        view.loadHTMLString("<p>无法加载离线预览规则。</p>", baseURL: nil)
        return
      }
      config.userContentController.add(list)
      state.ready = true
      if let source = state.source { view.loadHTMLString(source, baseURL: nil) }
    }
    return view
  }

  func updateNSView(_ view: WKWebView, context: Context) {
    let state = context.coordinator
    guard state.source != html else { return }
    state.source = html
    if state.ready { view.loadHTMLString(html, baseURL: nil) }
  }
}
