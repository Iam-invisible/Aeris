(() => {
  const v = document.querySelector('video')
  if (!v) return false
  if (globalThis.lecture) { lecture.remove(); globalThis.lecture = null; return true }
  const box = document.createElement('aside')
  box.style.cssText = 'position:fixed;z-index:2147483647;right:22px;bottom:22px;background:#edf4eb;color:#212c23;padding:16px;border-radius:14px'
  const speed = document.createElement('select')
  for (const rate of [0.75,1,1.25,1.5,1.75,2]) speed.add(new Option(rate+'×',rate,false,rate === v.playbackRate))
  speed.onchange = () => { v.playbackRate = Number(speed.value) }
  const note = document.createElement('textarea')
  note.style.cssText = 'display:block;width:270px;height:160px;margin-top:12px'
  note.placeholder = 'Temporary notes • copy before leaving'
  const stamp = document.createElement('button')
  stamp.textContent = 'Add timestamp'
  stamp.onclick = () => { note.value += '\n' + Math.floor(v.currentTime / 60) + ':' + String(Math.floor(v.currentTime % 60)).padStart(2,'0') + ' '; note.focus() }
  box.append(speed,stamp,note)
  document.body.append(box)
  globalThis.lecture = box
  return true
})()
