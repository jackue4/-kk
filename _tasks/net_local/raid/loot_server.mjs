// 联机拾取卡验收用的一次性回环服：正式房间 + 正式掉落规则，只多一个本机口子用来在玩家脚边摆东西、数收到几次拾取。
// 用法：在 服务端/xiuxian-server 下执行 node --import tsx ../../游戏源码/_tasks/net_local/raid/loot_server.mjs [--port=2631] [--secs=150]
// 口子在 port+1：/lay?set=a|spell 摆掉落，/stats 拾取次数，/prices 售价表。只监听回环，存档在 artifacts/loot-e2e-<port>，每次清空。
import { mkdirSync, rmSync } from "node:fs";
import { createServer } from "node:http";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const root = new URL("../../../../服务端/xiuxian-server/", import.meta.url), load = rel => import(new URL(rel, root));
const { createGameServer } = await load("src/server/server.ts");
const { GameRoom } = await load("src/server/GameRoom.ts");
const { createGameKV } = await load("src/server/game-kv/index.ts");
const { KvStoreAdapter } = await load("src/server/account/store.ts");
const { ACCOUNT_RULES, createAccount } = await load("src/server/account/schema.ts");
const { RaidLoot } = await load("src/server/raid/loot.ts");
const { gearRandom, makeGear } = await load("src/server/gear/roll.ts");
const { itemSaleValue } = await load("src/server/gear/shop.ts");
const { GAME_ID } = await load("src/shared/identity.ts");
const { openFileKV } = await load("tests/file-kv.mjs");
const { prepareMaps } = await load("src/server/maps/prepare_maps.ts");

const arg = (name, value) => Number(process.argv.find(v => v.startsWith(name + "="))?.split("=")[1] ?? value);
const port = arg("--port", 2631), secs = arg("--secs", 150);
if (!Number.isInteger(port) || port < 1024 || port > 65000) throw new Error("端口不对");
const dir = fileURLToPath(new URL("../../../../artifacts/loot-e2e-" + port + "/", import.meta.url));
rmSync(dir, { recursive: true, force: true });
mkdirSync(dir, { recursive: true });
const fixture = await openFileKV(join(dir, "kv")), { baseUrl, fetch } = fixture.sdkOptions;
const kv = createGameKV({ baseUrl, fetch, env: "local", gameId: GAME_ID }), ready = new Map();

async function seed(userId) {
  const store = new KvStoreAdapter({ kv, userId }, { log() {} }, "seed");
  await store.updateSettings(await store.readSettings(), { intro: true, guide: true, readLevel: 90, mutedTips: [...ACCOUNT_RULES.tips, "trial"] });
  const account = { ...createAccount(userId), lv: 90, lingshi: 12000 };
  account.tutorial = { basic: 2, fajue: 2, inherit: 2, trial: true };
  account.carry = [{ kind: "tool", use: "reveal", depth: 0 }, { kind: "tool", use: "rune", depth: 0 }];      // 先占两格
  await store.writeAccount(account, null);
}

class LootRoom extends GameRoom {
  async onAuth(client, options) {
    const auth = super.onAuth(client, options);
    if (!auth) return false;
    if (!ready.has(auth.userId)) ready.set(auth.userId, seed(auth.userId));
    await ready.get(auth.userId);
    return auth;
  }
  localAccount(client) { return { kv, userId: client.auth.userId }; }
}

// 只旁听，不改判定
let live;
const log = [], { pick, visibleFor } = RaidLoot.prototype;
RaidLoot.prototype.visibleFor = function (birth) { live = { loot: this, birth }; return visibleFor.call(this, birth); };
RaidLoot.prototype.pick = function (birth, raw) {
  try { const r = pick.call(this, birth, raw); log.push({ ok: true, at: this.now(), ...r }); return r; }
  catch (e) { log.push({ ok: false, code: e.code ?? String(e) }); throw e; }
};

const herb = (region, depth) => ({ kind: "herb", region, depth });
function lay(set) {
  const { loot, birth } = live, actor = loot.actor(birth), [x, y, z] = actor.position, rng = gearRandom();
  const at = (r, a) => [x + r * Math.cos(a), y, z + r * Math.sin(a)];
  if (set === "spell") {
    loot.publishPrivate(loot.reserveDeath(actor, [], [{ k: "item", id: Object.keys(createAccount("x").fajue.own)[0] }]));
    return {};
  }
  const own = [], stack = [];
  // 十件一样的：一半是谁都能捡的，一半是本人的
  for (let i = 0; i < 10; i++) {
    const item = herb(1, 0.3), position = at(0.8, i * 0.6);
    stack.push(itemSaleValue(item));
    if (i % 2) loot.spawnShared(actor.scene, position, [item]); else own.push({ position, item });
  }
  own.push({ position: at(2.2, 0), item: { kind: "mat", region: 3, depth: 0.5 } });
  for (const a of [2, 4]) own.push({ position: at(2.4, a), item: makeGear({ tier: 3, slot: "glove", ilv: 30 }, rng) });
  own.push({ position: at(5.5, 1), item: herb(4, 0.5) });      // 够不着的
  loot.publishPrivate(loot.reservePrivate(actor, actor.scene, own));
  return { worth: stack.reduce((a, b) => a + b) };
}
function prices() {
  const out = [];
  for (const kind of ["herb", "mat"]) for (let region = 0; region < 5; region++) for (let d = 0; d <= 20; d++)
    for (const from of [undefined, 0, 4]) {
      const raw = { kind, region, depth: d / 20, ...(from !== undefined && { sourceRegion: from }) };
      out.push({ raw, value: itemSaleValue(raw) });
    }
  for (const use of ["rune", "reveal"]) out.push({ raw: { kind: "tool", use, depth: 0 }, value: itemSaleValue({ kind: "tool", use }) });
  return out;
}

await prepareMaps("demand");
const game = createGameServer(LootRoom);
await game.listen(port, "127.0.0.1");
const side = createServer((req, res) => {
  const url = new URL(req.url, "http://x");
  let body;
  try {
    if (url.pathname === "/lay") body = lay(url.searchParams.get("set"));
    else if (url.pathname === "/stats") body = { log, bag: live ? live.loot.actor(live.birth).loadout.bag.length : -1 };
    else if (url.pathname === "/prices") body = prices();
    else if (url.pathname === "/stop") { body = {}; setTimeout(stop, 200); }
  } catch (e) { body = { error: e.code ?? String(e) }; }
  res.writeHead(body ? 200 : 404, { "content-type": "application/json" });
  res.end(JSON.stringify(body ?? {}));
}).listen(port + 1, "127.0.0.1");
console.info("拾取卡验收服已启动 http://127.0.0.1:" + port, dir);
const stop = async () => { side.close(); await game.gracefullyShutdown(false).catch(() => {}); await fixture.close(); process.exit(0); };
for (const signal of ["SIGINT", "SIGTERM"]) process.on(signal, stop);
if (secs) setTimeout(stop, secs * 1000);
