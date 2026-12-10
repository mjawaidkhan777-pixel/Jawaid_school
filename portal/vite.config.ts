import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

// In development the portal runs on :5173 and forwards /api to the backend on :3000.
export default defineConfig({
  plugins: [react()],
  server: { proxy: { '/api': 'http://localhost:3000', '/media': 'http://localhost:3000' } },
});
