import assert from "node:assert/strict";

// 只在本机测试进程缩短随机等待并摆放测试席，绝不改写渊瞳生命、命中、阶段、桥面或遗藏。
// 辅助席由真实 SDK 加入同房，沿用普通账号、战斗流和每一步的动作状态；客户端退房统一由调用方收尾。
export async function verifySeaBattle({ room, load, until, act, accounts, wait, recover, helpers }) {
  const { YuantongRoom } = await load("src/server/ai/yuantong_boss.ts");
  const { STAGE } = await load("src/server/ai/yuantong_rules.ts");
  const { EventKind } = await load("src/shared/sync_frame.ts");
  const { skillCode } = await load("src/shared/cast_input.ts");
  const { SceneId } = await load("src/shared/scene.ts");
  const { world: w, raid, combat, players } = room.session;
  const sea = raid.sf, stage = sea.raid.stage, center = stage.deck.at(STAGE.GAP_S, 0);
  const human = client => players.get(accounts[client].id);
  const status = p => p.combat && raid.status(p.combat.seat);
  const clients = ["A", "B"], equipment = {};
  const project = raid.projection, pick = raid.pick;
  const stats = new Map(clients.map(c => [human(c).userId, { sent: new Set(), bag: 0, gear: new Set(), picked: new Set(), rejected: {} }]));
  const party = await helpers();
  const snapshot = () => sea.snapshot();
  await until("旧金山辅助席等待同图战斗基线", () => party.length > 0 && party.every(p => p.ready && p.combat &&
    w.scene[p.entityId] === SceneId.SFGATE && status(p)?.hp > 0), 18000);
  // 按普通招式空档穿插其他槽，避免只连点一个仍在冷却的长招造成无效等候。
  const rotation = [3, 0, 2, 0, 0, 0].map(slot => skillCode({ kind: "hero", id: "yujian", form: "base", slot }));
  const step = w.step, advance = YuantongRoom.prototype.step, emit = combat.emit;
  const modes = [], receipts = {}, seats = new Set(party.map(p => p.entityId));
  const seq = party.map(p => p.lastReceivedInputSeq);
  const phases = new Set(), positions = new Map();
  let attacks = 0, attempts = 0, first = -1, paused = false, seen = false, warning = false, checking = false;
  const put = (p, pos) => {
    const id = p.entityId;
    if (p.connected && p.ready && w.scene[id] === SceneId.SFGATE) {
      [w.x[id], w.y[id], w.z[id]] = pos;
      // 摆位和复原脱困走同一个重置入口。只改坐标的话，移动模块仍按摆位前的高空下落计时，松手后头几步会误拒。
      if (clients.some(c => human(c) === p)) { p.motion?.restored({ x: pos[0], y: pos[1], z: pos[2] }); p.correctionPending = true; }
    }
  };
  // 在已塌桥块上方给一次统一起点，取样全程禁止摆位或校正注入。只据正式移动步和客户端各自观测验收。
  let track;
  const drops = client => {
    const p = human(client);
    return raid.visibleDrops(p.sessionId, p.recoveryId);
  };
  const inspect = async (client, visible) => {
    const v = await act(client, "inspect-eye", "eye");
    assert.equal(v.round, human(client).recoveryId);
    assert.equal(v.visible, visible);
    assert(visible ? v.hp > 0 && v.fallen > 0 : v.fallen === 0);
    if (visible) assert(Math.hypot(v.pos[0] - center.x, v.pos[2] - center.z) < 170, "渊瞳虽已呈现，本机仍不在桥边");
    return v;
  };
  try {
    // 只旁听正式房的单席投影和拾取结果。每份遗藏有多件相邻物品，必须用实际到达的物品号对账。
    raid.projection = function(seat, viewer) {
      const delta = project.call(raid, seat, viewer), row = stats.get(seat.userId);
      if (delta && row) {
        for (const item of delta.add) if (item.key.startsWith("drop:")) row.sent.add(item.data.id);
        if (delta.pack) {
          row.bag = delta.pack.bag.length;
          row.gear = new Set(delta.bag.filter(item => item.kind === "gear").map(item => item.uid));
        }
      }
      return delta;
    };
    raid.pick = function(session, round, input) {
      const p = clients.map(human).find(v => v.sessionId === session && v.recoveryId === round);
      const row = p && stats.get(p.userId);
      try {
        const result = pick.call(raid, session, round, input);
        if (row && result.count > 0) row.picked.add(input.dropId);
        return result;
      } catch (e) {
        if (row) row.rejected[e.code ?? "other"] = (row.rejected[e.code ?? "other"] ?? 0) + 1;
        throw e;
      }
    };
    // SDK 席只传帧确认，脚本摆位没有真实的移动末样。只让辅助席的站位对应空战，不改真人、命中和冷却。
    for (const p of party) {
      const motion = p.motion;
      assert(motion && !Object.hasOwn(motion, "lastAppliedMode"));
      Object.defineProperty(motion, "lastAppliedMode", { configurable: true, get: () => 4 });
      modes.push(motion);
    }
    // CombatRoom.input 返回成功只表示意图入队，真正出招与拒绝按每个槽的权威回执统计。
    combat.emit = function (event) {
      if (event.kind === EventKind.CAST && seats.has(event.id)) {
        const key = (event.ok ? "ok/" : "reject/") + event.skill;
        receipts[key] = (receipts[key] ?? 0) + 1;
      }
      return emit(event);
    };
    if (process.argv.includes("--sf-giant")) {
      // 两台客户端先看同一名巨卫，再由战斗辅助席击杀。伤害、击杀归属与活动钟不能由探针指定。
      // 地图上还有多处同种精英混营。锁定断桥南头，不能拿远处先刷新的低编号怪当目标。
      const camp = sea.raid.table.camps.find(c => c.id === "deck1180");
      assert.deepEqual(camp?.kinds, ["sf_giant"]);
      const timeline = snapshot().timeline;
      assert.equal(timeline.phase, "IDLE");
      const p = party[0];
      let target, castAt = 0;
      const find = () => {
        const id = w.kind.findIndex((_, i) => i >= 40 && w.scene[i] === SceneId.SFGATE &&
          Math.hypot(w.x[i] - camp.pos.x, w.y[i] - camp.pos.y, w.z[i] - camp.pos.z) <= 45 &&
          raid.model({ id: i, incarnation: w.incarnation[i] })?.kind === "sf_giant");
        return id >= 0 && { id, incarnation: w.incarnation[id] };
      };
      w.step = function(tick) {
        // 第四槽冷却 14 秒，原来每两秒只按这一个槽，擦空后整段只剩冷却拒绝。
        // 沿用同场首领的轮换和节奏，仍由一名辅助席发意图，最终必须拿到这名巨卫的真实末击。
        if (castAt && w.tick >= castAt && (w.tick - castAt) % 8 === 0 && p.ready && status(p)?.hp > 0) {
          const skill = rotation[((w.tick - castAt) / 8) % rotation.length];
          seq[0] = Math.max(seq[0], p.lastReceivedInputSeq) + 1;
          combat.input(p.combat, tick, seq[0], { kind: "cast", skill, dx: 1, dy: 0, dz: 0, renderTick: w.tick });
        }
        step.call(w, tick);
        const { x, y, z } = camp.pos;
        for (const [i, client] of clients.entries()) put(human(client), [x + 31 + i * 2, y + 18, z]);
        // 与巨卫保持两米、朝正前方出招，避免起点和目标重合令方向判定退化。
        put(p, target ? [w.x[target.id] - 2, w.y[target.id] + 0.2, w.z[target.id]] : [x + 41, y, z]);
      };
      try {
        target = await until("真实寒雾巨卫入场", find, 4500);
        // 空闲端还没有移动末样，镜头可能仍在出生地。两席各用一次真实步行同步校正，再等同代木偶入场。
        await Promise.all(clients.map(c => act(c, "step-eye", "eye-step")));
        await Promise.all(clients.map(async client => {
          const start = performance.now();
          for (;;) {
            const view = await act(client, "inspect-eye", "eye");
            assert(!view.visible && w.incarnation[target.id] === target.incarnation, "巨卫换代或提前出现渊瞳");
            const distance = Math.hypot(view.pos[0] - camp.pos.x, view.pos[2] - camp.pos.z);
            if (distance < 60 && view.nearby.includes(target.id)) {
              console.info("PF59D3 巨卫同屏", client, target.id, Math.round(distance), Math.round(performance.now() - start));
              break;
            }
            assert(performance.now() - start < 4500, client + " 未到断桥营地或未接到同一巨卫");
            await wait(120);
          }
        }));
        castAt = w.tick + 3;
        const death = await until("巨卫正式末击", () => raid.deathOf(target), 15000);
        assert.equal(death.userId, p.userId);
        await wait(450);
        const now = snapshot();
        assert.equal(now.timeline.phase, "IDLE");
        assert.equal(now.timeline.endsAt, timeline.endsAt);
        assert.ok(!now.eye);
        console.info("PF59D3 GIANT PASS", target.id, death.tick, now.timeline.endsAt);
      } finally {
        console.info("PF59D3 巨卫回执", JSON.stringify({ receipts, hp: status(p)?.hp, ticks: castAt ? w.tick - castAt : 0 }));
        w.step = step;
      }
    }
    // 只动当前世界的空闲和预警截止时刻，每步仍调用原活动抽签。其他地图和其他房不受影响。
    YuantongRoom.prototype.step = function () {
      if (this.w === w) {
        if (this.clock.phase === "IDLE") this.clock.deadline = Math.min(this.clock.deadline, w.tick);
        if (this.clock.phase === "WARN") {
          warning = true;
          this.clock.deadline = Math.min(this.clock.deadline, w.tick + 36);
        }
      }
      return advance.call(this);
    };
    w.step = function(tick) {
      const { timeline, eye } = snapshot();
      if (eye) {
        seen = true;
        phases.add(eye.phase);
        if (timeline.director === "FIGHT" && eye.hp > 0) {
          if (first < 0) first = w.tick;
          if (!checking && stage.deck.snapshot().fallen > 0) paused = true;
          if ((w.tick - first) % 200 === 0) console.info("PF59 目击渊瞳", {
            tick: w.tick, hp: eye.hp, phase: eye.phase, attacks, attempts, receipts, fallen: stage.deck.snapshot().fallen,
          });
          // 与真实输入一样在推进本步世界前入队，错开起手避免模拟同一帧的网络突发。
          if (!paused && eye.state !== "shift") for (const [i, p] of party.entries()) {
            if ((w.tick - first - i) % 8 || !p.combat || !p.ready || !(status(p)?.hp > 0)) continue;
            const slot = rotation[Math.floor((w.tick - first) / 8) % rotation.length];
            attempts++;
            seq[i] = Math.max(seq[i], p.lastReceivedInputSeq) + 1;
            if (combat.input(p.combat, tick, seq[i], { kind: "cast", skill: slot, dx: 1, dy: 0, dz: 0,
              renderTick: w.tick })) attacks++;
          }
        }
      }
      step.call(w, tick);
      // 保持真人位于参与半径内，但远离落点，避免保护结束前就因自动拾取改变清单。
      for (const [i, client] of clients.entries()) {
        if (track && client === "A") {
          const id = human(client).entityId;
          track.push([w.tick, w.x[id], w.y[id], w.z[id], human(client).motion.lastAppliedMode]);
        } else if (positions.get(client) !== null) put(human(client), positions.get(client) ?? [center.x + 86 + i * 8, center.y + 65, center.z]);
      }
      for (const p of party) put(p, eye?.visible && eye.hp > 0 ?
        [eye.position.x, eye.position.y - 0.95, eye.position.z] : [center.x, center.y + 45, center.z]);
    };
    // 开场也先让客户端产生移动样本，使各自的实际镜头随权威位置到达桥边，再进入断桥验收。
    await wait(250);
    for (const c of clients) await act(c, "step-eye", "eye-step");
    await until("旧金山正式房渊瞳登场", () => snapshot().timeline.director === "FIGHT", 28000);
    console.info("PF59 EYE FIGHT", { tick: w.tick, warning, participants: party.length });
    await until("真实施法触发断桥", () => {
      if (attempts >= party.length * 3 && !attacks) throw new Error("辅助席没有得到有效输入时钟");
      return paused && snapshot().eye?.visible;
    }, 45000);
    await wait(520);
    const a = await inspect("A", true);
    await inspect("B", true);
    await recover();
    await wait(600);
    const resumed = await inspect("A", true);
    assert(resumed.round > a.round && resumed.fallen >= a.fallen);
    checking = true;
    paused = false;
    const win = await until("渊瞳三阶段实伤击败", () => {
      const v = snapshot();
      return v.timeline.director === "WON" && v.restore && v;
    }, 95000);
    assert(seen && phases.size === 3 && attacks && win.eye.hp === 0);
    assert(raid.deathOf(win.eye)?.victim.kind === "mob");
    assert(stage.deck.snapshot().armed);
    const before = new Set(clients.flatMap(c => drops(c).map(d => d.id)));
    // 战斗中可能在桥缘被击退。另在胜利到正式复原之间重连，保留战中重连断言，且不篡改伤害、受控或桥面。
    let lane;
    if (process.argv.includes("--gap-flight")) {
      const deck = stage.deck;
      // 校正悬空测试席会给客户端积累下落速度，随后首包无法从静止起算。改从尚在的相邻桥面真实走入缺口。
      const route = () => {
        // 预裂块当前仍承重，但重连时可能已掉进海中。起点和进路都必须是未列入本轮破裂的完整块。
        const { changes } = deck.snapshot();
        const gone = new Set(changes.filter(x => x.state === "gone").map(x => x.id));
        const changing = new Set(changes.map(x => x.id));
        const floor = at => sea.raid.surface.floorAt(at.x, at.z, at.y + 1);
        for (const id of gone) {
          const cell = deck.cells()[id];
          if (Math.abs(cell.u) > 10 || Math.abs(cell.s - STAGE.GAP_S) > 100) continue;
          for (const sign of [1, -1]) {
            for (let n = 0; n <= 36; n += 0.5) {
              const s = cell.s + n * sign, u = cell.u;
              if (!deck.standing(deck.cellAt(s, u))) continue;
              const start = deck.at(s + 3 * sign, u), target = deck.at(s - 5 * sign, u);
              // 楼面查询只用脚心。身宽 0.84 米，还须排除邻车、路障等占据角色胶囊的测试起点。
              if (start && target && Math.abs(floor(start) - start.y) < 0.4 &&
                  [1, 2, 3, 4].every(d => {
                    const current = deck.cellAt(s + d * sign, u);
                    return deck.standing(current) && !changing.has(current);
                  }) &&
                  !sea.raid.surface.sweepBlocked(start, target, { mode: 0, level: 90, verticalMps: 0 }) &&
                  [1, 3, 5, 7].every(d => gone.has(deck.cellAt(s - d * sign, u)) && floor(deck.at(s - d * sign, u)) < start.y - 6)) {
                return { cell: deck.cellAt(s + 3 * sign, u), start: { ...start, y: floor(start) }, yaw: Math.atan2(start.x - target.x, start.z - target.z) };
              }
              break;
            }
          }
        }
      };
      lane = await until("寻找实桥相邻断口", route, 8000);
      const { start: p } = lane;
      console.info("PF37 GAP 起点", JSON.stringify(lane));
      // 在断线前固定站位，让新代从真实桥面重新初始化。避免把前一代持续下坠的速度带进取样。
      // 每帧上报旧约束会额外占用浏览器本机请求队列；仅定位导航缓存时显式打开。
      if (process.argv.includes("--trace-gap")) await act("A", "watch-gap", "gap-watch");
      positions.set("A", [p.x, p.y, p.z]);
      await wait(300);
    }
    if (lane) {
      await recover();
      await wait(350);
      const baseline = await act("A", "inspect-eye", "eye");
      assert(baseline.round > resumed.round && baseline.fallen > 0 && stage.deck.standing(lane.cell));
      const { start: p, yaw } = lane;
      console.info("PF37 GAP 基线", JSON.stringify([baseline.pos, baseline.deckY, baseline.ground, baseline.floor, baseline.velocity, stage.deck.standing(lane.cell), sea.raid.surface.floorAt(p.x, p.z, p.y)]));
      const motion = human("A").motion, apply = motion.apply;
      // 若残余效果仍在，单独记录受控回执与实际移动申请，不能把击退当成自由行走，也不能忽略真实拒绝。
      let gap, rejects = 0, moves = 0;
      const requests = [], controls = [];
      const beforeStep = w.step;
      const note = () => {
        const state = status(human("A"));
        if (state?.forced || motion.controlled) controls.push([w.tick, state?.hp, state?.forced, motion.controlled]);
      };
      // 测量是否正常下落被拒，排除误把同一笔起飞输入当成自然穿过缺口。
      motion.apply = function(world, id, birth, request) {
        const from = { x: world.x[id], y: world.y[id], z: world.z[id] };
        const remaining = this.budget?.remaining();
        const ok = apply.call(this, world, id, birth, request);
        requests.push([world.tick, request.mode, this.state?.mode, remaining, ok, this.controlled,
          from.x, from.y, from.z, request.x, request.y, request.z]);
        if (ok) moves++;
        else if (++rejects <= 4) {
          const shape = sea.raid.surface;
          console.info("PF37 GAP 拒绝", JSON.stringify([world.tick, from, request, remaining, this.controlled,
            status(human("A"))?.forced, this.state, shape.floorAt(request.x, request.z, request.y),
            this.state && shape.sweepBlocked(from, request, this.state)]));
        }
        return ok;
      };
      track = [];
      w.step = function(tick) { beforeStep.call(this, tick); note(); };
      try {
        gap = await act("A", "cross-gap/" + yaw, "gap");
        await wait(180);
      } finally {
        motion.apply = apply;
        w.step = beforeStep;
      }
      console.info("PF37 GAP 受控", JSON.stringify(controls));
      console.info("PF37 GAP 申请", JSON.stringify(requests));
      const samples = track;
      track = undefined;
      positions.delete("A");
      const low = Math.min(...samples.map(x => x[2]));
      const high = Math.max(...samples.slice(samples.findIndex(x => x[2] === low)).map(x => x[2]));
      console.info("PF37 GAP", JSON.stringify({ p, low, high, moves, rejects, gap, samples }));
      // 正式已禁用通用飞行入口，单独核对未误开放和预留入口经过落地、受控、能量门后实际启动。
      assert.equal(gap.keyBlocked, true, "通用飞行键不应在断桥处解锁");
      assert.equal(gap.started, true, "预留飞行入口未启动");
      assert(Math.hypot(gap.start[0] - p.x, gap.start[2] - p.z) < 3 && Math.abs(gap.start[1] - p.y) < 0.6 && gap.grounded);
      assert(low < p.y - 1 && gap.low < p.y - 1, "桥洞仍有悬空支撑");
      assert(high > p.y + 5 && gap.high > p.y + 5, "断桥后未能重新起飞");
      assert.equal(controls.length, 0, "受控时不能验收自由下落");
      assert.equal(rejects, 0, "桥洞下落和起飞不应回拉");
      console.info("PF37 GAP PASS");
    }
    const fresh = client => drops(client).filter(d => !before.has(d.id));
    await until("复原后发放遗藏", () => !snapshot().restore && clients.every(c => fresh(c).length > 0), 18000);
    assert(w.tick * 50 >= win.restore.endsAt && !stage.deck.snapshot().armed);
    const entries = clients.map(fresh);
    for (const list of entries) {
      assert.equal(list.flatMap(e => e.items).length, 20);
      // 传承份数只在涩谷掉。
      assert.ok(list.flatMap(e => e.extras ?? []).every(e => e.kind !== "copy"));
    }
    assert(!entries[0].some(a => entries[1].some(b => a.id === b.id)));
    await wait(480);
    for (const [i, c] of clients.entries()) {
      const state = stats.get(human(c).userId), mine = entries[i].filter(e => e.items.length);
      const view = await inspect(c, false), other = entries[1 - i];
      // 遗藏含保底装备和九件混合池道具，必须发回服务器确实放入行囊的装备号，不能把掉落号当成装备号。
      const chosen = mine.find(e => e.items[0].kind === "gear" && e.position[1] > STAGE.sea);
      assert(chosen);
      // 每步把人按在桥面高度，客户端仍会从旧位置继续下落，时延下可能停在桥板下方。放到上方后松手，由双方自然落地。
      positions.set(c, [chosen.position[0], chosen.position[1] + 4, chosen.position[2]]);
      await wait(700);
      positions.set(c, null);
      // 记下松手后的每次移动核对，领取失败时能分清是没上报还是被拒。
      const motion = human(c).motion, check = motion.apply, trail = [];
      motion.apply = function(world, id, birth, m) {
        const from = world.y[id], ok = check.call(this, world, id, birth, m);
        if (trail.length < 60) trail.push([w.tick, m.mode, +from.toFixed(2), +m.y.toFixed(2), ok]);
        return ok;
      };
      await wait(900);
      // Godot 只接受真实移动样本的确认；静止席位没有待校正序号。轻按行走，仍由客户端自行选最近一件。
      await act(c, "step-eye", "eye-step");
      await wait(600);
      const received = () => mine.find(item => item.items[0].kind === "gear" && state.gear.has(item.items[0].uid) &&
        state.sent.has(item.id) && state.picked.has(item.id) &&
        !drops(c).some(d => d.id === item.id));
      const detail = () => ({ client: c, at: chosen.position, sent: mine.filter(e => state.sent.has(e.id)).length,
        picked: state.picked.size, bag: state.bag, rejected: state.rejected,
        server: [w.x, w.y, w.z].map(a => a[human(c).entityId]), mode: human(c).motion?.lastAppliedMode, target: chosen.id, real: received()?.id });
      try {
        await until("客户端领取本人遗藏 " + c, () => state.bag > 0 && received(), 10000);
      } finally {
        const after = await inspect(c, false);
        motion.apply = check;
        if (!received()) console.info("PF59 EYE TRAIL", JSON.stringify(trail));
        console.info("PF59 EYE PICK", { ...detail(), before: view.pos, after: after.pos, localBag: after.bag });
      }
      assert(!other.some(e => state.sent.has(e.id) || state.picked.has(e.id)));
      equipment[c] = received().items[0].uid;
      assert.equal(typeof equipment[c], "string");
      positions.delete(c);
    }
    assert.notEqual(equipment.A, equipment.B);
    console.info("PF59 EYE PASS", { warning, phases: [...phases], attempts, attacks, receipts, original: a.round,
      recovered: resumed.round, fallen: resumed.fallen, elapsed: w.tick - first, loot: entries.map(a => a.length) });
    return equipment;
  } finally {
    w.step = step;
    combat.emit = emit;
    raid.pick = pick;
    raid.projection = project;
    for (const motion of modes) delete motion.lastAppliedMode;
    YuantongRoom.prototype.step = advance;
  }
}
