import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// In development the Worker runs on :8787 (wrangler dev); proxy API + WebSocket traffic to it.
export default defineConfig({
  plugins: [react()],
  server: {
    port: 5173,
    proxy: {
      "/api": { target: "http://localhost:8787", ws: true, changeOrigin: true },
    },
  },
});
