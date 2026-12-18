import { createRequire } from "node:module";
import { resolve, sep } from "node:path";
import { pathToFileURL } from "node:url";

// Godot 编辑器的工作目录不固定，隔离自测复制脚本后仍使用原项目锁定的 Node 依赖。
const sourceRoot = process.env.XIUXIAN_SIDECAR_SERVER_ROOT;
export const serverRoot = sourceRoot ? pathToFileURL(resolve(sourceRoot) + sep)
  : new URL("../../../../服务端/xiuxian-server/", import.meta.url);
export const serverRequire = createRequire(new URL("package.json", serverRoot));
serverRequire("tsx/esm/api").register();
