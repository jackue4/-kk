import { once } from "node:events";
import { writeFileSync, rmSync } from "node:fs";
import { createRequire } from "node:module";
import { basename, isAbsolute } from "node:path";
import { parseArgs } from "node:util";
import { serverRequire, serverRoot } from "./dependencies.mjs";

const { GodotTransport } = await import(new URL("src/client/godot_transport.ts", serverRoot));
const { joinOptions, MODE_PATTERN } = await import(new URL("src/shared/identity.ts", serverRoot));
const {
  dispatchSidecarCommand, packSidecarPacket, sidecarEndpoint, SIDECAR_MAX_COMMAND, SIDECAR_MAX_PACKET,
} = await import(new URL("src/client/sidecar.ts", serverRoot));

// 使用现有服务端 WebSocket 依赖，侧车入口与正式客户端打包入口隔离。
const { WebSocketServer } = createRequire(serverRequire.resolve("@colyseus/ws-transport"))("ws");
const { values } = parseArgs({ options: {
  owner: { type: "string" }, token: { type: "string" }, receipt: { type: "string" },
  server: { type: "string" }, room: { type: "string" }, mode: { type: "string" }, player: { type: "string" },
} });
const { token = "", receipt = "", room = "", mode = "default", player = "" } = values;
const owner = Number(values.owner);
const endpoint = sidecarEndpoint(values.server ?? "");
if (!Number.isSafeInteger(owner) || owner < 1 || owner !== process.ppid || !endpoint ||
    !/^[0-9a-f]{32}$/.test(token) || !isAbsolute(receipt) || basename(receipt) !== `xiuxian-sidecar-${token}.port` ||
    (room && !/^[a-zA-Z0-9_-]{1,64}$/.test(room)) || !MODE_PATTERN.test(mode) ||
    (player && !/^[a-zA-Z0-9_-]{1,32}$/.test(player))) {
  throw new Error("桌面侧车启动参数无效，请检查开发实例、回环服地址及调试身份");
}
const join = { ...joinOptions(mode), ...(player ? { debugPlayer: player } : {}) };
const transport = new GodotTransport({ endpoint, roomId: room || undefined, join });
let peer;
let stopping = false;
let published = false;

// 实例各有动态端口和一次性口令，避免多开互串，也避免浏览器误接管本地调试玩家。
const server = new WebSocketServer({
  host: "127.0.0.1", port: 0, maxPayload: SIDECAR_MAX_COMMAND, perMessageDeflate: false,
  verifyClient: ({ req }) => !stopping && !peer && req.socket.remoteAddress === "127.0.0.1" && req.url === "/" + token,
});
const connectDeadline = setTimeout(stop, 15_000);
const ownerWatch = setInterval(() => {
  // 握手前或 Godot 被强制结束时没有正常离开消息，父进程和连接中任一个结束即可回收。
  try { process.kill(owner, 0); }
  catch { stop(); }
}, 250);

function stop() {
  if (stopping) return;
  stopping = true;
  clearInterval(ownerWatch);
  clearTimeout(connectDeadline);
  transport.leave();
  if (peer && peer.readyState === peer.OPEN) peer.close();
  server.close();
  if (published) {
    try { rmSync(receipt, { force: true }); }
    catch (error) { console.error("桌面侧车端口文件清理失败", error.code); }
  }
  // SDK 正常关闭优先，失去上游时也给子进程一个确定的退出期限。
  setTimeout(() => process.exit(process.exitCode ?? 0), 1500).unref();
}

process.once("SIGINT", stop);
process.once("SIGTERM", stop);
server.on("connection", socket => {
  peer = socket;
  clearTimeout(connectDeadline);
  peer.once("close", stop);
  peer.on("error", stop);
  let windowStart = performance.now();
  let commands = 0;
  peer.on("message", (bytes, binary) => {
    const now = performance.now();
    if (now - windowStart >= 1000) {
      windowStart = now;
      commands = 0;
    }
    // 超频和异常帧回收连接；单条非法控制仅丢弃，避免误伤已认证的房间座位。
    if (binary || ++commands > 80) { stop(); return; }
    dispatchSidecarCommand(bytes.toString(), transport);
  });
  transport.start((kind, header, positions) => {
    if (stopping || peer.readyState !== peer.OPEN) return;
    if (peer.bufferedAmount > SIDECAR_MAX_PACKET) { stop(); return; }
    peer.send(packSidecarPacket(kind, header, positions), { binary: true });
  });
});

try {
  await once(server, "listening");
  if (!stopping) {
    writeFileSync(receipt, String(server.address().port), { flag: "wx", mode: 0o600 });
    published = true;
  }
} catch (error) {
  console.error("桌面侧车启动失败", error.code ?? error.message);
  process.exitCode = 1;
  stop();
}
