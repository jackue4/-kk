// UI-01 交易冒烟：起一个本机房间服（2670 起第一个空端口、临时文件 KV、隔离测试账号），用不开窗口的主工程连上去，
// 买三张、卖一批、觉醒、喂份数、扩容、买剑光，最后直接读文件 KV 核对账本。跑完只关自己起的进程。
// 运行（游戏源码 目录下）：node _tasks/net_local/gear/trade_check.mjs   成功打印 UI01 TRADE PASS，失败非零退出并留下日志目录。
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { createServer } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createInterface } from "node:readline";
import { setTimeout as wait } from "node:timers/promises";
import { fileURLToPath } from "node:url";
import { serverRoot } from "../sidecar/dependencies.mjs";

const load = rel => import(new URL(rel, serverRoot));
const { createGameServer } = await load("src/server/server.ts");
const { GameRoom } = await load("src/server/GameRoom.ts");
const { createGameKV } = await load("src/server/game-kv/index.ts");
const { KvStoreAdapter } = await load("src/server/account/store.ts");
const { createAccount } = await load("src/server/account/schema.ts");
const { ECON, SWORD_SKINS } = await load("src/server/account/economy_rules.ts");
const { AWAKEN, COPY_XP } = await load("src/server/account/inherit_rules_data.ts");
const { METRICS } = await load("src/server/account/quest_rules_data.ts");
const { gearRandom, identifyItem, makeGear } = await load("src/server/gear/roll.ts");
const { itemSaleValue } = await load("src/server/gear/shop.ts");
const { GAME_ID } = await load("src/shared/identity.ts");
const { openFileKV } = await load("tests/file-kv.mjs");

const project = fileURLToPath(new URL("../../../", import.meta.url));
const godot = process.env.GODOT_BIN || ["E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe",
  "D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe"].find(existsSync) || "godot";
const scratch = mkdtempSync(join(tmpdir(), "xiuxian-ui01-trade-")), profile = join(scratch, "profile");
const USER = "ui01-trade", START = 60000, INH = "tayun_bu";
const events = [], errors = [];
let fixture, game, engine, engineExit, enginePid = 0, sidecarPid = 0;

function alive(pid) {
  if (!pid) return false;
  try { process.kill(pid, 0); return true; } catch (error) { return error.code === "EPERM"; }
}

async function until(label, condition, timeout) {
  const end = performance.now() + timeout;
  for (;;) {
    if (errors.length) throw new Error(errors.join("\n"));
    const value = condition();
    if (value) return value;
    assert(performance.now() < end, "等待超时 " + label);
    await wait(50);
  }
}

// 别的会话的房间服都在 2670 以下，从这里往上找一个没人用的。
async function freePort() {
  for (let port = 2670; port < 2770; port++) {
    const free = await new Promise(done => {
      const probe = createServer().once("error", () => done(false)).listen(port, "127.0.0.1", () => probe.close(() => done(true)));
    });
    if (free) return port;
  }
  throw new Error("2670 到 2769 都被占用");
}

try {
  mkdirSync(profile);
  fixture = await openFileKV(join(scratch, "kv"));
  const { baseUrl, fetch } = fixture.sdkOptions;
  const kv = createGameKV({ baseUrl, fetch, env: "local", gameId: GAME_ID });
  const rng = gearRandom(20261229n), pieces = [0, 0].map(tier => makeGear({ slot: "badge", tier, ilv: 1 }, rng));
  for (const it of pieces) identifyItem(it, rng);
  const [white, locked] = pieces;
  locked.lk = true;
  const seed = createAccount(USER);
  // 一次都没点觉醒的老账号，手里还有三份，觉醒碎片刚好够点两招。
  seed.inherit.owned[INH] = { n: 4, cnt: 3, lv: 1, xp: 0, aw: 0 };
  Object.assign(seed, { lv: 7, lingshi: START, shards: AWAKEN[0][0] + AWAKEN[0][1], stash: [{ kind: "herb", region: 0 }, white, { kind: "mat", region: 0 }, locked, { kind: "herb", region: 0, depth: 1 }] });
  await new KvStoreAdapter({ kv, userId: USER }, { log() {} }, "seed").writeAccount(seed, null);

  class TradeRoom extends GameRoom {
    onAuth(client, options) {
      const auth = super.onAuth(client, options);
      return auth ? { ...auth, userId: USER } : false;
    }
    localAccount(client) { return { kv, userId: client.auth.userId }; }
  }
  const port = await freePort();
  game = createGameServer(TradeRoom);
  await game.listen(port, "127.0.0.1");

  // 用户目录和临时目录都换成这次的，不碰本机存档。换掉以后 python 启动器会以为要装 Python，关掉。
  const env = { ...process.env, APPDATA: profile, LOCALAPPDATA: profile, TEMP: profile, TMP: profile,
    PYTHON_MANAGER_AUTOMATIC_INSTALL: "false", XIUXIAN_SIDECAR_NODE: process.execPath };
  engine = spawn(godot, ["--headless", "--path", project, "--max-fps", "60", "--log-file", join(scratch, "godot.log"),
    "--script", "res://_tasks/net_local/gear/trade_probe.gd", "--", "--xiuxian-desktop", "--server=http://127.0.0.1:" + port, "--debug-player=" + USER],
  { cwd: project, env, windowsHide: true, stdio: ["ignore", "pipe", "pipe"] });
  engine.once("error", error => errors.push(error.message));
  engine.once("exit", code => { engineExit = { code }; });
  for (const stream of [engine.stdout, engine.stderr]) createInterface({ input: stream }).on("line", line => {
    if (line) console.info("[godot] " + line.slice(0, 300));
    if (line.includes("SCRIPT ERROR")) errors.push(line);
    if (!line.startsWith("UI01 {")) return;
    const row = JSON.parse(line.slice(5));
    enginePid = row.enginePid ?? enginePid;
    sidecarPid = row.sidecarPid ?? sidecarPid;
    if (row.event === "error") errors.push(row.step + " " + row.message);
    events.push(row);
  });

  const final = await until("探针办完", () => events.find(row => row.event === "final"), 120_000);
  await until("探针退出", () => engineExit, 20_000);
  assert.equal(engineExit.code, 0);
  await until("侧车随探针回收", () => !alive(sidecarPid) && !alive(enginePid), 10_000);
  await game.gracefullyShutdown(false);
  game = undefined;

  // 关服后读磁盘，不经服务端缓存。先和探针看到的逐项对，再按表价独立算一遍。
  const saved = JSON.parse(readFileSync(fixture.path, "utf8")).entries.find(e => e.store === "account" && e.key === USER && !e.isDeleted).value;
  assert.deepEqual({ credits: saved.lingshi, diamonds: saved.diamonds, stashCap: saved.stashCap, blade: saved.blade.worn, owned: saved.inherit.owned,
    stash: saved.stash.map(it => [it.kind, it.uid ?? it.use ?? "", itemSaleValue(it)]) },
  { credits: final.credits, diamonds: final.diamonds, stashCap: final.stashCap, blade: final.blade, owned: final.owned, stash: final.stash });
  const tool = { kind: "tool", use: "reveal" };
  const sold = [seed.stash[4], white, seed.stash[2], tool, tool].reduce((sum, it) => sum + itemSaleValue(it), 0);
  assert.equal(saved.lingshi, START - 3 * ECON.TOOL_PRICE.reveal + sold - ECON.STASH_PRICE[0] - SWORD_SKINS.gold);
  assert.deepEqual(saved.stash, [seed.stash[0], locked, tool]);
  assert.deepEqual([saved.stashCap, saved.blade], [70, { owned: ["gold"], worn: "gold" }]);
  const fed = saved.inherit.owned[INH];
  assert.deepEqual([fed.n, fed.cnt, fed.aw, saved.shards], [4, 1, 2, 0]);
  assert.equal(2 * COPY_XP[0], 300 + 336 + fed.xp);
  assert.equal(fed.lv, 3);
  assert.deepEqual([saved.weekly.copies, saved.quest.d[METRICS.indexOf("sell")]], [{ train1: [0, 2] }, 5]);
  // 办成的七笔各记一条流水，被拒的两笔一条都没有。
  assert.equal(final.requests, 9);
  assert.deepEqual(saved.settlementIds.filter(id => /^(gear|inherit):/.test(id)).map(id => id.split(":")[1]).sort(), [...final.done].sort());
  assert.equal(final.done.length, 7);
  console.info("UI01 TRADE PASS", JSON.stringify({ port, requests: final.requests, settled: final.done.length, credits: saved.lingshi }));
} catch (error) {
  console.error("UI01 TRADE FAIL", error);
  process.exitCode = 1;
} finally {
  // 只结束本脚本起的引擎、侧车和房间服。
  for (const pid of [enginePid, sidecarPid]) if (alive(pid)) process.kill(pid, "SIGKILL");
  if (engine && !engineExit) engine.kill("SIGKILL");
  await game?.gracefullyShutdown(false).catch(error => console.error(error));
  await fixture?.close();
  await wait(500);
  if (process.exitCode) console.info("UI01 kept", scratch);
  else rmSync(scratch, { recursive: true, force: true });
  // Colyseus 可能留有计时器，显式退出。
  process.exit(process.exitCode ?? 0);
}
