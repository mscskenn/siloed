import path from 'node:path';
import { defineConfig, type Plugin } from 'vite';
import react from '@vitejs/plugin-react';
import { createApkMiddleware } from './server/apkMiddleware';

const DEFAULT_LOCAL_APK = path.resolve(
  __dirname,
  '../build/app/outputs/flutter-apk/app-release.apk'
);

export { createApkMiddleware };

function localApkPlugin(): Plugin {
  const middleware = createApkMiddleware(DEFAULT_LOCAL_APK);
  return {
    name: 'siloed-local-apk-server',
    configureServer(server) {
      server.middlewares.use(middleware);
    },
    configurePreviewServer(server) {
      server.middlewares.use(middleware);
    },
  };
}

export default defineConfig({
  base: process.env.VITE_BASE_PATH || '/',
  plugins: [react(), localApkPlugin()],
  build: {
    outDir: 'dist',
    sourcemap: false,
  },
});
