import Combine
import DesignLibrary
import WebKit

// All browser-side state lives in a world that imported page scripts cannot call.
@MainActor let prototypePickerWorld = WKContentWorld.world(name: "DesignSpec.PrototypePicker")
let prototypePickerMessage = "prototypeElement"

let prototypePickerScript = #"""
(() => {
  let active = false;
  let marked;
  let picked;
  function mark(node) {
    if (marked) {
      const [el, outline, offset] = marked;
      el.style.outline = outline;
      el.style.outlineOffset = offset;
      marked = null;
    }
    if (node) {
      marked = [node, node.style.outline, node.style.outlineOffset];
      node.style.outline = "2px solid #168065";
      node.style.outlineOffset = "3px";
    }
  }
  function textNode(node) {
    const visible = Array.from(node.childNodes)
      .filter(child => child.nodeType === Node.TEXT_NODE && child.data.trim());
    return visible.length === 1 ? visible[0] : null;
  }
  function locate(node) {
    const path = [];
    let elementID = null;
    for (let el = node; el; el = el.parentElement) {
      if (el.id && el.id.length <= 512 && document.querySelectorAll("#" + CSS.escape(el.id)).length === 1) {
        path.unshift("#" + CSS.escape(el.id));
        if (el === node) elementID = el.id;
        break;
      }
      const siblings = el.parentElement?.children;
      const position = siblings ? Array.prototype.indexOf.call(siblings, el) + 1 : 1;
      path.unshift(CSS.escape(el.localName) + ":nth-child(" + position + ")");
    }
    return {selector: path.join(" > "), elementID, tag: node.localName};
  }
  function context(node) {
    const region = node.parentElement?.closest("tr,li,article,section,[role=row]") || node.parentElement;
    let nearby = "";
    if (region) {
      const walk = node.ownerDocument.createTreeWalker(region, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT, {
        acceptNode(el) {
          if (el === node || (el.nodeType === Node.ELEMENT_NODE && el.matches("script,style,template,output"))) {
            return NodeFilter.FILTER_REJECT;
          }
          return el.nodeType === Node.TEXT_NODE ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_SKIP;
        }
      });
      for (let el = walk.nextNode(); el && nearby.length < 400; el = walk.nextNode()) {
        const part = el.data.trim();
        if (part) nearby += " " + part.replace(/\s+/g, " ").slice(0, 400);
      }
    }
    const labels = [];
    for (let el = node; el && el !== document.body && labels.length < 16; el = el.parentElement) {
      if (el.localName === "body" || el.localName === "html") break;
      const attrs = [...el.attributes].filter(attr =>
        ["id", "name", "href", "onclick"].includes(attr.name) || attr.name.startsWith("data-"))
        .map(attr => [attr.name, attr.value.slice(0, 160)]).sort();
      labels.push([el.localName, attrs]);
    }
    return JSON.stringify({nearby: nearby.trim().slice(0, 400), labels}).slice(0, 2200);
  }
  function select(event) {
    if (!active || !event.isTrusted || !(event.target instanceof Element)) return;
    const outer = event.target.closest("a,button,summary,label,h1,h2,h3,h4,p,[role=button]") || event.target;
    const node = !textNode(outer) && textNode(event.target) ? event.target : outer;
    if (!(node instanceof HTMLElement) || node === document.body || node === document.documentElement) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    const text = textNode(node);
    picked = node;
    mark(node);
    window.webkit.messageHandlers.prototypeElement.postMessage({
      ...locate(node),
      context: context(node),
      text: (text?.data.trim() || node.getAttribute("aria-label") || node.innerText || "").trim().slice(0, 480),
      editable: !!text && text.data.trim().length <= 480 && !node.isContentEditable &&
        !node.closest("script,style,textarea,code,pre,[contenteditable=true]")
    });
  }
  // Register before any imported page handlers so picking never activates a link or action.
  for (const type of ["pointerdown", "pointerup", "mousedown", "mouseup"]) {
    window.addEventListener(type, event => {
      if (!active || !event.isTrusted) return;
      event.preventDefault();
      event.stopImmediatePropagation();
    }, true);
  }
  window.addEventListener("click", select, true);
  window.addEventListener("keydown", event => {
    if (event.key === "Enter") select(event);
  }, true);
  globalThis.designspecPicker = {
    activate(value) {
      active = value;
      if (!value) mark(null);
    },
    reveal(selector, tag, expectedContext) {
      const nodes = document.querySelectorAll(selector);
      if (nodes.length !== 1 || nodes[0].localName !== tag || !(nodes[0] instanceof HTMLElement) ||
          context(nodes[0]) !== expectedContext) return false;
      nodes[0].scrollIntoView({block: "center", inline: "nearest"});
      mark(nodes[0]);
      return true;
    },
    edit(source, selector, tag, previous, expectedContext, replacement) {
      const parsed = new DOMParser().parseFromString(source, "text/html");
      const nodes = parsed.querySelectorAll(selector);
      const live = document.querySelectorAll(selector);
      if (nodes.length !== 1 || live.length !== 1 || live[0] !== picked || nodes[0].localName !== tag ||
          context(nodes[0]) !== expectedContext || context(picked) !== expectedContext) return null;
      const old = textNode(nodes[0]);
      if (!old || old.data.trim() !== previous || textNode(live[0])?.data.trim() !== previous) return null;
      const prefix = old.data.match(/^\s*/u)[0];
      const suffix = old.data.match(/\s*$/u)[0];
      old.data = prefix + replacement + suffix;
      if (nodes[0].getAttribute("aria-label") === previous) nodes[0].setAttribute("aria-label", replacement);
      return Array.from(parsed.childNodes, node => {
        if (node.nodeType === Node.DOCUMENT_TYPE_NODE) return new XMLSerializer().serializeToString(node);
        if (node.nodeType === Node.COMMENT_NODE) return "<!--" + node.data + "-->";
        return node.outerHTML;
      }).join("\n");
    }
  };
})();
"""#

@MainActor
final class PrototypePreviewSession: ObservableObject {
  struct Selection: Identifiable {
    let id = UUID()
    let url: URL
    let source: String
    let element: PrototypeElement
    var filename: String { url.lastPathComponent }
  }

  @Published private(set) var picking = false
  @Published var selection: Selection?
  @Published var error = ""
  weak var webView: WKWebView?
  private var pendingReveal: PrototypeComment?

  func togglePicking() {
    picking.toggle()
    let value = picking
    Task {
      do { _ = try await run("designspecPicker.activate(value)", ["value": value]) }
      catch { picking = false; self.error = error.localizedDescription }
    }
  }

  func select(url: URL, source: String, element: PrototypeElement) {
    guard picking else { return }
    selection = Selection(url: url, source: source, element: element)
  }

  func dismissSelection() {
    picking = false
    Task { _ = try? await run("designspecPicker.activate(false)") }
  }

  func loaded() {
    if let comment = pendingReveal {
      pendingReveal = nil
      if webView?.url == comment.pageURL { mark(comment) }
      else { error = "无法打开批注所在的页面。" }
    } else if picking {
      Task { _ = try? await run("designspecPicker.activate(true)") }
    }
  }

  func reveal(_ comment: PrototypeComment, pages: [String: String]) {
    let url = comment.pageURL
    guard pages[comment.filename] != nil, url.scheme == "designspec-page", url.host == "preview",
      url.path == "/" + comment.filename, url.user == nil, url.password == nil, url.port == nil
    else {
      error = "批注所在的页面已不存在。"
      return
    }
    if webView?.url == url {
      mark(comment)
    } else {
      pendingReveal = comment
      webView?.load(URLRequest(url: url))
    }
  }

  func editedHTML(_ pick: Selection, replacement: String) async throws -> String {
    guard webView?.url == pick.url,
      let result = try await run("designspecPicker.edit(source, selector, tag, previous, context, replacement)", [
        "source": pick.source, "selector": pick.element.selector, "tag": pick.element.tag,
        "previous": pick.element.text, "context": pick.element.context, "replacement": replacement,
      ]) as? String
    else { throw LibraryIssue("这段文字由页面动态生成，或位置已变更。可以添加批注交给 Codex 修改。") }
    return result
  }

  private func mark(_ comment: PrototypeComment) {
    Task {
      do {
        let result = try await run("designspecPicker.reveal(selector, tag, context)", [
          "selector": comment.element.selector, "tag": comment.element.tag, "context": comment.element.context,
        ])
        if result as? Bool != true { error = "页面中的元素或上下文已变更，请重新确认批注位置。" }
      } catch { self.error = error.localizedDescription }
    }
  }

  private func run(_ expression: String, _ arguments: [String: Any] = [:]) async throws -> Any? {
    guard let webView else { throw LibraryIssue("原型预览尚未打开。") }
    return try await webView.callAsyncJavaScript(
      "return " + expression, arguments: arguments, in: nil, contentWorld: prototypePickerWorld)
  }
}
