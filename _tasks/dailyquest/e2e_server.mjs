// QUEST-01 端到端验收用的一次性回环服：正式房间 + 文件存档，新号 26 级，任务和都市计划的进度由正式规则喂出来，付款是模拟的。
// 用法：在 服务端/xiuxian-server 下执行 node --import tsx ../../游戏源码/_tasks/dailyquest/e2e_server.mjs [--port=2611] [--secs=150] [--store=quest-e2e]
// 进图后每 1.5 秒替玩家记几只击杀，给局内追踪条看。只监听回环，存档在 artifacts/<store>，--keep 不清旧档，--secs=0 一直开着给人试玩。
import { mkdirSync, rmSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const root = new URL("../../../服务端/xiuxian-server/", import.meta.url), load = rel => import(new URL(rel, root));
const { createGameServer } = await load("src/server/server.ts");
const { GameRoom } = await load("src/server/GameRoom.ts");
const { createGameKV } = await load("src/server/game-kv/index.ts");
const { KvStoreAdapter } = await load("src/server/account/store.ts");
const { ACCOUNT_RULES, createAccount } = await load("src/server/account/schema.ts");
const { applyQuestFacts } = await load("src/server/account/quest.ts");
const { earnXp } = await load("src/server/account/season_state.ts");
const { GAME_ID } = await load("src/shared/identity.ts");
const { openFileKV } = await load("tests/file-kv.mjs");
const { prepareMaps } = await load("src/server/maps/prepare_maps.ts");

const arg = (name, value) => process.argv.find(v => v.startsWith(name + "="))?.split("=")[1] ?? value;
const port = Number(arg("--port", 2611)), secs = Number(arg("--secs", 150)), name = arg("--store", "quest-e2e"), xp = Number(arg("--xp", 6400));
if (!/^quest-[\w-]+$/.test(name)) throw new Error("存档名只能是 quest- 开头，免得清到别人的");
const dir = fileURLToPath(new URL("../../../artifacts/" + name + "/", import.meta.url));
if (!process.argv.includes("--keep")) rmSync(dir, { recursive: true, force: true });
mkdirSync(dir, { recursive: true });
const fixture = await openFileKV(join(dir, "kv")), { baseUrl, fetch } = fixture.sdkOptions;
const kv = createGameKV({ baseUrl, fetch, env: "local", gameId: GAME_ID }), ready = new Map();

async function seed(userId) {
  const store = new KvStoreAdapter({ kv, userId }, { log() {} }, "seed");
  await store.updateSettings(await store.readSettings(), { intro: true, guide: true, readLevel: 26, mutedTips: [...ACCOUNT_RULES.tips, "trial"] });
  if ((await store.readAccount()).version !== null) return;
  const account = { ...createAccount(userId), lv: 26, lingshi: 12000 };
  account.tutorial = { basic: 2, fajue: 2, inherit: 2, trial: true };
  // 昨天打过一趟没领，今天打了一半。
  const kill = (n, more = {}) => ({ kind: "kill", n, transformed: false, ...more }), site = rich => ({ kind: "site", rich });
  applyQuestFacts(account, [site(false), site(false), site(true), kill(160), { kind: "strong", lair: false }, { kind: "extract", valid: true, goods: 3, sites: 3, kills: 160 }], Date.now() - 86400000);
  applyQuestFacts(account, [site(false), site(true), kill(48, { elite: true }), kill(12, { shape: "floater" }), { kind: "extract", valid: true, goods: 2, sites: 2, kills: 60 }], Date.now());
  // 都市计划先垫一段经验，开页就有十几级能领；--xp=0 从头开始。
  earnXp(account.season, xp, 2);
  await store.writeAccount(account, null);
}

class QuestRoom extends GameRoom {
  async onCreate(options) {
    await super.onCreate(options);
    if (secs) this.feeder = setInterval(() => {
      for (const client of this.clients) {
        const account = this.session.saves.accountFor(client), p = [...this.session.players.values()].find(v => v.client === client || v.sessionId === client.sessionId);
        const scene = p && this.session.world.scene[p.entityId];
        if (account && scene) account.stageFacts({ kind: "raid-growth", apply(draft) { applyQuestFacts(draft, [kills()], Date.now()); } }).catch(e => console.error("记任务失败", e.message));
      }
    }, 1500);
  }
  onDispose() { clearInterval(this.feeder); return super.onDispose(); }
  async onAuth(client, options) {
    const auth = super.onAuth(client, options);
    if (!auth) return false;
    if (!ready.has(auth.userId)) ready.set(auth.userId, seed(auth.userId));
    await ready.get(auth.userId);
    return auth;
  }
  localAccount(client) { return { kv, userId: client.auth.userId }; }
}
// 一次少喂一点：喂快了，慢一点的那档渲染还没开始看，几条任务就全满了
const kills = () => ({ kind: "kill", n: 5, transformed: false });

await prepareMaps("demand");
const game = createGameServer(QuestRoom);
await game.listen(port, "127.0.0.1");
console.info("任务验收服已启动 http://127.0.0.1:" + port, dir);
const stop = async () => { await game.gracefullyShutdown(false).catch(() => {}); await fixture.close(); process.exit(0); };
for (const signal of ["SIGINT", "SIGTERM"]) process.on(signal, stop);
if (secs) setTimeout(stop, secs * 1000);
