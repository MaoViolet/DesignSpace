// Runs in the isolated world of a document explicitly shared from the toolbar.
function snapshotDesign() {
  if ([
        ...document.querySelectorAll(
            'input[type=password],input[autocomplete=one-time-code],input[autocomplete^="cc-"]')
      ]
          .some(
              el => el.getClientRects().length &&
                  getComputedStyle(el).visibility !== 'hidden')) {
    throw Error('页面包含可见的敏感输入框，请先关闭该表单再采集。');
  }
  const missing = new Set();
  const colors = new Map();
  const fonts = new Map();
  const ignored = new Set([
    'SCRIPT', 'STYLE', 'LINK', 'META', 'BASE', 'HEAD', 'TEMPLATE', 'NOSCRIPT'
  ]);
  const allowed = new Set(
      'a abbr article aside b blockquote br button caption code dd details div dl dt em figcaption figure footer h1 h2 h3 h4 h5 h6 header hr i img input select textarea option label li main nav ol p pre section small span strong summary table tbody td th thead time tr ul'
          .split(' '));
  const styles =
      ('display position top left right bottom z-index box-sizing width height min-width max-width min-height max-height margin padding border border-radius border-collapse border-spacing background-color color font-family font-size font-style font-weight line-height letter-spacing text-align text-decoration white-space vertical-align overflow overflow-wrap flex-direction flex-wrap flex-grow flex-shrink flex-basis align-items align-self justify-content gap grid-template-columns grid-template-rows grid-column grid-row object-fit box-shadow opacity')
          .split(' ');
  const out = document.implementation.createHTMLDocument(document.title);
  out.documentElement.lang = document.documentElement.lang;
  const count = (map, value) => map.set(value, (map.get(value) || 0) + 1);
  const ranked =
      map => [...map].sort((a, b) => b[1] - a[1]).slice(0, 8).map(([
                                                                    value
                                                                  ]) => value);
  let nodes = 0;
  let imageBytes = 0;

  function copy(node) {
    if (node.nodeType === Node.TEXT_NODE)
      return out.createTextNode(node.textContent);
    if (!(node instanceof Element) || ignored.has(node.tagName)) return null;
    if (++nodes > 16000) throw Error('页面内容过大，请选择更小的页面。');
    const css = getComputedStyle(node);
    if (css.display === 'none' || css.visibility === 'hidden') return null;
    const tag = node.localName.toLowerCase();
    if ([
          'iframe', 'object', 'embed', 'video', 'canvas', 'svg', 'audio'
        ].includes(tag)) {
      missing.add('需补充可见的 ' + tag + ' 内容');
      return null;
    }
    if (tag === 'input' && node.type === 'hidden') return null;
    if (['input', 'select', 'textarea', 'button', 'form'].includes(tag))
      missing.add('需重建并验证表单或按钮交互');
    if (tag === 'a' && node.hasAttribute('href'))
      missing.add('需确认并重建页面导航');
    if (node.shadowRoot) missing.add('需复核含 Shadow DOM 的组件');
    const element = out.createElement(allowed.has(tag) ? tag : 'div');
    for (const property of styles) {
      const value = css.getPropertyValue(property);
      if (value && !/url\s*\(/i.test(value))
        element.style.setProperty(property, value);
    }
    if (css.backgroundImage !== 'none') {
      if (/url\s*\(/i.test(css.backgroundImage))
        missing.add('需补充背景图片');
      else
        element.style.backgroundImage = css.backgroundImage;
    }
    for (const pseudo of ['::before', '::after']) {
      const content = getComputedStyle(node, pseudo).content;
      if (content && !['none', 'normal', '""', '\'\''].includes(content))
        missing.add('需核对伪元素内容');
    }
    for (const color of [css.color, css.backgroundColor]) {
      const rgb = color.match(/^rgb\((\d+),\s*(\d+),\s*(\d+)\)$/);
      if (rgb)
        count(
            colors,
            '#' +
                rgb.slice(1)
                    .map(n => (+n).toString(16).padStart(2, '0'))
                    .join(''));
    }
    if (node.childNodes.length && css.fontFamily) count(fonts, css.fontFamily);
    if (tag === 'img') {
      element.alt = node.alt;
      try {
        if (!node.complete || !node.naturalWidth) throw Error();
        const canvas = document.createElement('canvas');
        const scale =
            Math.min(1, 1600 / Math.max(node.naturalWidth, node.naturalHeight));
        canvas.width = Math.max(1, Math.round(node.naturalWidth * scale));
        canvas.height = Math.max(1, Math.round(node.naturalHeight * scale));
        canvas.getContext('2d').drawImage(
            node, 0, 0, canvas.width, canvas.height);
        const src = canvas.toDataURL('image/png');
        imageBytes += src.length;
        if (imageBytes > 5000000) throw Error();
        element.src = src;
      } catch {
        missing.add('需补充图片：' + (node.alt || '未命名图片'));
      }
    }
    if (tag === 'input' || tag === 'textarea') {
      if (tag === 'input')
        element.type =
            ['checkbox', 'radio', 'range', 'search', 'number', 'date'].includes(
                node.type) ?
            node.type :
            'text';
      element.placeholder = node.placeholder || '';
      return element;
    }
    if (tag === 'details') element.open = node.open;
    if (tag === 'td' || tag === 'th') {
      element.colSpan = node.colSpan;
      element.rowSpan = node.rowSpan;
    }
    for (const child of node.childNodes) {
      const clone = copy(child);
      if (clone) element.append(clone);
    }
    return element;
  }
  if (document.fonts && [...document.fonts].some(f => f.status === 'loaded'))
    missing.add('网页字体需核对许可并内嵌，当前使用本机回退字体');
  const root = copy(document.body);
  if (!root) throw Error('页面没有可采集的正文');
  out.body.style.margin = '0';
  out.body.append(root);
  out.head.insertAdjacentHTML(
      'afterbegin',
      '<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">');
  const html = '<!doctype html>' + out.documentElement.outerHTML;
  if (html.length > 11000000) throw Error('快照超出大小限制');
  return {
    title: document.title || location.hostname,
    url: location.origin + location.pathname,
    html,
    colors: ranked(colors),
    fonts: ranked(fonts),
    missing: [...missing]
  };
}
