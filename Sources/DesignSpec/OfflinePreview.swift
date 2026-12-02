import SwiftUI
import WebKit

struct OfflinePreview: NSViewRepresentable {
  let html: String
  var linkedPages: [String: String] = [:]
  final class Coordinator: NSObject, WKNavigationDelegate, WKURLSchemeHandler {
    var source: String?
    var linkedPages: [String: String] = [:]
    var ready = false
    func load(_ view: WKWebView) {
      if linkedPages["index.html"] != nil {
        view.load(URLRequest(url: URL(string: "designspec-page://preview/index.html")!))
      } else if let source {
        view.loadHTMLString(source, baseURL: nil)
      }
    }
    func webView(_ view: WKWebView, start task: WKURLSchemeTask) {
      guard let url = task.request.url, url.host == "preview",
        let html = linkedPages[String(url.path.dropFirst())]
      else {
        task.didFailWithError(URLError(.fileDoesNotExist))
        return
      }
      let data = Data(html.utf8)
      task.didReceive(
        URLResponse(
          url: url, mimeType: "text/html", expectedContentLength: data.count,
          textEncodingName: "utf-8"))
      task.didReceive(data)
      task.didFinish()
    }
    func webView(_ view: WKWebView, stop task: WKURLSchemeTask) {}

    func webView(
      _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
      decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
      if action.targetFrame == nil, action.navigationType == .linkActivated,
        let url = action.request.url, url.scheme == "designspec-page", url.host == "preview",
        linkedPages[String(url.path.dropFirst())] != nil
      {
        decisionHandler(.cancel)
        webView.load(action.request)
        return
      }
      guard action.targetFrame?.isMainFrame == true,
        ["about", "designspec-page"].contains(action.request.url?.scheme)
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
    config.setURLSchemeHandler(context.coordinator, forURLScheme: "designspec-page")
    let view = WKWebView(frame: .zero, configuration: config)
    let state = context.coordinator
    view.navigationDelegate = state
    let rules = """
      [{"trigger":{"url-filter":".*"},"action":{"type":"block"}},
       {"trigger":{"url-filter":"^about:blank"},"action":{"type":"ignore-previous-rules"}},
       {"trigger":{"url-filter":"^designspec-page://preview/"},"action":{"type":"ignore-previous-rules"}},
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
      state.load(view)
    }
    return view
  }

  func updateNSView(_ view: WKWebView, context: Context) {
    let state = context.coordinator
    guard state.source != html || state.linkedPages != linkedPages else { return }
    state.linkedPages = linkedPages
    state.source = html
    if state.ready { state.load(view) }
  }
}
