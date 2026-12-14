import { defineConfig } from "vite";
import fs from "node:fs";
import path from "node:path";

// The Godot project root (this web/ folder lives inside it).
const godotRoot = path.resolve(__dirname, "..");

export default defineConfig({
  build: { target: "esnext" }, // allows top-level await in main.js
  resolve: {
    alias: {
      // Behavior scripts live in the Godot project (res://behaviors) so you can edit them in Godot.
      "@behaviors": path.join(godotRoot, "behaviors"),
      // Lets those files, which sit outside web/, import Babylon from web/node_modules.
      "@babylonjs": path.join(__dirname, "node_modules/@babylonjs"),
    },
  },
  server: { fs: { allow: [godotRoot] } },
  plugins: [
    {
      // Serves Godot assets during dev: res://models/tree.glb -> /godot/models/tree.glb
      name: "serve-godot-assets",
      configureServer(server) {
        server.middlewares.use("/godot", (req, res, next) => {
          const file = path.join(godotRoot, decodeURIComponent(req.url.split("?")[0]));
          if (!file.startsWith(godotRoot) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) return next();
          fs.createReadStream(file).pipe(res);
        });
      },
    },
  ],
});
