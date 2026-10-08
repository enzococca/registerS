// The window follows the cursor (moved by the main process); here only the click pulse.
const dot = document.getElementById('dot')!
window.api.onDotPress((pressed) => {
  dot.classList.toggle('pressed', pressed)
  if (!pressed) return
  const ring = document.createElement('div')
  ring.className = 'ring'
  ring.addEventListener('animationend', () => ring.remove())
  document.body.appendChild(ring)
})
