(async () => {
  const video = document.querySelector("video")
  if (!video) return false
  if (document.pictureInPictureElement) await document.exitPictureInPicture()
  else if (video.requestPictureInPicture) await video.requestPictureInPicture()
  else video.webkitSetPresentationMode("picture-in-picture")
  return true
})()
