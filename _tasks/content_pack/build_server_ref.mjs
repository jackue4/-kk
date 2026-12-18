// PF-60：只为量「服务端入口有多大」，把 PF-43 实验目录的平台入口打成单文件 ESM，输出到 PF-60 自己的目录。
// 做法照抄 服务端/spike-pf43/platform/build.mjs 的服务端那一段（bundle、packages external、node22、esm），
// 但只读 PF-43 的源码、只用它已装好的 esbuild，不往它的目录写任何东西（write:false，自己写到 --out）。
//
// 用法：
//   node 游戏源码/_tasks/content_pack/build_server_ref.mjs <spike-pf43 目录> <aihago 目录> <输出 server.mjs> [--kit-only]
// --kit-only：PF-43 的游戏房间还没写完时，只把平台 Agones Kit 本体打成单文件，量「Kit 占服务端入口多少」。
// --placeholder：Kit + 十几行回声房，作为平台 ZIP 里的占位服务端入口（PF-43 没好时用）。只打包量尺寸，没有运行过。
// 失败就退出 1。
import { mkdir, writeFile } from "node:fs/promises";
import path from "node:path";
import { pathToFileURL } from "node:url";

const [spike, aihago, out, mode] = process.argv.slice(2);
const kitOnly = mode === "--kit-only";
const placeholder = mode === "--placeholder";
// 占位回声房：只用 Kit 公开的 AgonesRoom / bootstrap，字段与 PF-43 platform/manifest.json 同形。
const PLACEHOLDER = `
import { AgonesRoom, bootstrap } from "@hago/colyseus-kit-agones";
const manifest = { version: "0.0.1-pf60", title: "xiuxian-pf60-placeholder", engine: "godot", entry: "index.html",
  orientation: "landscape", multiplayer: { enabled: true, minPlayers: 1, maxPlayers: 8, modes: ["casual"],
  spectate: false, reconnectSeconds: 10, roomsPerServer: 4 } };
class EchoRoom extends AgonesRoom {
  onRoomCreate() { this.onMessage("echo", (client, bytes) => client.send("echo", bytes)); }
  onPlayerJoin() {}
  onPlayerLeave() {}
}
export function start(options = {}) { return bootstrap({ ...options, room: EchoRoom, manifest }); }
start();
`;
if (!spike || !aihago || !out) {
  console.error("用法：node build_server_ref.mjs <spike-pf43 目录> <aihago 目录> <输出 server.mjs>");
  process.exit(2);
}
const esbuildEntry = path.join(spike, "node_modules/esbuild/lib/main.js");
const { build } = await import(pathToFileURL(esbuildEntry).href);
const platform = path.join(spike, "platform");
const kit = path.resolve(aihago, "packages/colyseus-kit-agones/src/index.ts");

const res = await build({
  absWorkingDir: platform, outfile: out,
  ...(kitOnly
    ? { stdin: { contents: 'export * from "@hago/colyseus-kit-agones";', resolveDir: platform, loader: "ts" } }
    : placeholder
      ? { stdin: { contents: PLACEHOLDER, resolveDir: platform, loader: "ts" } }
      : { entryPoints: ["start.ts"] }),
  alias: { "@hago/colyseus-kit-agones": kit },
  bundle: true, packages: "external", platform: "node", format: "esm", target: "node22",
  sourcemap: false, metafile: true, write: false, logLevel: "warning",
});
const js = res.outputFiles.find(f => f.path.endsWith(".mjs") || f.path.endsWith(".js"));
await mkdir(path.dirname(out), { recursive: true });
await writeFile(out, js.contents);
const externals = new Set();
for (const o of Object.values(res.metafile.outputs)) for (const imp of o.imports || []) if (imp.external) externals.add(imp.path);
await writeFile(out + ".meta.json", JSON.stringify({
  bytes: js.contents.length,
  inputs: Object.keys(res.metafile.inputs).length,
  externals: [...externals].sort(),
}, null, 1));
console.log(`服务端参考入口：${out}，${js.contents.length} 字节，外部导入 ${externals.size} 个`);
