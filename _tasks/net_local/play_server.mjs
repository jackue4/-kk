// 本机试玩服。普通本机测试服没有存档，进去没有等级和技能，这里接上文件存档，新号直接满级、传承全开。
// 用法：在 服务端/xiuxian-server 下执行 node --import tsx ../../游戏源码/_tasks/net_local/play_server.mjs [--port=2599] [--lv=90] [--store=local-play] [--guide]
// 默认把新手引导、解锁弹窗和教学提示标成已看过，免得挡住试玩和自动测试；要测引导本身时加 --guide。
// 客户端：start-game.ps1 --server=http://127.0.0.1:2599 --debug-player=名字，名字不同就是不同账号，进度存在 artifacts/local-play。
// 只监听回环地址，不进任何产物，不能用于正式服。
import { mkdirSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const root = new URL("../../../服务端/xiuxian-server/", import.meta.url);
const load = rel => import(new URL(rel, root));
const { createGameServer } = await load("src/server/server.ts");
const { GameRoom } = await load("src/server/GameRoom.ts");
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
const guide = process.argv.includes("--guide");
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
  const account = { ...createAccount(userId), lingshi: 100000, lv };
  for (const id of Object.keys(INHERIT_HIT_DATA)) account.inherit.owned[id] = { n: 7, cnt: 6, lv: 30, xp: 0, aw: 4, perm: false };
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
  await store.writeAccount(account, null);
  console.info("已建满级号", userId);
}

class PlayRoom extends GameRoom {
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

const game = createGameServer(PlayRoom);
await game.listen(port, "127.0.0.1");
console.info("试玩服已启动 http://127.0.0.1:" + port, "存档", dir);
for (const signal of ["SIGINT", "SIGTERM"]) process.on(signal, async () => {
  await game.gracefullyShutdown(false).catch(() => {});
  await fixture.close();
  process.exit(0);
});
