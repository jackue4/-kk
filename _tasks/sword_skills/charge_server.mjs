// 剑蓄力实房走查用的试玩服：觉醒槽一直是满的，身边 24 米没怪就把人挪到最近一只怪前面（六秒最多一次），省得先跑路打怪。只监听本机，不进任何产物。
// 用法（在 服务端/xiuxian-server 下）：node --import tsx ../../游戏源码/_tasks/sword_skills/charge_server.mjs --port=2611 --store=charge-probe
const { Awaken } = await import(new URL("../../../服务端/xiuxian-server/src/server/combat/awaken.ts", import.meta.url));
// --calm：本人不吃伤害也不被打断，看完整流程用；要验挨打打断就别带。
if (process.argv.includes("--calm")) Awaken.prototype.immune = () => true;
const phase = Awaken.prototype.phase;
Awaken.prototype.phase = function (tick) {
  if (!this.locked && !this.active(tick)) this.gauge = 100;
  return phase.call(this, tick);
};
// 记下每一次握键的起落和是谁清掉的，挨打、闪身、松手分得开。
const { MeleeHold } = await import(new URL("../../../服务端/xiuxian-server/src/server/combat/melee_hold.ts", import.meta.url));
for (const name of ["press", "release", "cancelTap", "tryBegin", "clear", "step"]) {
  const old = MeleeHold.prototype[name];
  MeleeHold.prototype[name] = function (...a) {
    const had = this.busy, was = this.charging, out = old.apply(this, a);
    if (name === "clear" ? had : name === "step" ? out : name === "press" ? a[3] !== undefined : out)
      console.info("握键", name, JSON.stringify(a.slice(0, 3)), was ? "蓄着" : "", name === "clear" ? new Error().stack.split("\n")[2].trim().replace(/\(.*[\\/]/, "(") : JSON.stringify(out));
    return out;
  };
}
const at = rel => import(new URL("../../../服务端/xiuxian-server/src/" + rel, import.meta.url));
// 记下每一记蓄力重拳：蓄了几成、挥拳时离目标多远、打没打着。
const { FistChain } = await at("server/combat/melee_chain.ts");
const mobs = new Map();
const punch = FistChain.prototype.punch;
FistChain.prototype.punch = function (f, q, m, now) {
  // 目标先取好再出手：打飞、打死之后就查不到了。
  const was = m.done, t = m.k !== undefined && !was && this.find(q, m.target), out = punch.call(this, f, q, m, now);
  if (m.k !== undefined && !was && !t) console.info("重拳查不到目标", f.tick, JSON.stringify(m.target), "带保护的", !!q.rising?.(m.target?.key), "血", mobs.get(m.target?.key)?.hp);
  if (m.k !== undefined && !was && m.done) {
    const c = this.center(f);
    console.info("重拳", f.tick, "起", m.tick, "成", m.k, "空", m.whiff, "离", t ? Math.hypot(t.aim.x - c.x, t.aim.y - c.y, t.aim.z - c.z).toFixed(2) : "没目标", "体", t?.bodyRadius, t?.body && JSON.stringify(t.body), "飞", !!t?.launched);
  }
  return out;
};
const { GameRoom } = await at("server/GameRoom.ts");
const { EntityKind } = await at("server/entity_pool.ts");
const create = GameRoom.prototype.onCreate;
GameRoom.prototype.onCreate = async function (...args) {
  await create.apply(this, args);
  const { players, world: w } = this.session, step = w.step, moved = new Map();
  w.step = function (tick) {
    step.call(w, tick);
    for (const { entityId: id, combat } of players.values()) {
      if (!combat || tick - (moved.get(id) ?? tick - 100) < 120) { if (!moved.has(id)) moved.set(id, tick); continue; }
      let best = 1e9, foe = -1;
      for (let i = 0; i < w.kind.length; i++) {
        if (w.kind[i] !== EntityKind.MONSTER || w.scene[i] !== w.scene[id]) continue;
        const d = Math.hypot(w.x[i] - w.x[id], w.z[i] - w.z[id]);
        if (d < best) { best = d; foe = i; }
      }
      if (foe < 0 || best < 24 || process.argv.includes("--stay")) continue; // --stay：留在出生点，空地上看画面
      moved.set(id, tick);
      w.x[id] = w.x[foe] + 9; w.y[id] = w.y[foe] + 2.4; w.z[id] = w.z[foe];
      console.info("挪到怪前", foe, w.x[id].toFixed(1), w.y[id].toFixed(1), w.z[id].toFixed(1));
    }
  };
};
// --tank：野怪血量放大一万倍，第一拳打不死，才量得到后面那一记重拳。
{
  const { Mob } = await at("server/ai/mob.ts");
  const advance = Mob.prototype.advance, done = new WeakSet();
  Mob.prototype.advance = function (...a) {
    if (!done.has(this) && this.current.hp > 0 && process.argv.includes("--tank")) { done.add(this); this.current.hp = this.current.maxHp *= 10000; }
    mobs.set(this.current.id, this.current);
    return advance.apply(this, a);
  };
}
// 觉醒第四招要剑 15 级，新号直接给满。
const { KvStoreAdapter } = await at("server/account/store.ts");
let opened = 0;
const write = KvStoreAdapter.prototype.writeAccount;
KvStoreAdapter.prototype.writeAccount = function (account, version) {
  if (version === null) account.wxp = { ...account.wxp, sword: [20, 0], fist: [20, 0] };
  // --skin=gold：新号带着这套剑光进来；写几套（--skin=neon,ice）就按开号先后轮着给，验互相看得见。
  const skins = process.argv.find(a => a.startsWith("--skin="))?.slice(7).split(",");
  const skin = version === null && skins ? skins[opened++ % skins.length] : undefined;
  if (version === null && skin) account.blade = { owned: [skin], worn: skin };
  return write.call(this, account, version);
};
await import("../net_local/play_server.mjs");
