const status = document.querySelector('#status');
for (const button of document.querySelectorAll('button')) {
  button.onclick = async () => {
    for (const b of document.querySelectorAll('button')) b.disabled = true;
    try {
      const tab =
          (await chrome.tabs.query({active: true, currentWindow: true}))[0];
      const reply =
          await chrome.runtime.sendMessage({action: button.id, tabId: tab.id});
      status.textContent = reply.message;
    } catch (error) {
      status.textContent = error.message
    } finally {
      for (const b of document.querySelectorAll('button')) b.disabled = false
    }
  };
}
