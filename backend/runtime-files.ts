import { resolve } from "node:path";

// Bun places the explicitly embedded assets beside the compiled entrypoint.
export const runtimeRoot = resolve(import.meta.dir, Bun.embeddedFiles.length ? "." : "..");
