// Floating camera window: it is on screen, so the screen recording picks it up.
const video = document.getElementById('v') as HTMLVideoElement
navigator.mediaDevices
  .getUserMedia({ video: { width: { ideal: 640 }, height: { ideal: 480 }, facingMode: 'user' }, audio: false })
  .then((stream) => (video.srcObject = stream))
  .catch((e) => console.error('camera', e))
