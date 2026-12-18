// PF-36i2 L2 真服联验：临时本机独立服（随机回环端口、临时文件 KV、隔离测试账号）+ 主工程 headless Godot 探针。
// 第一轮：预置 10 分钟前下线的账号，首登发放离线收益，视图带 offline、主城提示只一次；
// 第二轮：服务端掐断连接（保留期内）→ 客户端重连，不再发放、不重复提示；主动退出后立即重登不发；
// 第三轮：另一账号预置 9 小时前下线，时长截到 8 小时并跨境界。关服后直接读文件 KV 核账。
// 运行（工程根）：node 游戏源码/_tasks/net_local/account/offline_real_check.mjs   成功打印 PF36I2 REAL PASS，非零退出为失败。
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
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
const { GAME_ID } = await load("src/shared/identity.ts");
const { openFileKV } = await load("tests/file-kv.mjs");

const project = fileURLToPath(new URL("../../../", import.meta.url));
const godot = process.env.GODOT_BIN || ["E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe",
  "D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe"].find(existsSync) || "godot";
const keep = process.argv.includes("--keep");
const scratch = mkdtempSync(join(tmpdir(), "xiuxian-pf36i2-real-"));
const profile = join(scratch, "profile");
const ctl = join(scratch, "ctl");
const U1 = "pf36i2-r1", U3 = "pf36i2-r3";
const USERS = new Set([U1, U3]);
const rooms = new Set();
const errors = [];
const engines = [];
let fixture, game, port;

// ---- 手算口径：只读共享表 progression.json，不引用服务端实现 ----
const P = JSON.parse(readFileSync(join(project, "_tasks/net_shared/out/progression.json"), "utf8"));
const realmOf = lv => Math.floor((lv - 1) / P.LV_PER_REALM);
const xpNeed = lv => Math.floor(P.RANK_XP[realmOf(lv)] * P.XP_STEP ** ((lv - 1) % P.LV_PER_REALM) *
  (P.XP_STEP - 1) / (P.XP_STEP ** P.LV_PER_REALM - 1));
const rate = realm => P.OFFLINE_XP[realm] * P.XP_SCALE[realm];
// 按 progression.gd add_xp 的规则逐级推：跨境时剩余修为按 XP_SCALE 比例换算，used 记本次入账的原单位。
function handGrow(lv, xp, value) {
  let left = value, scale = 1, used = 0;
  while (left > 0 && lv < P.MAX_LV) {
    const need = xpNeed(lv);
    if (xp + left < need) { xp += left; used += left / scale; break; }
    const cost = need - xp;
    used += cost / scale; left -= cost; xp = 0;
    const before = realmOf(lv++);
    if (before !== realmOf(lv)) { const f = P.XP_SCALE[before + 1] / P.XP_SCALE[before]; left *= f; scale *= f; }
  }
  return { lv, xp, used: Math.min(value, used) };
}
const near = (a, b, label) => assert.ok(Math.abs(a - b) <= 1e-6 * Math.max(1, Math.abs(b)), `${label}：${a} ≠ ${b}`);

function alive(pid) {
  if (!pid) return false;
  try { process.kill(pid, 0); return true; } catch (error) { return error.code === "EPERM"; }
}

async function until(label, condition, timeout) {
  const end = performance.now() + timeout;
  for (;;) {
    if (errors.length) throw new Error(errors.join("\n"));
    const value = await condition();
    if (value) return value;
    assert.ok(performance.now() < end, "等待超时 " + label);
    await wait(50);
  }
}

function walk(dir, out = []) {
  for (const name of readdirSync(dir)) {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) walk(path, out); else out.push(path);
  }
  return out;
}

// 直接读磁盘上的文件 KV（每次写都整体落盘），不经服务端缓存。
function kvAccount(user) {
  const doc = JSON.parse(readFileSync(fixture.path, "utf8"));
  const row = doc.entries.find(e => e.store === "account" && e.key === user && !e.isDeleted);
  assert.ok(row, "文件 KV 缺测试账号 " + user);
  return row.value;
}
const offlineIds = acc => acc.settlementIds.filter(id => id.startsWith("offline:"));
const go = name => writeFileSync(join(ctl, name), "");

// 起一个探针进程，事件行以 PF36I2 开头（JSON），只记录本脚本启动的引擎与侧车 pid。
function launch(user, phase) {
  const rec = { user, phase, events: [], enginePid: 0, sidecarPids: new Set(), exit: undefined };
  const env = { ...process.env, APPDATA: profile, LOCALAPPDATA: profile, XDG_DATA_HOME: profile, XDG_CONFIG_HOME: profile,
    TEMP: profile, TMP: profile, TMPDIR: profile, XIUXIAN_SIDECAR_NODE: process.execPath };
  rec.proc = spawn(godot, ["--headless", "--path", project, "--rendering-method", "gl_compatibility", "--max-fps", "60",
    "--log-file", join(scratch, `godot-${phase}.log`), "--script", "res://_tasks/net_local/account/offline_real_probe.gd", "--",
    "--xiuxian-desktop", "--server=http://127.0.0.1:" + game.port, "--debug-player=" + user, "--phase=" + phase, "--ctl=" + ctl],
  { cwd: project, env, windowsHide: true, stdio: ["ignore", "pipe", "pipe"] });
  rec.proc.once("error", error => errors.push(error.message));
  rec.proc.once("exit", (code, signal) => { rec.exit = { code, signal }; });
  for (const stream of [rec.proc.stdout, rec.proc.stderr]) {
    createInterface({ input: stream }).on("line", line => {
      if (line.includes("SCRIPT ERROR")) errors.push(`[${phase}] ${line}`);
      if (line.startsWith("PF36I2 ")) {
        try {
          const row = JSON.parse(line.slice(7));
          if (row.event === "started") rec.enginePid = row.enginePid;
          if (row.sidecarPid > 0) rec.sidecarPids.add(row.sidecarPid);
          if (row.event === "error") errors.push(`[${phase}] ${row.step} ${row.message}`);
          rec.events.push(row);
        } catch (error) { errors.push(error.message); }
      }
      if (line) console.info(`[godot ${phase}] ` + line.slice(0, 400));
    });
  }
  engines.push(rec);
  return rec;
}
const event = (rec, name, timeout = 90_000) => until(`${rec.phase} 事件 ${name}`, () => rec.events.find(r => r.event === name), timeout);
async function finished(rec) {
  await until(`${rec.phase} 探针退出`, () => rec.exit, 30_000);
  assert.equal(rec.exit.code, 0, `${rec.phase} 探针退出码 ` + JSON.stringify(rec.exit));
  assert.ok(rec.events.some(r => r.event === "exit" && r.ok), rec.phase + " 探针未正常结束");
  await until(`${rec.phase} 侧车回收`, () => !alive(rec.enginePid) && [...rec.sidecarPids].every(p => !alive(p)), 10_000);
}

// 本人视图里的离线结果与手算比对，返回结算时长（秒）。
function checkOffline(view, since, startLv, startXp, maxSecs, cap) {
  const off = view.offline;
  assert.equal(view.hasOffline, true, "视图缺 offline");
  assert.deepEqual(Object.keys(off).sort(), ["gain", "id", "realmUp", "secs"]);
  assert.equal(off.id, "offline:" + since, "offline.id");
  if (cap) assert.equal(off.secs, P.OFFLINE_CAP_H * 3600, "时长应截到 8 小时");
  else assert.ok(off.secs >= 600 && off.secs <= maxSecs, `secs ${off.secs} 不在 [600, ${maxSecs}]`);
  const hand = handGrow(startLv, startXp, rate(realmOf(startLv)) * off.secs);
  near(off.gain, hand.used, "gain 与共享表手算");
  assert.equal(off.realmUp, realmOf(hand.lv) > realmOf(startLv), "realmUp");
  assert.equal(view.lv, hand.lv, "视图等级");
  near(view.xp, hand.xp, "视图修为");
  return { secs: off.secs, gain: off.gain, realmUp: off.realmUp, hand };
}

try {
  console.info("PF36I2 logs", scratch);
  mkdirSync(profile);
  mkdirSync(ctl);
  fixture = await openFileKV(join(scratch, "kv"));
  const { baseUrl, fetch: localFetch } = fixture.sdkOptions;
  const kv = createGameKV({ baseUrl, fetch: localFetch, env: "local", gameId: GAME_ID });
  const seed = (user, value) => new KvStoreAdapter({ kv, userId: user }, { log() {} }, "seed").writeAccount(value, null);

  // 隔离账号：U1 筑基 17 级、修为 100，10 分钟前下线（10 分钟收益约 608，不足升级所需 5694）；
  // U3 炼气 10 级、差 50 修为满级，9 小时前下线（截到 8 小时，跨入筑基数级）。offlineSince 为服务端毫秒。
  const S1 = { lv: 17, xp: 100 };
  const S3 = { lv: 10, xp: xpNeed(10) - 50 };
  const seedAt = Date.now();
  const since1 = seedAt - 600_000, since3 = seedAt - 9 * 3600_000;
  await seed(U1, { ...createAccount(U1), ...S1, offlineSince: since1 });
  await seed(U3, { ...createAccount(U3), ...S3, offlineSince: since3 });
  assert.equal(kvAccount(U1).offlineSince, since1, "预置 offlineSince 未落盘");

  class RealRoom extends GameRoom {
    onCreate(options) { super.onCreate(options); rooms.add(this); }
    onDispose() { rooms.delete(this); return super.onDispose(); }
    onAuth(client, options) {
      const auth = super.onAuth(client, options);
      const user = auth ? String(auth.userId).replace(/^debug:/, "") : "";
      return USERS.has(user) ? { ...auth, userId: user } : false;
    }
    localAccount(client) { return { kv, userId: client.auth.userId }; }
  }
  game = createGameServer(RealRoom);
  await game.listen(0, "127.0.0.1");
  port = game.port = game.transport.server.address().port;
  console.info("PF36I2 server", "127.0.0.1:" + game.port);

  // ---------- 第一轮：首登发放 ----------
  const r1 = launch(U1, "r1");
  const login = await event(r1, "login");
  const maxSecs = (Date.now() - since1) / 1000;
  const o1 = checkOffline(login.view, since1, S1.lv, S1.xp, maxSecs, false);
  assert.equal(login.tips.length, 1, "主城离线提示应恰好一次 " + JSON.stringify(login.tips));
  assert.ok(login.tips[0].startsWith("离线闭关 10 分 · 修为 +"), "提示文案 " + login.tips[0]);
  let acc = kvAccount(U1);
  assert.equal(acc.offlineSince, 0, "结算后起点应清零");
  assert.deepEqual(offlineIds(acc), ["offline:" + since1], "结算流水");
  near(acc.xp - S1.xp, o1.gain, "KV 修为增量 = gain");
  const r1Summary = { secs: o1.secs, startupDelayS: +(o1.secs - 600).toFixed(3), gain: o1.gain, tip: login.tips[0] };

  // ---------- 第二轮 a：保留期内断线重连 ----------
  const room = [...rooms].find(r => r.clients.some(c => c.auth?.userId === U1));
  assert.ok(room, "找不到 U1 所在房间");
  // 直接断开底层连接（关闭码 1006，可恢复），服务端走 onDrop 保留座位，客户端 SDK 自动重连。
  room.clients.find(c => c.auth?.userId === U1).ref.terminate();
  const rc = await event(r1, "reconnected", 60_000);
  assert.equal(rc.drops, 1, "应断线一次");
  assert.equal(rc.view.offline.id, login.view.offline.id, "重连后完整视图带同一结算 id");
  assert.equal(rc.view.lv, login.view.lv);
  near(rc.view.xp, login.view.xp, "重连后修为不变");
  assert.equal(rc.tips.length, 1, "重连后不应再次提示 " + JSON.stringify(rc.tips));
  acc = kvAccount(U1);
  assert.equal(acc.offlineSince, 0, "保留期内断线不应记下线起点");
  assert.ok(acc.leaseToken, "保留期内断线不应释放租约");
  assert.deepEqual(offlineIds(acc), ["offline:" + since1], "重连不应新增结算流水");
  near(acc.xp - S1.xp, o1.gain, "重连后修为不变（KV）");

  // ---------- 第二轮 b：主动退出 → 立即重登 ----------
  go("quit");
  await event(r1, "quit");
  const quitAcc = await until("退出后记下线起点", () => { const a = kvAccount(U1); return a.offlineSince > 0 && a; }, 20_000);
  const quitSince = quitAcc.offlineSince;
  assert.ok(quitSince > since1 && quitSince <= Date.now(), "下线起点取服务端时钟");
  assert.ok(!quitAcc.leaseToken, "主动退出应释放租约");
  const quitAt = Date.now();
  go("relog");
  const relog = await event(r1, "relogged");
  const relogGapS = (Date.now() - quitSince) / 1000;
  assert.ok(relogGapS < 120, "重登间隔应 < 2 分钟，实际 " + relogGapS);
  assert.equal(relog.view.hasOffline, false, "2 分钟内重登视图不应带 offline " + JSON.stringify(relog.view.offline));
  assert.equal(relog.view.lv, login.view.lv);
  near(relog.view.xp, login.view.xp, "2 分钟内重登修为不变");
  assert.equal(relog.tips.length, 1, "重登后不应再提示 " + JSON.stringify(relog.tips));
  await finished(r1);
  console.info("PF36I2 r1 quit→relog gap s", relogGapS.toFixed(1), "since quit", quitAt - quitSince, "ms");

  // ---------- 第三轮：9 小时前下线，截到 8 小时 ----------
  const r3 = launch(U3, "r3");
  const login3 = await event(r3, "login");
  const o3 = checkOffline(login3.view, since3, S3.lv, S3.xp, Infinity, true);
  assert.equal(o3.realmUp, true, "应跨境界");
  assert.equal(login3.tips.length, 1, "第三轮提示应一次 " + JSON.stringify(login3.tips));
  assert.ok(login3.tips[0].startsWith("离线闭关 8 小时 0 分 · 修为 +") && login3.tips[0].includes(" · 突破至"),
    "第三轮提示文案 " + login3.tips[0]);
  await finished(r3);

  // ---------- 关服后核账 ----------
  await game.gracefullyShutdown(false);
  game = undefined;
  const a1 = kvAccount(U1), a3 = kvAccount(U3);
  assert.deepEqual(offlineIds(a1), ["offline:" + since1], "U1 离线流水只一条");
  assert.equal(a1.lv, S1.lv);
  near(a1.xp - S1.xp, o1.gain, "U1 修为增量 = gain");
  // 重登不足 2 分钟清掉第一次退出的起点，最后一次退出重新记起点。
  assert.ok(a1.offlineSince > quitSince, `U1 最终起点 ${a1.offlineSince} 应晚于首次退出 ${quitSince}`);
  assert.ok(!a1.leaseToken, "U1 租约应已释放");
  assert.deepEqual(offlineIds(a3), ["offline:" + since3], "U3 离线流水只一条");
  assert.equal(a3.lv, o3.hand.lv, "U3 等级");
  near(a3.xp, o3.hand.xp, "U3 修为");
  assert.ok(a3.offlineSince > since3, "U3 退出后重新记起点");
  const local = walk(profile).filter(path => /xiuxian_(profile|stash)|xiuxian-pf36i2-real-.*\.json$/.test(path));
  assert.deepEqual(local, [], "写了客户端存档");
  console.info("PF36I2 REAL PASS", JSON.stringify({ port,
    r1: { ...r1Summary, kvXpDelta: a1.xp - S1.xp, settlements: offlineIds(a1) },
    r2: { reconnect: { drops: rc.drops, sameId: true, tips: rc.tips.length, offlineSince: 0, leaseKept: true },
      quitRelog: { gapS: +relogGapS.toFixed(1), viewOffline: false, tips: relog.tips.length, finalSinceAfterQuit: a1.offlineSince > quitSince } },
    r3: { secs: o3.secs, gain: o3.gain, realmUp: o3.realmUp, lv: `${S3.lv}→${a3.lv}`, tip: login3.tips[0], settlements: offlineIds(a3) },
    logs: scratch }));
} catch (error) {
  console.error("PF36I2 REAL FAIL", error);
  process.exitCode = 1;
} finally {
  try {
    // 只结束本脚本启动的引擎及其侧车。
    for (const rec of engines) {
      if (rec.enginePid && alive(rec.enginePid)) process.kill(rec.enginePid, "SIGKILL");
      if (!rec.exit) rec.proc.kill("SIGKILL");
      for (const pid of rec.sidecarPids) if (alive(pid)) process.kill(pid, "SIGKILL");
    }
    if (game) await game.gracefullyShutdown(false);
    await fixture?.close();
    await until("进程回收", () => engines.every(rec => rec.exit && !alive(rec.enginePid) &&
      [...rec.sidecarPids].every(p => !alive(p))), 8000).catch(error => {
      console.error("PF36I2 CLEANUP", error.message);
      process.exitCode = 1;
    });
  } catch (error) {
    console.error("PF36I2 CLEANUP FAILED", error);
    process.exitCode = 1;
  }
  if (!keep && process.exitCode !== 1) rmSync(scratch, { recursive: true, force: true });
  else console.info("PF36I2 kept", scratch);
  setTimeout(() => process.exit(process.exitCode ?? 0), 200);
}
