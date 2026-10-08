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
        // Three pages: the app, the floating camera window and the click dot.
        input: {
          index: resolve('src/renderer/index.html'),
          camera: resolve('src/renderer/camera.html'),
          dot: resolve('src/renderer/dot.html')
        }
      }
    }
  }
})
