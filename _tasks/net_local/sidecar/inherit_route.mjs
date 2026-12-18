import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { mkdtempSync } from "node:fs";
import { join } from "node:path";
import { setTimeout as wait } from "node:timers/promises";

// 固定编号对应卡内顺序，也接受完整档案编号，避免近音名称绑定错误。
const ids = ["xuanfeng_pogang", "canghai_mingzhu", "tayun_bu", "zhenyue_shanyin", "xuantie_benleiquan",
  "liuxia_fuxianling", "kumu_huichunyin", "baiyou_dunxing", "tianluo_yinsi", "feipu_ningshuang"];

export function resolveId(arg) {
  const id = ids[Number(arg) - 1] ?? arg;
  assert.ok(ids.includes(id), "请传 1 到 10 或完整传承编号");
  return id;
}

// 每段都是实际按下和松开。转向留出前进段，跳跃留出回落段，收招后另按左移。
function planFor(id) {
  const n = ids.indexOf(id) + 1;
  const keys = [];
  const press = (key, start, end) => keys.push([start, key, true], [end, key, false]);
  if ([1, 2, 5, 7, 10].includes(n)) press("Q", 0, n === 5 ? 850 : 110);
  if (n === 8) press("Z", 0, 110);
  if (n === 1 || n === 10) { press("W", 700, 1700); press("D", 1700, 2900); }
  if (n === 2) { press("JUMP", 800, 2100); press("D", 950, 1950); }
  if (n === 3) press("JUMP", 0, 130);
  if (n === 4) { press("D", 0, 850); press("JUMP", 1200, 1340); }
  if (n === 5) press("D", 1200, 2080);
  if (n === 6) { press("SHIFT", 0, 2400); press("W", 300, 1400); press("D", 1400, 2320); }
  if (n === 7) { press("W", 850, 1520); press("SHIFT", 1800, 1890); press("D", 2450, 3000); }
  if (n === 8) press("D", 700, 2150);
  if (n === 9) { press("JUMP", 0, 120); press("W", 430, 1050); }
  if (n === 10) press("JUMP", 1100, 1250);
  const end = [0, 4500, 6000, 2850, 4200, 3200, 3300, 3600, 4000, 2900, 4100][n];
  // 踏云、镇岳整段形态接管，等十五秒自然结束后再探一次交还，断线局单独测恢复。
  if ((n === 3 || n === 4) && !process.argv.includes("--inherit-cut")) {
    if (n === 4) press("A", end, end + 500);
    press("A", 15500, 16000);
    return { run: "move", keys_list: keys.sort((a, b) => a[0] - b[0]), duration: 16600 };
  }
  press("A", end, end + 500);
  return { run: "move", keys_list: keys.sort((a, b) => a[0] - b[0]), duration: end + 1100 };
}

// 单机在单独的临时用户目录执行，沿用正式果实层、按键和碰撞。
async function solo(id, plan, { project, scratch }) {
  const profile = mkdtempSync(join(scratch, "solo-"));
  const env = { ...process.env, APPDATA: profile, LOCALAPPDATA: profile, XDG_DATA_HOME: profile,
    XDG_CONFIG_HOME: profile, TEMP: profile, TMP: profile, PF59B19_SOLO: JSON.stringify(plan) };
  const exe = env.GODOT_BIN ?? env.GODOT ?? "E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe";
  const child = spawn(exe, ["--headless", "--path", project, "--rendering-method", "gl_compatibility",
    "--max-fps", "60", "--log-file", join(profile, "godot.log"), "--script",
    "res://_tasks/net_local/sidecar/main_headless_probe.gd", "--", "--inherit-grant=" + id + ":10:0:6"],
    { cwd: project, env, windowsHide: true, timeout: 75000, stdio: ["ignore", "inherit", "inherit"] });
  await new Promise((resolve, reject) => {
    child.once("error", reject);
    child.once("close", code => code === 0 ? resolve() : reject(new Error("单机退出 " + code)));
  });
}

const distance = (a, b) => Math.hypot(...a.map((v, i) => v - b[i]));

// 按同机墙钟比较画面和当时的权威脚点，包括网络及显示延迟，不拿未来样本补偿。
function summarize(rows, server, run) {
  const samples = client => rows.filter(r => r.client === client && r.run === run && r.event === "kit");
  const a = samples("A"), b = samples("B");
  assert.ok(server.length && a.length && b.some(r => r.pos), "缺少本人、旁观或权威轨迹");
  const gap = points => {
    const offsets = [];
    let i = 0;
    for (const p of points) {
      if (!p.pos || p.t < server[0]?.t || p.t > server.at(-1)?.t) continue;
      while (server[i + 1]?.t <= p.t) i++;
      offsets.push(distance(p.pos, server[i].pos));
    }
    return offsets.length ? Math.max(...offsets) : null;
  };
  // 静止起手按五厘米过滤坐标量化噪声，持续下坠、扎根等情况再对照逐键轨迹。
  const keys = rows.filter(r => r.client === "A" && r.run === run && r.event === "kit-key" && r.down);
  const response = keys.map(k => {
    const start = a.find(r => r.ms === k.ms);
    // 已在下坠时测回升，已在前进时测横移。否则上一段惯性会被当成新按键的响应。
    let low = start.pos[1];
    const moved = a.find(r => {
      if (r.ms <= k.ms) return false;
      const delta = axis => r.pos[axis] - start.pos[axis];
      if (k.key === "D") return delta(0) > 0.05;
      if (k.key === "A") return delta(0) < -0.05;
      if (k.key === "W") return delta(2) < -0.05;
      if (k.key === "JUMP" && start.form !== "tianluo_yinsi") {
        low = Math.min(low, r.pos[1]);
        return r.pos[1] - low > 0.05;
      }
      return distance(r.pos, start.pos) > 0.05;
    });
    return [k.key, moved ? Math.round(moved.ms - k.ms) : null];
  });
  const edges = a.flatMap((p, i) => i && a[i - 1].drive && !p.drive ?
    [[p.ms, distance(a[i - 1].pos, p.pos)]] : []);
  console.info("PF19 RESULT", JSON.stringify({ run, self: gap(a), peer: gap(b), missing: b.filter(p => p.missing).length,
    response, edges, drive: a.filter(p => p.drive).length, hidden: b.filter(p => p.far && !p.visible && !p.tag).length }));
}

export async function run(id, ctx) {
  const { launch, port, http, accountReady, matchMaker, accounts, children, command, rows, snapshot, until } = ctx;
  const plan = planFor(id);
  const cut = process.argv.includes("--inherit-cut");
  console.info("PF19 ROUTE", id, cut, JSON.stringify(plan));
  if (process.argv.includes("--inherit-solo")) return solo(id, plan, ctx);
  launch("A", port, http);
  const login = await accountReady("A");
  assert.equal(login.profile_check.bound, id);
  launch("B", port, http);
  await accountReady("B");
  const rooms = await matchMaker.query({});
  assert.equal(rooms.length, 1);
  const room = matchMaker.getLocalRoomById(rooms[0].roomId);
  const client = room.clients.find(c => c.auth.userId === accounts.A.id);
  assert.ok(client);
  const { session } = room;
  const owner = session.players.get(accounts.A.id);
  for (const who of ["B", "A"]) {
    command(who, "enter");
    await until(who + " 进涩谷", () => snapshot(who, r => r.map === "city" && r.ready && r.motion), 60000);
  }
  const city = await until("同房互见", () => snapshot("A", r => r.map === "city" && r.ready && r.others === 1 && r.motion));
  command("A", "lift");
  await until("真实离地", () => [4, 5].includes(owner.motion.lastAppliedMode), 4500);
  await wait(800);
  if (id === "tianluo_yinsi") {
    // 低空会立即触地，先由房间接受自然爬升再测完整摆动。
    command("A", "inherit-climb");
    await until("荡丝净空", () => rows.some(r => r.event === "kit-height" && r.y > 10), 5000);
  }
  const server = [];
  const tick = session.tick;
  // 重连时本人包可能暂缺，记录形态时钟实际退出的那一步，区分断动作和丢形态。
  let clock, update;
  if (cut) {
    const { serverRoot } = await import("./dependencies.mjs");
    clock = (await import(new URL("src/server/combat/inherit_room.ts", serverRoot))).InheritRoom.prototype;
    update = clock.update;
    clock.update = function (step, alive, down, leftAir, awake) {
      const before = this.id;
      const result = update.call(this, step, alive, down, leftAir, awake);
      if (before && !this.id) console.info("PF19 EXIT", JSON.stringify({ before, step, alive, down, leftAir,
        mode: owner.motion.lastAppliedMode ?? null, ready: owner.ready }));
      return result;
    };
  }
  // 只在隔离房完成本步后读位置和授权，结束立即撤销采样。
  session.tick = function (...args) {
    const result = tick.apply(this, args);
    const seat = owner.combat?.seat;
    if (seat) {
      const w = session.world;
      const st = session.raid.status(seat);
      server.push({ t: Date.now(), tick: w.tick, pos: [w.x[seat.id], w.y[seat.id], w.z[seat.id]],
        mode: owner.motion.lastAppliedMode, kit: !!st?.forced?.kit, forced: st?.forced?.active,
        form: st?.inherit, pace: st?.pace, veil: session.raid.model(seat)?.veiled, hp: st?.hp });
    }
    return result;
  };
  try {
    // 桌面侧车偶有首按过期，只有权威仍未变身且客户端明确取消时才重新按一次 X。
    let form;
    for (let attempt = 0; attempt < 2; attempt++) {
      const after = rows.length;
      command("A", "transform");
      form = await until("X 变身", () => rows.slice(after).find(r => r.event === "form"), 6500);
      if (form.active || form.result !== "cancelled" || server.at(-1)?.form !== "") break;
    }
    assert.equal(form.active, id);
    assert.equal(form.bound, id);
    // 形态时钟在恢复期间应继续扣时，断开前后的服务端状态须一并核对。
    const play = async p => {
      command("B", "inherit/" + JSON.stringify({ ...p, peer: city.self, keys_list: [], duration: p.duration + 300 }));
      await until("乙号开始记录", () => rows.some(r => r.event === "kit" && r.run === p.run && r.client === "B"), 3000);
      command("A", "inherit/" + JSON.stringify(p));
    };
    const finish = async p => {
      await until("双端记录完成", () => rows.filter(r => r.event === "kit-end" && r.run === p.run).length === 2, p.duration + 3500);
      summarize(rows, server, p.run);
    };
    // 踏云变身后立即开始下坠，不能沿用普通招式的等待时间。
    if (id !== "tayun_bu") await wait(350);
    await play(plan);
    if (cut) {
      // 用独立一局断开，避免正常收招和重连清招的观察窗混在一起。
      const index = ids.indexOf(id);
      const at = [1100, 1350, 520, 1800, 1400, 1050, 1170, 1400, 680, 950][index];
      // 滑翔可能提前中止，必须在房间仍有接管证据时断线。
      await until("断线采样点", () => id === "liuxia_fuxianling" ?
        server.at(-1)?.kit && server.at(-2)?.kit :
        rows.some(r => r.client === "A" && r.event === "kit" && r.ms >= at), 3500);
      const atCut = server.at(-1);
      assert.ok(id === "baiyou_dunxing" ? atCut?.veil : atCut?.kit, "断开前招式已停，不能计为中途重连");
      console.info("PF19 CUT", JSON.stringify(atCut));
      const after = rows.length;
      client.ref.terminate();
      const recovered = await until("原席原图恢复", () => snapshot("A", r => r.ready && r.real_way && r.motion && r.round > city.round &&
        r.self === city.self && r.navigation && r.account && !r.masked && r.map === "city", after), 15000);
      assert.ok(recovered.saw_block && recovered.saw_sync && !recovered.leaked_input);
      console.info("PF19 RECOVER", JSON.stringify([recovered.round, Date.now()]));
    }
    await finish(plan);
    // 普通走路也会动，必须看到本次技能的权威接管或隐身才算覆盖。
    const observed = r => id === "baiyou_dunxing" ? r?.veil : r?.kit;
    assert.ok(server.some(observed), "未观察到本次传承生效，请检查输入与回执");
    if (id === "baiyou_dunxing" && !cut)
      assert.ok(rows.some(r => r.client === "B" && r.event === "kit" && r.distance > 4.5 && r.far &&
        !r.visible && !r.tag), "远处仍能看见隐身角色或名牌");
    if (cut) {
      const check = { run: "resume", keys_list: [[0, "D", true], [700, "D", false]], duration: 1300 };
      await play(check);
      const start = server.at(-1).pos;
      await finish(check);
      console.info("PF19 RESUME", JSON.stringify([start, server.at(-1).pos]));
      console.info("PF19 FORM", JSON.stringify([server.at(-1).form, rows.findLast(r => r.client === "A" && r.event === "kit")?.form]));
      assert.ok(server.at(-1).pos[0] - start[0] > 0.5, "恢复后房间没有接受右移");
    }
  } finally {
    if (clock) clock.update = update;
    session.tick = tick;
    for (const r of server) console.info("PF19 SERVER", JSON.stringify(r));
  }
  for (const [who, instance] of children) {
    instance.expectedExit = true;
    command(who, "done");
  }
  await until("退出隔离房", () => rows.filter(r => r.event === "left").length === 2 && !matchMaker.getLocalRoomById(room.roomId), 10000);
}
