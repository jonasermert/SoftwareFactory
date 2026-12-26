import { defineConfig } from "vite";
import tailwind from "@tailwindcss/vite";
import { createHash } from "node:crypto";
import { execFileSync } from "node:child_process";
import {
  existsSync,
  readdirSync,
  statSync,
  readFileSync,
  cpSync,
  writeFileSync,
} from "node:fs";
const outDir = "../factory_dashboard/build/web";
function revision() {
  if (existsSync("../../.git")) {
    try {
      return execFileSync("git", ["rev-parse", "HEAD"], {
        cwd: "../..",
        encoding: "utf8",
      }).trim();
    } catch {
      return null;
    }
  }
  return process.env.FACTORY_BUILD_SHA || null;
}
export default defineConfig({
  plugins: [
    tailwind(),
    {
      name: "factory-assets",
      writeBundle() {
        cpSync("../factory_dashboard/assets/fonts", outDir + "/fonts", {
          recursive: true,
        });
        const hashes: Record<string, string> = {};
        for (const name of readdirSync(outDir, {
          recursive: true,
          encoding: "utf8",
        })) {
          const path = outDir + "/" + name;
          if (name !== "version.json" && statSync(path).isFile()) {
            hashes[name.replaceAll("\\", "/")] = createHash("sha256")
              .update(readFileSync(path))
              .digest("hex");
          }
        }
        writeFileSync(
          outDir + "/version.json",
          JSON.stringify({
            commit: revision(),
            hashes,
            version: readFileSync("../../VERSION", "utf8").trim(),
          }),
        );
      },
    },
  ],
  build: {
    outDir,
    emptyOutDir: true,
    license: { fileName: "NOTICES.md" },
    rollupOptions: {
      output: {
        entryFileNames: "factory.js",
        chunkFileNames: (chunk) =>
          chunk.isDynamicEntry ? "[name].js" : "shared.js",
        assetFileNames: "assets/[name][extname]",
      },
    },
  },
});
