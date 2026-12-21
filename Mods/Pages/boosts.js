(() => {
  globalThis.stopPicking?.()
  const pick = event => {
    event.preventDefault()
    event.stopImmediatePropagation()
    if (![document.body,document.documentElement].includes(event.target)) {
      const node = event.target
      const previous = node.style.cssText
      node.style.setProperty('display','none','important')
      ;(globalThis.undoList ??= []).push(() => node.style.cssText = previous)
    }
    stopPicking()
  }
  globalThis.stopPicking = () => document.removeEventListener('click',pick,true)
  document.addEventListener('click',pick,true)
  return true
})()
