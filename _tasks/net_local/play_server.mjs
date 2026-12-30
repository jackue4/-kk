// 本机试玩服。普通本机测试服没有存档，进去没有等级和技能，这里接上文件存档，新号直接满级、传承全开。
// 用法：在 服务端/xiuxian-server 下执行 node --import tsx ../../游戏源码/_tasks/net_local/play_server.mjs [--port=2599] [--lv=90] [--store=local-play] [--money=100000] [--guide] [--server-sim] [--half]
// 默认和正式服一样：野外图各人本地打，房间只同步玩家和首领。加 --server-sim 换回旧的服务端模拟，对照用。
// --half：试界面用的半熟号。传承养到一半，给碎片、星钻、材料和没鉴定的装备，升级、觉醒、强化、出售都有得点。
// 默认把新手引导、解锁弹窗和教学提示标成已看过，免得挡住试玩和自动测试；要测引导本身时加 --guide。
// 客户端：start-game.ps1 --server=http://127.0.0.1:2599 --debug-player=名字，名字不同就是不同账号，进度存在 artifacts/local-play。
// 只监听回环地址，不进任何产物，不能用于正式服。
import { mkdirSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

// PF_SERVER = 服务端源码快照的目录（测量时不受别人正在改的源码影响）
const root = process.env.PF_SERVER ? pathToFileURL(join(process.env.PF_SERVER, "/")) : new URL("../../../服务端/xiuxian-server/", import.meta.url);
const load = rel => import(new URL(rel, root));
const { createGameServer } = await load("src/server/server.ts");
const { GameRoom } = await load("src/server/GameRoom.ts");
const { FIELD_SESSION, STANDALONE_SESSION } = await load("src/server/session.ts");
const { createGameKV } = await load("src/server/game-kv/index.ts");
const { KvStoreAdapter } = await load("src/server/account/store.ts");
const { ACCOUNT_RULES, createAccount } = await load("src/server/account/schema.ts");
const { INHERIT_HIT_DATA } = await load("src/server/combat/inherit_hit_data.ts");
const { gearRandom, identifyItem, makeGear } = await load("src/server/gear/roll.ts");
const { ITEM_TIER, XINFA_ORDER } = await load("src/server/account/fajue_rules_data.ts");
const { GAME_ID } = await load("src/shared/identity.ts");
const { openFileKV } = await load("tests/file-kv.mjs");

const arg = (name, value) => Number(process.argv.find(v => v.startsWith(name + "="))?.split("=")[1] ?? value);
const port = arg("--port", 2599), lv = arg("--lv", 90);
const store = process.argv.find(v => v.startsWith("--store="))?.split("=")[1] ?? "local-play"; // 同时开第二个服时换个存档目录
const chain = process.argv.find(v => v.startsWith("--chain="))?.split("=")[1]; // 新号的诀链，逗号分开，不给就用默认
const guide = process.argv.includes("--guide"), half = process.argv.includes("--half");
// Boss 活动平时靠抽签，同一条测试路线有时撞上有时没有，读数没法比。给 0 = 每次都来，0.99 = 一直不来。
const bossRoll = arg("--boss-roll", -1);
if (bossRoll >= 0) {
  const { BossEventClock } = await load("src/server/ai/event.ts"), advance = BossEventClock.prototype.advance;
  BossEventClock.prototype.advance = function (...a) { this.random = () => bossRoll; return advance.apply(this, a); };
}
// PF_BOSS_SKIP=N：前 N 次抽签都不中，第 N+1 次必中（进图 30 秒抽头一次，之后每 40 秒一次）。真机一趟里先量平时打架，再量首领。
if (process.env.PF_BOSS_SKIP) {
  const skip = Number(process.env.PF_BOSS_SKIP), { BossEventClock } = await load("src/server/ai/event.ts"), advance = BossEventClock.prototype.advance;
  BossEventClock.prototype.advance = function (...a) { this.random = () => (this.drawn = (this.drawn ?? 0) + 1) > skip ? 0 : 0.99; return advance.apply(this, a); };
}
// 站位管道要读服务端战斗席，只有旧路径有。
const serverSim = process.argv.includes("--server-sim") || process.argv.includes("--pf165-gates");
const session = serverSim ? STANDALONE_SESSION : bossRoll >= 0 ? { ...FIELD_SESSION, fieldRoll: bossRoll } : FIELD_SESSION;
const dir = fileURLToPath(new URL("../../../artifacts/" + store + "/", import.meta.url));
mkdirSync(dir, { recursive: true });
const fixture = await openFileKV(join(dir, "kv"));
const { baseUrl, fetch } = fixture.sdkOptions;
const kv = createGameKV({ baseUrl, fetch, env: "local", gameId: GAME_ID });
const ready = new Map();

// 首次见到的名字才建号，再进沿用上次进度。
async function seed(userId) {
  const store = new KvStoreAdapter({ kv, userId }, { log() {} }, "seed");
  const prefs = await store.readSettings();
  if (!guide) await store.updateSettings(prefs, { intro: true, guide: true, readLevel: lv, mutedTips: [...ACCOUNT_RULES.tips, "trial"] });
  if ((await store.readAccount()).version !== null) return;
  const account = { ...createAccount(userId), lingshi: arg("--money", 100000), lv };
  for (const id of Object.keys(INHERIT_HIT_DATA)) account.inherit.owned[id] = { n: 99, cnt: 6, lv: 30, xp: 0, aw: 4 };
  account.inherit.bound = "hualong";
  for (const id of Object.keys(ITEM_TIER)) account.fajue.own[id] = 9;
  account.fajue.xinfa_owned = [...XINFA_ORDER];
  if (chain) account.fajue.chain = chain.split(",");
  if (!guide) account.tutorial = { basic: 2, fajue: 2, inherit: 2, trial: true };
  // 穿一件、仓库放几件鉴定过的，随身带两种符，进图就能试背包。
  const rng = gearRandom(), gear = (slot, tier) => { const it = makeGear({ slot, ilv: 1, tier }, rng); identifyItem(it, rng); return it; };
  account.gear = [gear("glove", 2)];
  account.stash = [gear("glove", 4), gear("glove", 3)];
  account.carry = [{ kind: "tool", use: "reveal", depth: 0 }, { kind: "tool", use: "rune", depth: 0 }];
  account.ringCap = 4;
  if (half) {
    Object.keys(INHERIT_HIT_DATA).forEach((id, i) => { account.inherit.owned[id] = { n: 12, cnt: i % 4 ? 2 + i % 4 : 0, lv: 1 + i * 5 % 28, xp: 0, aw: i % 4 }; });
    account.inherit.owned.hualong = { n: 20, cnt: 8, lv: 12, xp: 0, aw: 1 };
    account.diamonds = 6000;
    account.shards = 400;
    account.ringCap = 2;
    account.stash = [];
    for (const slot of ["badge", "glove", "watch", "core", "goggle"]) for (const tier of [1, 2, 3, 4]) {
      const it = makeGear({ slot, ilv: Math.min(lv, 20 + tier * 3), tier }, rng);
      if (tier !== 2) identifyItem(it, rng);
      account.stash.push(it);
    }
    for (let i = 0; i < 9; i++) account.stash.push({ kind: i % 3 ? "herb" : "mat", region: i % 5, depth: 0 });
    account.stash.push({ kind: "tool", use: "reveal", depth: 0 }, { kind: "tool", use: "rune", depth: 0 });
  }
  await store.writeAccount(account, null);
  console.info("已建满级号", userId);
}

class PlayRoom extends GameRoom {
  sessionOptions() { return session; }
  async onAuth(client, options) {
    const auth = super.onAuth(client, options);
    if (!auth) return false;
    const userId = options.debugPlayer ? auth.userId : "debug:play";
    if (!ready.has(userId)) ready.set(userId, seed(userId));
    try { await ready.get(userId); } catch (e) { ready.delete(userId); throw e; }
    return { ...auth, userId };
  }
  localAccount(client) { return { kv, userId: client.auth.userId }; }
}

// 试玩服绕过独立服入口，若省略开服校验，网页实测会在进图时走调试用的同步解码。
const { prepareMaps } = await load("src/server/maps/prepare_maps.ts");
await prepareMaps("demand");
if (!serverSim) await (await load("src/server/field/field_room.ts")).warmField();
// 只有专用回环子进程和按端口隔离的一次性账号库可进入，普通试玩服不安装测试钩子。
let Room = PlayRoom;
if (process.argv.includes("--pf165-gates")) {
  if (store !== "route-probe/" + port || !Number.isInteger(port) || port < 1 || process.stdin.isTTY)
    throw new Error("PF165 只允许隔离管道和临时存档");
  const { attachGateProbe } = await import("./pf165_gate.mjs");
  const { sceneOf } = await load("src/shared/scene.ts");
  Room = class GateRoom extends PlayRoom {
    async onCreate(options) {
      // 必须使用正式战斗工厂触发按需地图预取。预取成功后才能给测试进程接入站位管道。
      await super.onCreate(options);
      this.stopProbe = attachGateProbe(this, sceneOf);
    }
    onDispose() {
      this.stopProbe?.();
      return super.onDispose();
    }
  };
}
const game = createGameServer(Room);
await game.listen(port, "127.0.0.1");
console.info("试玩服已启动 http://127.0.0.1:" + port, serverSim ? "服务端模拟" : "野外同步", "存档", dir);
for (const signal of ["SIGINT", "SIGTERM"]) process.on(signal, async () => {
  await game.gracefullyShutdown(false).catch(() => {});
  await fixture.close();
  process.exit(0);
});
