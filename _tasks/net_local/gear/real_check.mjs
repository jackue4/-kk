// PF-36c L2 真服联验：临时本机独立服（随机回环端口、临时文件 KV、隔离测试账号）+ 主工程 headless Godot 探针。
// 探针经桌面传输连服，同进程开着新的备战页和商店页（UI-01）逐步真实点击；本脚本结束后直接读文件 KV 核对最终账本。
// 走的事：鉴定、穿脱、上锁、超频被拒、强化、卖一件、批量卖、卖道具、传承升级、觉醒、扩仓库、买道具、四种挪格子、买两套剑光来回换。
// 运行（游戏源码 目录下，一分钟左右）：node _tasks/net_local/gear/real_check.mjs [--keep]   成功打印 PF36C REAL PASS，非零退出为失败。
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync } from "node:fs";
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
const { AWAKEN } = await load("src/server/account/inherit_rules_data.ts");
const { gearRandom, identifyItem, makeGear } = await load("src/server/gear/roll.ts");
const { itemSaleValue } = await load("src/server/gear/shop.ts");
const { GAME_ID } = await load("src/shared/identity.ts");
const { openFileKV } = await load("tests/file-kv.mjs");

const project = fileURLToPath(new URL("../../../", import.meta.url));
const godot = process.env.GODOT_BIN || ["E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe",
  "D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe"].find(existsSync) || "godot";
const keep = process.argv.includes("--keep");
const scratch = mkdtempSync(join(tmpdir(), "xiuxian-pf36c-real-"));
const profile = join(scratch, "profile");
const USER = "pf36c-real";
const START = 80000;      // 够买两套剑光、扩一次仓库
const SHARDS = 100;       // 够点一次觉醒
const INH = "tayun_bu";
const events = [];
const errors = [];
let fixture, game, engine, enginePid = 0, sidecarPid = 0, engineExit;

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
    assert.ok(performance.now() < end, "等待超时 " + label);
    await wait(50);
  }
}

// 服务端存档里的物品与探针视图用同一口径比较：装备看实例号、等级、经验、锁、鉴定；其余看种类与用途。
const norm = list => list.map(it => it.kind === "gear"
  ? { kind: "gear", uid: it.uid, lv: it.lv, exp: it.exp, lk: it.lk, unid: it.unid }
  : { kind: it.kind, use: it.use ?? "" });

function walk(dir, out = []) {
  for (const name of readdirSync(dir)) {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) walk(path, out); else out.push(path);
  }
  return out;
}

try {
  console.info("PF36C logs", scratch);
  mkdirSync(profile);
  fixture = await openFileKV(join(scratch, "kv"));
  const { baseUrl, fetch: localFetch } = fixture.sdkOptions;
  const kv = createGameKV({ baseUrl, fetch: localFetch, env: "local", gameId: GAME_ID });

  // 隔离测试账号：一件未鉴定高品徽章（鉴定 / 穿脱 / 上锁 / 强化）、两件喂掉的凡品、一件单卖的珍品、两件批量卖的凡品、一株草，
  // 一枚得到过四次、手里三份、一次都没觉醒的传承，和够点一次的觉醒碎片。
  const rng = gearRandom(3636n);
  const a = makeGear({ slot: "badge", tier: 4, ilv: 1 }, rng);
  const b1 = makeGear({ slot: "glove", tier: 0, ilv: 1 }, rng);
  const b2 = makeGear({ slot: "watch", tier: 0, ilv: 1 }, rng);
  const c = makeGear({ slot: "core", tier: 3, ilv: 1 }, rng);
  const [d1, d2] = ["glove", "watch"].map(slot => makeGear({ slot, tier: 0, ilv: 1 }, rng));
  for (const it of [b1, b2, c, d1, d2]) identifyItem(it, rng);
  assert.ok(a.unid && !b1.unid && !c.unid);
  const account = { ...createAccount(USER), lv: 17, lingshi: START, shards: SHARDS, stash: [a, b1, d1, b2, c, { kind: "herb", region: 0 }, d2] };
  account.inherit.owned[INH] = { n: 4, cnt: 3, lv: 1, xp: 0, aw: 0 };
  const worth = [c, d1, d2, { kind: "tool", use: "reveal" }].reduce((sum, it) => sum + itemSaleValue(it), 0);
  await new KvStoreAdapter({ kv, userId: USER }, { log() {} }, "seed").writeAccount(account, null);

  class RealRoom extends GameRoom {
    onAuth(client, options) {
      const auth = super.onAuth(client, options);
      return auth ? { ...auth, userId: USER } : false;
    }
    localAccount(client) { return { kv, userId: client.auth.userId }; }
  }
  game = createGameServer(RealRoom);
  await game.listen(0, "127.0.0.1");
  const port = game.transport.server.address().port;
  console.info("PF36C server", "127.0.0.1:" + port);

  // 用户目录与临时目录都指向本次临时目录，探针、侧车回执与可能的本地档都落在这里，便于核对和回收。
  const env = { ...process.env, APPDATA: profile, LOCALAPPDATA: profile, XDG_DATA_HOME: profile, XDG_CONFIG_HOME: profile,
    // 用户目录换掉以后 Windows 的 python 启动器会以为没装过 Python、自动装一份：关掉。
    PYTHON_MANAGER_AUTOMATIC_INSTALL: "false",
    TEMP: profile, TMP: profile, TMPDIR: profile, XIUXIAN_SIDECAR_NODE: process.execPath };
  engine = spawn(godot, ["--headless", "--path", project, "--rendering-method", "gl_compatibility", "--max-fps", "60",
    "--log-file", join(scratch, "godot.log"), "--script", "res://_tasks/net_local/gear/real_probe.gd", "--",
    "--xiuxian-desktop", "--server=http://127.0.0.1:" + port, "--debug-player=" + USER,
    ...Object.entries({ a, b1, b2, c, d1, d2 }).map(([name, it]) => "--uid-" + name + "=" + it.uid)],
  { cwd: project, env, windowsHide: true, stdio: ["ignore", "pipe", "pipe"] });
  engine.once("error", error => errors.push(error.message));
  engine.once("exit", (code, signal) => { engineExit = { code, signal }; });
  for (const stream of [engine.stdout, engine.stderr]) {
    createInterface({ input: stream }).on("line", line => {
      if (line.includes("SCRIPT ERROR")) errors.push(line);
      if (line.startsWith("PF36C ")) {
        try {
          const row = JSON.parse(line.slice(6));
          if (row.event === "started") enginePid = row.enginePid;
          if (row.sidecarPid > 0) sidecarPid = row.sidecarPid;
          if (row.event === "error") errors.push(row.step + " " + row.message);
          events.push(row);
        } catch (error) { errors.push(error.message); }
      }
      if (line) console.info("[godot] " + line.slice(0, 400));
    });
  }

  const final = await until("探针完成全部操作", () => events.find(row => row.event === "final"), 180_000);
  await until("探针退出", () => engineExit, 20_000);
  assert.equal(engineExit.code, 0, "探针退出码 " + JSON.stringify(engineExit));
  assert.ok(events.some(row => row.event === "exit" && row.ok));
  await until("侧车随探针回收", () => !alive(sidecarPid) && !alive(enginePid), 10_000);

  // 关服后直接读磁盘上的文件 KV，不经服务端缓存。
  await game.gracefullyShutdown(false);
  game = undefined;
  const doc = JSON.parse(readFileSync(fixture.path, "utf8"));
  const row = doc.entries.find(e => e.store === "account" && e.key === USER && !e.isDeleted);
  assert.ok(row, "文件 KV 缺测试账号");
  const saved = row.value;
  const view = final.ledger;
  const ledger = { lingshi: saved.lingshi, ring_cap: saved.ringCap, stash_cap: saved.stashCap, shards: saved.shards, inherit: saved.inherit.owned[INH], stash: norm(saved.stash), gear: norm(saved.gear),
    ring: norm(saved.ring), carry: norm(saved.carry) };
  assert.deepEqual(ledger, view, "服务端账本与探针视图不一致");
  // 逐项复核预期结果，避免两边同错。
  const find = (list, uid) => list.find(it => it.uid === uid);
  const fa = find(saved.stash, a.uid);
  assert.ok(fa && !fa.unid && !fa.lk && (fa.lv > 0 || fa.exp > 0), "主装备应已鉴定、解锁、强化并回到仓库");
  assert.equal(saved.gear.length, 0, "最终应已卸下");
  assert.ok(!find(saved.stash, c.uid), "出售件仍在");
  assert.ok(!find(saved.stash, d1.uid) && !find(saved.stash, d2.uid), "批量卖的还在");
  const fed = [b1.uid, b2.uid].filter(uid => !find(saved.stash, uid));
  assert.equal(fed.length, 2, "强化材料未消耗");
  assert.equal(saved.stash.filter(it => it.kind === "tool" && it.use === "reveal").length, 1, "买两张卖一张，应剩一张");
  assert.equal(saved.stash.length, 3, "仓库应只剩主装备、一株草、一张显形符");
  assert.equal(saved.stashCap, 70, "仓库应扩到七十格");
  const grown = saved.inherit.owned[INH];
  assert.deepEqual([grown.n, grown.cnt, grown.aw, grown.lv > 1], [4, 1, 1, true], "传承应喂掉两份、升了级、点了一次觉醒");
  assert.equal(saved.shards, SHARDS - AWAKEN[0][0], "觉醒碎片应扣掉第一级的价钱");
  assert.equal(saved.ring.length, 0, "储物戒应已取空");
  assert.equal(saved.carry.length, 0, "随身格应已放空");
  // 钱按表价独立算一遍：强化的价钱看探针那步记的差，其余全部能算出来。
  const spent = events.find(row => row.event === "step" && row.step === "强化").delta;
  assert.ok(spent < 0, "强化没花钱");
  assert.equal(saved.lingshi, START - ECON.IDENTIFY[4] + spent + worth - 2 * 2 * ECON.TOOL_PRICE.reveal - ECON.STASH_PRICE[0] - SWORD_SKINS.gold - SWORD_SKINS.ice, "余额和表价对不上");
  assert.deepEqual(saved.blade, { owned: ["gold", "ice"], worn: "gold" }, "剑光应买到两套、最后用着鎏金");
  // 每次点击的请求号都应在本人存档流水中恰好登记一次，且没有多出的装备流水。
  const booked = saved.settlementIds.filter(id => /^(gear|inherit):/.test(id));
  // 二十一步各一笔，另含限频前连点成功的锁定；被限频拒绝的那笔不得入账。
  assert.ok(final.requestIds.length >= 21, "确认步数不足");
  assert.equal(final.kinds.filter(kind => kind === "inherit").length, 2, "传承该有两笔");
  assert.equal(final.rejectedIds.length, 1, "应恰好一笔被限频拒绝");
  assert.deepEqual([...booked].sort(), final.requestIds.map((id, i) => final.kinds[i] + ":" + id).sort(), "服务端流水与探针请求不一致");
  assert.ok(!final.rejectedIds.some(id => saved.settlementIds.some(row => row.endsWith(id))), "被拒请求入了流水");
  assert.equal(final.requests, final.requestIds.length + final.rejectedIds.length);
  // 本地没有任何客户端存档文件。
  const local = walk(profile).filter(path => /xiuxian_(profile|stash)|xiuxian-pf36c-real-.*\.json$/.test(path));
  assert.deepEqual(local, [], "写了客户端存档");
  console.info("PF36C REAL PASS", JSON.stringify({ port, requests: final.requests, confirmed: final.requestIds.length,
    rateLimited: final.rejectedIds.length, pokes: final.pokes,
    lingshi: saved.lingshi, stash: saved.stash.length, fed: fed.length, enhanced: { lv: fa.lv, exp: fa.exp },
    settlements: booked.length, logs: scratch }));
} catch (error) {
  console.error("PF36C REAL FAIL", error);
  process.exitCode = 1;
} finally {
  try {
    // 只结束本脚本启动的引擎及其侧车。
    if (enginePid && alive(enginePid)) process.kill(enginePid, "SIGKILL");
    if (engine && !engineExit) engine.kill("SIGKILL");
    if (sidecarPid && alive(sidecarPid)) process.kill(sidecarPid, "SIGKILL");
    if (game) await game.gracefullyShutdown(false);
    await fixture?.close();
    await until("进程回收", () => (!engine || engineExit) && !alive(enginePid) && !alive(sidecarPid), 8000).catch(error => {
      console.error("PF36C CLEANUP", error.message);
      process.exitCode = 1;
    });
  } catch (error) {
    console.error("PF36C CLEANUP FAILED", error);
    process.exitCode = 1;
  }
  if (!keep && process.exitCode !== 1) rmSync(scratch, { recursive: true, force: true });
  else console.info("PF36C kept", scratch);
  // Colyseus 可能留有计时器，结束后显式退出。
  setTimeout(() => process.exit(process.exitCode ?? 0), 200);
}
