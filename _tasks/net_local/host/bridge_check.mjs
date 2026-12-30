// 只编译并执行本机的正式客户端入口。候选文件只提供摘要，禁止加载 ZIP 中的脚本或平台服务端。
import assert from "node:assert/strict";
import { createHash, webcrypto } from "node:crypto";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { runInNewContext } from "node:vm";
import { clientBoundaryGuard } from "../../../../服务端/xiuxian-server/scripts/build-guards.mjs";

const root = fileURLToPath(new URL("../../../../服务端/xiuxian-server/platform/", import.meta.url));
const require = createRequire(path.join(root, "build.mjs"));
const { build } = require("esbuild");
const sdkFile = require.resolve("@colyseus/sdk/package.json");
const sdk = JSON.parse(readFileSync(sdkFile, "utf8"));
const expected = JSON.parse(readFileSync(path.join(root, "package.json"), "utf8")).dependencies["@colyseus/sdk"];
assert.equal(sdk.version, expected, "客户端 SDK 与平台工程声明不一致");

// 使用 platform/build.mjs 的客户端构建参数和原边界守卫，只写内存，不执行打包入口及服务端。
const bundle = await build({
  absWorkingDir: root, entryPoints: ["client.ts"], outfile: path.join(root, "dist/web/game.js"),
  alias: { "@colyseus/sdk": path.join(path.dirname(sdkFile), sdk.module) },
  bundle: true, platform: "browser", format: "iife", target: "es2022", metafile: true, write: false,
});
const guard = clientBoundaryGuard(path.dirname(path.resolve(root)));
const inputs = new Set(Object.keys(bundle.metafile.inputs).map(file => path.resolve(root, file)));
for (const id of inputs) guard.moduleParsed({ id });
for (const file of ["client.ts", "vendor/hago-sdk/src/bridge.ts", "vendor/hago-sdk/src/mp.ts",
  "../src/client/platform_entry.ts", "../src/client/godot_transport.ts"]) {
  assert(inputs.has(path.resolve(root, file)), "候选缺少依赖 " + file);
}
const output = bundle.outputFiles[0];
const digest = createHash("sha256").update(output.contents).digest("hex");
const requested = process.argv[2];
if (requested !== "--source") {
  assert.match(requested ?? "", /^[0-9a-f]{64}$/);
  assert.equal(digest, requested, "提供的 game.js 与当前平台客户端不同，拒绝混包取证");
}

// 只有无宿主页面的基本接口。不提供父窗口、RN、用户、席位或任何宿主回包，禁止真实请求。
const listeners = new Map(), timers = new Set(), attempts = [];
const reject = type => {
  attempts.push(type);
  throw new Error("无宿主时意外请求 " + type);
};
const window = {
  document: { referrer: "", querySelector: key => key === "#canvas" ? {} : null },
  crypto: webcrypto, URL, URLSearchParams, TextEncoder, TextDecoder, AbortController, AbortSignal,
  addEventListener(name, receive) {
    if (!listeners.has(name)) listeners.set(name, []);
    listeners.get(name).push(receive);
  },
  setTimeout(fn, ms, ...args) {
    const timer = setTimeout(fn, ms, ...args);
    timers.add(timer);
    return timer;
  },
  clearTimeout(timer) { timers.delete(timer); clearTimeout(timer); },
  fetch: () => reject("fetch"),
  WebSocket: class { constructor() { reject("WebSocket"); } },
  XMLHttpRequest: class { constructor() { reject("XMLHttpRequest"); } },
};
window.window = window;
window.self = window;
window.parent = window;
const turn = () => new Promise(resolve => setImmediate(resolve));
const events = [];
function receive(type, json, positions) {
  assert.equal(positions.byteLength, 0);
  const value = JSON.parse(json);
  if (type === "error") {
    assert.equal(value.message, "未运行在 Hago App 内", "不是正式 SDK 的无宿主错误");
    events.push("no_host");
  } else {
    assert.equal(type, "state");
    events.push(value.state);
  }
}

try {
  runInNewContext(output.text, window, { filename: "local-client.js", timeout: 3000 });
  const api = window.XiuxianTransport;
  assert(api, "Godot 桥未挂载");
  assert.equal(typeof window.__hagoBridgeReceive, "function");
  assert.equal(listeners.get("pagehide")?.length, 1);
  function blocked() {
    assert.equal(api.applied(1), false);
    assert.equal(api.switchScene("city", ""), false);
    assert.equal(api.resync(), false);
    assert.equal(api.accountAction("{}"), false);
    assert.equal(api.relay(1, "{}"), false);
    assert.equal(api.claim(1, "{}"), false);
    assert.equal(api.pick(1, "x"), false);
    assert.equal(api.bag(1, "sort", 0, 1), false);
    assert.equal(api.stageMotion(1, 1, 0, 0, 0, 0), false);
    assert.equal(api.stageCombat(1, 1, "{}"), false);
  }
  blocked();
  // 只有收到真实应用层基线后才允许输入。本例没有宿主，重复启动也不能多建一条连接。
  for (let round = 0; round < 2; round++) {
    events.length = 0;
    assert.equal(api.start(receive), true);
    assert.equal(api.start(receive), false);
    blocked();
    await turn();
    assert.deepEqual(events, ["connecting", "closed", "no_host"]);
    blocked();
    api.leave();
    await turn();
    assert.equal(timers.size, 0);
  }
  // 退出发生在 hello 拒绝的微任务之前，旧代回报不能重新驱动已关闭的页面。
  events.length = 0;
  assert.equal(api.start(receive), true);
  for (const leave of listeners.get("pagehide")) leave();
  await turn();
  assert.deepEqual(events, ["connecting"]);
  blocked();
  assert.equal(timers.size, 0);
  assert.deepEqual(attempts, []);
  console.log(JSON.stringify({ scope: "offline-no-host", sdk: sdk.version, bytes: output.contents.length,
    bridgeSha256: digest, compared: requested !== "--source", closedAttempts: 2,
    pagehideStaleCallbacks: events.length - 1, networkAttempts: attempts.length, pendingTimers: timers.size }));
} finally {
  for (const timer of timers) clearTimeout(timer);
}
