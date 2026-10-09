import { resolve } from 'path'
import { defineConfig, externalizeDepsPlugin } from 'electron-vite'
import react from '@vitejs/plugin-react'

export default defineConfig({
  main: { plugins: [externalizeDepsPlugin()] },
  preload: { plugins: [externalizeDepsPlugin()] },
  renderer: {
    resolve: { alias: { '@renderer': resolve('src/renderer/src'), '@shared': resolve('src/shared') } },
    plugins: [react()],
    build: {
      rollupOptions: {
        // Four pages: the app, the floating camera window, the click dot and the area selector.
        input: {
          index: resolve('src/renderer/index.html'),
          camera: resolve('src/renderer/camera.html'),
          dot: resolve('src/renderer/dot.html'),
          area: resolve('src/renderer/area.html')
        }
      }
    }
  }
})
