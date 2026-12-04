import DesignLibrary
import SwiftUI
import WebKit

struct OfflinePreview: NSViewRepresentable {
  let html: String
  var linkedPages: [String: String] = [:]
  var feedback: PrototypePreviewSession?
  var allowsSnapshotScripts = false
  var onSnapshot: ((NSImage) -> Void)?
  final class Coordinator: NSObject, WKNavigationDelegate, WKURLSchemeHandler, WKScriptMessageHandler {
    var source: String?
    var linkedPages: [String: String] = [:]
    var ready = false
    weak var feedback: PrototypePreviewSession?
    var onSnapshot: ((NSImage) -> Void)?
    func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) {
      feedback?.loaded()
      guard let onSnapshot else { return }
      let config = WKSnapshotConfiguration()
      config.snapshotWidth = 600
      view.takeSnapshot(with: config) { image, _ in
        if let image, self.onSnapshot != nil { onSnapshot(image) }
      }
    }
    func load(_ view: WKWebView) {
      if linkedPages["index.html"] != nil {
        let current = view.url.flatMap {
          $0.scheme == "designspec-page" && $0.host == "preview" && linkedPages[$0.lastPathComponent] != nil
            ? $0 : nil
        }
        view.load(URLRequest(url: current ?? URL(string: "designspec-page://preview/index.html")!))
      } else if let source {
        view.loadHTMLString(source, baseURL: nil)
      }
    }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
      guard let feedback, message.name == prototypePickerMessage, message.frameInfo.isMainFrame,
        let url = feedback.webView?.url, url.scheme == "designspec-page", url.host == "preview",
        message.frameInfo.request.url?.path == url.path,
        let source = linkedPages[url.lastPathComponent],
        let fields = message.body as? [String: Any],
        let selector = fields["selector"] as? String, let tag = fields["tag"] as? String,
        let text = fields["text"] as? String, let editable = fields["editable"] as? Bool,
        let context = fields["context"] as? String,
        let element = PrototypeElement(
          selector: selector, elementID: fields["elementID"] as? String,
          tag: tag, text: text, editable: editable, context: context)
      else { return }
      feedback.select(url: url, source: source, element: element)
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
      if action.targetFrame?.isMainFrame == false,
        action.request.url?.absoluteString == "about:srcdoc"
      {
        decisionHandler(.allow)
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
    config.defaultWebpagePreferences.allowsContentJavaScript = onSnapshot == nil || allowsSnapshotScripts
    config.websiteDataStore = .nonPersistent()
    config.setURLSchemeHandler(context.coordinator, forURLScheme: "designspec-page")
    if feedback != nil {
      config.userContentController.add(context.coordinator, contentWorld: prototypePickerWorld, name: prototypePickerMessage)
      config.userContentController.addUserScript(WKUserScript(
        source: prototypePickerScript, injectionTime: .atDocumentStart, forMainFrameOnly: true,
        in: prototypePickerWorld))
    }
    let view = WKWebView(frame: .zero, configuration: config)
    feedback?.webView = view
    context.coordinator.feedback = feedback
    let state = context.coordinator
    view.navigationDelegate = state
    state.onSnapshot = onSnapshot
    let rules = """
      [{"trigger":{"url-filter":".*"},"action":{"type":"block"}},
       {"trigger":{"url-filter":"^about:blank"},"action":{"type":"ignore-previous-rules"}},
       {"trigger":{"url-filter":"^about:srcdoc"},"action":{"type":"ignore-previous-rules"}},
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
      view.configuration.userContentController.add(list)
      state.ready = true
      state.load(view)
    }
    return view
  }

  static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
    coordinator.onSnapshot = nil
    if coordinator.feedback != nil {
      view.configuration.userContentController.removeScriptMessageHandler(
        forName: prototypePickerMessage, contentWorld: prototypePickerWorld)
    }
    view.stopLoading()
  }

  func updateNSView(_ view: WKWebView, context: Context) {
    let state = context.coordinator
    guard state.source != html || state.linkedPages != linkedPages else { return }
    state.linkedPages = linkedPages
    state.source = html
    if state.ready { state.load(view) }
  }
}
