importScripts('snapshot.js');
const hostName = 'local.designspec.capture';
let port = null, pending = new Map(), busy = false, polling = false,
    timer = null;
const shared = new Map();
const restored =
    chrome.storage.session.get('shared').then(({shared: entries = []}) => {
      for (const tab of entries) shared.set(tab.id, tab)
    });
const persist = () =>
    chrome.storage.session.set({shared: [...shared.values()]});
function forget(id) {
  if (shared.delete(id)) void persist()
}
chrome.tabs.onRemoved.addListener(forget);
chrome.tabs.onUpdated.addListener((id, changes) => {
  if (changes.status === 'loading' || changes.url) forget(id)
});

function rpc(payload) {
  if (!port) {
    port = chrome.runtime.connectNative(hostName);
    port.onMessage.addListener(reply => {
      const job = pending.get(reply.id);
      if (!job) return;
      pending.delete(reply.id);
      clearTimeout(job.timer);
      if (reply.error)
        job.reject(Error(reply.error));
      else
        job.resolve(reply);
    });
    port.onDisconnect.addListener(() => {
      const message = chrome.runtime.lastError?.message || '本机连接已断开';
      port = null;
      for (const job of pending.values()) {
        clearTimeout(job.timer);
        job.reject(Error(message))
      }
      pending.clear();
    });
  }
  const id = crypto.randomUUID();
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      pending.delete(id);
      reject(Error('本机连接超时'))
    }, 12000);
    pending.set(id, {resolve, reject, timer});
    try {
      port.postMessage({...payload, id})
    } catch (error) {
      clearTimeout(timer);
      pending.delete(id);
      reject(error)
    }
  });
}
async function describeDocument() {
  const loc = new URL(location.href), safe = new URL(loc.origin + loc.pathname);
  for (const key of ['page', 'view', 'tab', 'lang', 'sort']) {
    const val = loc.searchParams.get(key);
    if (val && /^[a-z0-9_-]{1,60}$/i.test(val)) safe.searchParams.set(key, val);
  }
  const route = loc.hash.split('?')[0];
  if (/^#\/[a-z0-9_/-]{1,180}$/i.test(route)) safe.hash = route;
  return {url: safe.href, title: document.title, locationKey: loc.href};
}
async function locationDigest(value) {
  const hash =
      await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value));
  return Array.from(new Uint8Array(hash)).join('.');
}
async function identifyTab(id) {
  const [result] = await chrome.scripting.executeScript(
      {target: {tabId: id}, func: describeDocument});
  if (!/^https?:\/\//.test(result.result.url))
    throw Error('请选择 HTTP 或 HTTPS 网页');
  return {
    id,
    key: crypto.randomUUID(),
    documentId: result.documentId,
    ...result.result,
    locationKey: await locationDigest(result.result.locationKey)
  };
}
async function capture(tab, mode, request) {
  if (busy) throw Error('正在采集另一页面，请稍后再试');
  busy = true;
  const current = await chrome.tabs.get(tab.id).catch(() => null);
  let previous, switchedAway = false;
  const onSwitch = event => {
    if (current && event.windowId === current.windowId &&
        event.tabId !== tab.id)
      switchedAway = true
  };
  try {
    if (!current) throw Error('标签页已关闭');
    previous = (await chrome.tabs.query(
        {active: true, windowId: current.windowId}))[0];
    if (previous?.id !== tab.id)
      await chrome.tabs.update(tab.id, {active: true});
    const active = async () =>
        (await chrome.tabs.query({active: true, windowId: current.windowId}))[0]
            ?.id;
    chrome.tabs.onActivated.addListener(onSwitch);
    const target = {tabId: tab.id, documentIds: [tab.documentId]};
    const [snapshot] =
        await chrome.scripting.executeScript({target, func: snapshotDesign});
    const [before] =
        await chrome.scripting.executeScript({target, func: describeDocument});
    if (!snapshot?.result || !before?.result ||
        await locationDigest(before.result.locationKey) !== tab.locationKey ||
        await active() !== tab.id)
      throw Error('目标页面已变化，请重新共享');
    const screenshot =
        await chrome.tabs.captureVisibleTab(current.windowId, {format: 'png'});
    const [checked] =
        await chrome.scripting.executeScript({target, func: describeDocument});
    if ((request && shared.get(tab.id)?.key !== tab.key) || switchedAway ||
        !checked?.result ||
        await locationDigest(checked.result.locationKey) !== tab.locationKey ||
        await active() !== tab.id)
      throw Error('采集时页面已切换，请重试');
    return await rpc({
      action: 'save',
      key: tab.key,
      request,
      mode,
      capture: {...snapshot.result, url: tab.url, screenshot}
    });
  } finally {
    busy = false;
    chrome.tabs.onActivated.removeListener(onSwitch);
    if (previous && current && previous.id !== tab.id &&
        (await chrome.tabs.query({active: true, windowId: current.windowId}))[0]
                ?.id === tab.id) {
      await chrome.tabs.update(previous.id, {active: true}).catch(() => {});
    }
  }
}
async function poll() {
  if (polling) return;
  polling = true;
  clearTimeout(timer);
  timer = null;
  await restored;
  try {
    const reply = await rpc({
      action: 'poll',
      tabs: [...shared.values()].map(({key, title, url}) => ({key, title, url}))
    });
    if (reply.request) {
      const tab = [...shared.values()].find(t => t.key === reply.key);
      try {
        if (!tab) throw Error('共享已取消');
        await capture(tab, 'capture', reply.request)
      } catch (error) {
        await rpc(
            {action: 'failed', request: reply.request, message: error.message})
      }
    }
  } catch {
  } finally {
    polling = false;
    if (shared.size) timer = setTimeout(poll, 1000)
  }
}
chrome.runtime.onMessage.addListener((msg, sender, respond) => {
  if (sender.url !== chrome.runtime.getURL('popup.html')) return;
  (async () => {
    await restored;
    if (msg.action === 'stop') {
      forget(msg.tabId);
      void poll();
      return '已停止共享此页'
    }
    const tab = await identifyTab(msg.tabId);
    if (msg.action === 'share') {
      shared.set(tab.id, tab);
      await persist();
      if (!timer) void poll();
      await rpc({action: 'ping'});
      return '此页已共享，可在 Codex 中按名称选择。'
    }
    const result = await capture(tab, msg.action, null);
    return result.message;
  })().then(message => respond({message}), error => respond({
                                             message: error.message
                                           }));
  return true;
});
restored.then(() => {
  if (shared.size) void poll()
});
