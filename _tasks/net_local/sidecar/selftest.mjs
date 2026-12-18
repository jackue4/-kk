import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import { connect } from "node:net";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { createInterface } from "node:readline";
import { setTimeout as delay } from "node:timers/promises";
import { fileURLToPath, pathToFileURL } from "node:url";
import { serverRequire, serverRoot } from "./dependencies.mjs";

const { matchMaker } = await import(pathToFileURL(serverRequire.resolve("@colyseus/core")));
const { createGameServer } = await import(new URL("src/server/server.ts", serverRoot));
const { RECONNECT_SECONDS } = await import(new URL("src/shared/constants.ts", serverRoot));
const { checkMap } = await import(new URL("scripts/check-map.ts", serverRoot));
const { checkShared } = await import(new URL("scripts/check-shared.ts", serverRoot));
checkShared();
const version = checkMap();

const godot = process.env.GODOT_BIN || [
  "E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe",
  "D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe",
].find(existsSync) || "godot";
const work = mkdtempSync(join(tmpdir(), "xiuxian-pf45b-"));
const server = createGameServer();
const instances = [];
const failures = [];
console.info("PF45B logs", work);

function launch(id, port, roomId = "") {
  const project = join(work, id);
  const profile = join(work, "profile-" + id);
  mkdirSync(profile);
  const source = {
    "scripts/net_v2/desktop.gd": "../../../scripts/net_v2/desktop.gd",
    "_tasks/net_local/sidecar/serve.mjs": "./serve.mjs",
    "_tasks/net_local/sidecar/dependencies.mjs": "./dependencies.mjs",
    "probe.gd": "./probe.gd",
  };
  // 两端各用最小工程、进程和用户目录，测试过程不加载主工程或用户的调试服。
  for (const [target, from] of Object.entries(source)) {
    const path = join(project, target);
    mkdirSync(dirname(path), { recursive: true });
    copyFileSync(new URL(from, import.meta.url), path);
  }
  writeFileSync(join(project, "project.godot"), [
    "config_version=5", "", "[application]", `config/name="PF45b-${id}"`, "",
    "[rendering]", 'renderer/rendering_method="gl_compatibility"', "",
  ].join("\r\n"));
  const child = spawn(godot, [
    "--headless", "--path", project, "--log-file", join(work, id + ".log"), "--max-fps", "60",
    "--script", "res://probe.gd", "--", "--xiuxian-desktop", `--server=http://127.0.0.1:${port}`,
    `--room-id=${roomId}`, `--debug-player=pf45b-${id}`, `--probe=${id}`, `--probe-version=${version}`,
  ], {
    cwd: project, windowsHide: true,
    env: {
      ...process.env, APPDATA: profile, LOCALAPPDATA: profile, XDG_DATA_HOME: profile, XDG_CONFIG_HOME: profile,
      TEMP: profile, TMP: profile, TMPDIR: profile,
      XIUXIAN_SIDECAR_NODE: process.execPath,
      XIUXIAN_SIDECAR_SERVER_ROOT: fileURLToPath(serverRoot),
    },
    stdio: ["ignore", "pipe", "pipe"],
  });
  const instance = { child, events: new Map(), project, id };
  instances.push(instance);
  child.once("error", error => { failures.push(id + " " + error.message); });
  child.once("exit", (code, signal) => { instance.exit = { code, signal }; });
  for (const stream of [child.stdout, child.stderr]) {
    createInterface({ input: stream }).on("line", line => {
      if (line.includes("SCRIPT ERROR")) failures.push(id + " " + line);
      if (line.startsWith("PF45B ")) {
        try {
          const event = JSON.parse(line.slice(6));
          if (event.event === "error") failures.push(id + " " + event.message);
          instance.events.set(event.event, event);
        } catch (error) { failures.push(id + " " + error.message); }
      }
      if (line) console.log(`[${id}] ${line}`);
    });
  }
  return instance;
}

function alive(pid) {
  try { process.kill(pid, 0); return true; }
  catch (error) { if (error.code === "ESRCH") return false; throw error; }
}

function enginePid(instance) {
  return instance.events.get("started")?.enginePid;
}

async function waitFor(label, predicate, { checkErrors = true, timeout = 15_000 } = {}) {
  const deadline = performance.now() + timeout;
  for (;;) {
    if (checkErrors && failures.length) throw new Error(failures.join("\n"));
    const value = predicate();
    if (value) return value;
    if (checkErrors) {
      const early = instances.find(instance => instance.exit && !instance.expectedExit);
      assert.ok(!early, `Godot 提前退出 ${early?.id} ${JSON.stringify(early?.exit)}`);
    }
    assert.ok(performance.now() < deadline, "等待超时 " + label);
    await delay(25);
  }
}

async function closedPort(port) {
  await new Promise((resolve, reject) => {
    const socket = connect({ host: "127.0.0.1", port, timeout: 1000 });
    socket.once("connect", () => { socket.destroy(); reject(new Error("侧车端口仍可连接 " + port)); });
    socket.once("error", error => error.code === "ECONNREFUSED" ? resolve() : reject(error));
    socket.once("timeout", () => { socket.destroy(); reject(new Error("侧车端口检查超时 " + port)); });
  });
}

try {
  await server.listen(0, "127.0.0.1");
  const port = server.transport.server.address().port;
  const a = launch("A", port);
  const readyA = await waitFor("A 收到大厅基线和帧", () => a.events.get("ready"));
  const rooms = await matchMaker.query({});
  assert.equal(rooms.length, 1);
  const roomId = rooms[0].roomId;
  const room = matchMaker.getLocalRoomById(roomId);
  assert.equal(room.clients.length, 1);
  const sessionId = room.clients[0].sessionId;

  const b = launch("B", port, roomId);
  const readyB = await waitFor("B 按房号进入", () => b.events.get("ready"));
  await waitFor("大厅相互可见", () => a.events.has("joined") && b.events.has("peer_joined"));
  assert.equal(room.clients.length, 2);
  assert.notEqual(readyA.self, readyB.self);
  assert.notEqual(readyA.pid, readyB.pid);
  assert.notEqual(readyA.port, readyB.port);
  assert.ok(enginePid(a) > 0 && alive(enginePid(a)));
  assert.ok(enginePid(b) > 0 && alive(enginePid(b)));
  assert.notEqual(enginePid(a), enginePid(b));
  // 用显式握手推进测试，避免 A 抢先切图导致 B 来不及确认大厅双人视图。
  writeFileSync(join(a.project, "switch.flag"), "\r\n", { flag: "wx" });

  await waitFor("错误版本被拒且正确进城，B 留在大厅", () =>
    a.events.has("invalid_map") && a.events.has("city") && b.events.has("peer_city"));
  // 直接断开服务端 TCP，提前标记本次注入，让 Godot 仅在这次重连中允许 SDK 瞬态警告。
  writeFileSync(join(a.project, "drop.flag"), "\r\n", { flag: "wx" });
  room.clients.find(client => client.sessionId === sessionId).ref.terminate();
  const recovered = await waitFor("A 在城市恢复原座位", () => a.events.get("recovered"));
  assert.ok(a.events.has("drop"));
  assert.equal(recovered.self, readyA.self);
  assert.equal(room.clients.length, 2);
  assert.ok(room.clients.some(client => client.sessionId === sessionId));
  await waitFor("主动恢复和返回大厅", () =>
    a.events.has("resynced") && a.events.has("returned") && b.events.has("peer_returned"));

  a.expectedExit = true;
  writeFileSync(join(a.project, "exit.flag"), "\r\n", { flag: "wx" });
  await waitFor("正常退出与侧车回收", () =>
    a.exit && !alive(enginePid(a)) && !alive(readyA.pid) && b.events.has("peer_left"), { timeout: 5000 });
  assert.equal(a.exit.code, 0);
  assert.ok(a.events.has("left"));
  await closedPort(readyA.port);
  assert.equal(room.clients.length, 1);

  // 使用探针报告的真实 Godot PID，避免只结束 Windows 的控制台包装进程。
  assert.ok(alive(readyB.pid) && alive(enginePid(b)));
  b.expectedExit = true;
  assert.ok(process.kill(enginePid(b), "SIGKILL"));
  await waitFor("强退后的引擎和侧车进程回收", () =>
    b.exit && !alive(enginePid(b)) && !alive(readyB.pid), { timeout: 5000 });
  await closedPort(readyB.port);
  // 房间可能按官方 SDK 继续保留失联席位，按项目现有的窗口等待自然销毁。
  await waitFor("强退后失联座位和空房回收", () => !matchMaker.getLocalRoomById(roomId),
    { timeout: RECONNECT_SECONDS * 1000 + 5000 });
  assert.deepEqual(failures, []);
  console.info("PF45B PASS", { port, roomId, sessionId, recoveryId: recovered.round, pids: [readyA.pid, readyB.pid] });
} catch (error) {
  // Colyseus 安装了进程级异常监听，断言失败由测试入口明确返回非零。
  console.error("PF45B FAIL", error);
  process.exitCode = 1;
} finally {
  try {
    for (const instance of instances) {
      const pid = enginePid(instance);
      // 失败路径同样先结束已识别的实际引擎，再清理本次启动的包装进程。
      if (pid > 0 && alive(pid)) process.kill(pid, "SIGKILL");
      if (!instance.exit && instance.child.pid !== pid) instance.child.kill("SIGKILL");
    }
    await server.gracefullyShutdown(false);
    await waitFor("测试进程回收", () => instances.every(instance => {
      const ready = instance.events.get("ready");
      const pid = enginePid(instance);
      return (!instance.child.pid || instance.exit) && (!pid || !alive(pid)) && (!ready || !alive(ready.pid));
    }), { checkErrors: false, timeout: 6000 });
  } catch (error) {
    console.error("PF45B CLEANUP FAILED", error);
    process.exitCode = 1;
  }
}
