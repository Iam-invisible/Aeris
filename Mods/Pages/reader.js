(() => {
  if (globalThis.readerPane) { readerPane.remove(); globalThis.readerPane = null; return true }
  const article = new Readability(document.cloneNode(true)).parse()
  if (!article?.textContent) return false
  const pane = document.createElement('dialog')
  pane.style.cssText = 'background:#faf8ef;color:#282e28;border:0;border-radius:16px;padding:40px 64px;width:min(680px,70vw);max-height:82vh;overflow:auto;font:21px/1.7 Georgia;white-space:pre-wrap'
  const close = document.createElement('button')
  close.textContent = 'Done'
  close.style.cssText = 'position:sticky;top:0;float:right;padding:6px 14px'
  close.onclick = () => pane.close()
  pane.onclose = () => { pane.remove(); globalThis.readerPane = null }
  const heading = document.createElement('h2')
  heading.textContent = article.title
  pane.append(close, heading, document.createTextNode(article.textContent.trim()))
  document.body.append(pane)
  globalThis.readerPane = pane
  pane.showModal()
  return true
})()
