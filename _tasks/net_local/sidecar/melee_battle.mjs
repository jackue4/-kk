import assert from "node:assert/strict";

// 只包住临时房的原入口，分开记录受控旧移动、实际拒绝和正常的第四击，避免用房间累计值推断回拉。
export async function verifyMelee(ctx) {
  const { room, accounts, wait, meleeCase: mode } = ctx;
  const { world: w, combat, players, raid, monitor } = room.session;
  const me = players.get(accounts.A.id), id = me.entityId;
  const status = () => raid.status(me.combat.seat);
  const original = { emit: combat.emit, input: combat.input, apply: me.motion.apply, step: combat.step };
  // 五秒监测窗口会清零，跨窗时先记下已经上报的拒绝数，不能直接用两个窗口相减。
  const report = monitor.maybeReport;
  let reported = 0;
  const rejects = () => reported + monitor.input.rejected;
  monitor.maybeReport = function(...args) {
    const count = this.input.rejected;
    const sent = report.apply(this, args);
    if (sent) reported += count;
    return sent;
  };
  const inputs = [], events = [], charged = new Set(), seen = [];
  let previous, rejected = 0, old = 0;
  Object.assign(ctx, { w, me, id, status, inputs, events, charged, seen });
  combat.input = function(stream, tick, seq, cmd) {
    const ok = original.input.call(this, stream, tick, seq, cmd);
    if (stream === me.combat) {
      const row = { tick, seq, ...cmd, lag: w.tick - cmd.renderTick, ok };
      inputs.push(row);
      console.info("PF59B17 INPUT", JSON.stringify(row));
    }
    return ok;
  };
  combat.emit = function(e) {
    if (e.id === id || e.source === id) {
      events.push({ ...e });
      console.info("PF59B17 EVENT", JSON.stringify(e));
    }
    return original.emit.call(this, e);
  };
  me.motion.apply = function(...args) {
    const ok = original.apply.apply(this, args);
    if (!ok && this.controlled) old++;
    if (!ok && !this.controlled && ++rejected <= 5) console.info("PF59B17 MOVE", w.tick, args[3]);
    return ok;
  };
  // 出招和按住在历史落点之后才结算，必须等战斗步完成再读当步状态。
  combat.step = function(tick) {
    original.step.call(this, tick);
    const state = status();
    if (state?.m1?.seq) charged.add(state.m1.seq);
    const f = state?.forced;
    const sample = [f?.active, f?.grab, f?.toss, state?.pursuit?.seq, state?.m1?.seq];
    const key = JSON.stringify(sample);
    if (key !== previous) {
      const row = { tick, sample, hp: state?.hp, burst: state?.burst, pos: [w.x[id], w.y[id], w.z[id]] };
      console.info("PF59B17 STATE", JSON.stringify(row));
      seen.push(row);
      previous = key;
    }
  };
  // 每段单列战斗拒绝及移动拒绝，整房汇总另含入口过期等原因，不重复相加。
  ctx.measure = async (label, run) => {
    const before = rejects(), index = inputs.length, start = w.tick, moves = rejected, stale = old;
    try {
      await run();
    } finally {
      const refused = inputs.slice(index).filter(i => !i.ok);
      console.info("PF59B17 COUNT", JSON.stringify({ label, start, end: w.tick, room: rejects() - before,
        combat: refused.length, move: rejected - moves, controlled: old - stale, reasons: refused.map(i => i.kind) }));
    }
  };
  try {
    if (mode === "keys") {
      // 旁观动作核到实际入队，另用乙的模型采样核跟随。两者不能代替核对具体播片。
      const deliver = combat.deliver, peer = players.get(accounts.B.id);
      const sent = [];
      combat.deliver = function(stream, e) {
        const ok = deliver.call(this, stream, e);
        if (ok && stream === peer.combat && e.id === id && e.source === id)
          sent.push([e.castSeq, e.skill, e.hitIndex & 255]);
        return ok;
      };
      try {
        await keys(ctx);
        console.info("PF59B17 PEER", JSON.stringify(sent));
        for (const e of events.filter(e => e.id === id && e.kind === 4 && e.ok))
          assert.ok(sent.some(([seq, skill]) => seq === e.castSeq && skill === e.skill), "旁观缺少出招 " + e.castSeq);
      } finally {
        combat.deliver = deliver;
      }
    }
    else if (mode === "counter" || mode === "brawl") await ctx.measure(mode, async () => {
      await (await import("./rival_battle.mjs")).verifyBrawl(ctx);
      await wait(500);
    });
    else await ctx.measure(mode, () => rival(ctx));
  } finally {
    monitor.maybeReport = report;
    combat.input = original.input;
    combat.emit = original.emit;
    me.motion.apply = original.apply;
    combat.step = original.step;
  }
}

async function keys({ act, wait, swordAwake, inputs, events, charged, measure, id }) {
  const first = swordAwake ? 267 : 259;
  const branch = (e, seq) => e.source === id && e.id === id && !e.ok && e.claimSeq === 0 && e.castSeq === seq;
  // 短按复现故障时保留失败断言，仍单独核对三种真实蓄重，避免上一段遮住其余复测结果。
  let checkTap;
  await measure("tap", async () => {
    const presses = [], receipts = [];
    assert.equal((await act("B", "track-peer", "tracking")).peer, id);
    await act("A", "step-eye", "eye-step");
    await wait(450);
    for (let n = 0; n < 5; ++n) {
      const sample = await act("A", "combo-j", "combo");
      presses.push(...sample.presses);
      receipts.push(...sample.strikes);
      // 四段收招以后再开始下一组，末组也等到自动蓄重上限过去，防止漏掉迟发。
      await wait(950);
    }
    const peer = await act("B", "stop-peer", "peer-sample");
    // 同帧抬键早于发送位可直接发普通拳剑。只有实际进入按住通道的号才需要匹配松手。
    const down = inputs.filter(r => r.kind === "cast");
    const held = down.filter(r => r.skill === (swordAwake ? 347 : 342));
    const released = new Set(inputs.filter(r => r.kind === "release").map(r => r.castSeq));
    const heavy = events.filter(e => [107, 109, 111].includes(e.hitIndex & 255) && branch(e, e.castSeq));
    console.info("PF59B17 N29", JSON.stringify({ first, presses: presses.length, down: down.length,
      held: held.length, released: held.filter(r => released.has(r.seq)).length, receipts: receipts.length, charged: [...charged], heavy }));
    const accidental = [...charged];
    checkTap = () => {
      assert.ok(peer.frames.n && peer.changes > 0 && !peer.missing);
      assert.equal(presses.length, 20);
      assert.equal(down.length, 20);
      assert.ok(held.length && held.every(r => released.has(r.seq)));
      assert.ok(down.every(r => r.ok && (r.skill === first || held.includes(r))));
      assert.deepEqual(accidental, [], "短按误入蓄力");
      assert.equal(heavy.length, 0);
      assert.deepEqual(receipts.map(e => e.ok && e.skill), presses.map((_, i) => first + i % 4));
      assert.deepEqual(receipts.map(e => e.castSeq), down.map(i => i.seq));
    };
  });
  for (const [key, tag] of [["charge-j", 111], ["charge-up", 109], ["charge-down", 107]]) {
    await measure(key, async () => {
      const { full_seq: seq, receipt } = await act("A", key, "cast", first + 3);
      await wait(1800);
      assert.ok(seq > 0 && seq === receipt.castSeq && charged.has(seq));
      assert.ok(inputs.some(r => r.kind === "release" && r.castSeq === seq && r.ok));
      assert.equal(events.filter(e => branch(e, seq) && (e.hitIndex & 255) === tag).length, 1);
      console.info("PF59B17 HEAVY", key, seq, tag);
    });
  }
  checkTap();
}

// 满级测试号一拳就能打死修士，没法看后续段。只在隔离房把这名修士的气血上限调高，伤害和判定不变。
function harden(npc) {
  // 导演按档案上限核对气血，超出就当成坏数据移除，两处要一起调。
  npc.stats = Object.freeze({ ...npc.stats, maxHp: npc.stats.maxHp * 1e6 });
  npc.current.maxHp = npc.stats.maxHp;
  npc.current.hp = npc.current.maxHp;
}

async function branches({ act, wait, until, load, npc, id, events, measure, place }) {
  const { BRANCH_SIGHT } = await load("src/shared/combat_event.ts");
  harden(npc);
  // 首拳那一帧会卡约三分之一秒，连段会断。先空打一组，只测派生本身。
  await act("A", "branch-left", "branch");
  for (const side of ["left", "right", "up", "down"]) await measure("branch-" + side, async () => {
    await until("修士恢复", () => !npc.hurt && !npc.launched, 6000);
    place([-1.5, 0.1, -1.3]);
    await wait(300);
    const from = events.length;
    await act("A", "drift-on", "drift-on");
    const shown = await act("A", "branch-" + side, "branch");
    const drift = await act("A", "drift-off", "drift");
    const tags = events.slice(from).filter(e => e.kind === 5 && e.id === id && e.source === id && !e.ok).map(e => e.hitIndex & 255);
    const hits = events.slice(from).filter(e => e.kind === 6 && e.id === npc.ref.id);
    console.info("PF59B17 BRANCH", JSON.stringify({ side, tags, hits: hits.map(e => [e.castSeq, e.hitIndex]), seen: shown.strikes.length, drift }));
    // 贴地后拉会改成挑飞，原版如此。
    const want = side === "down" ? ["down", "up"] : [side];
    assert.ok(want.some(b => tags.includes(BRANCH_SIGHT[b])), side + " 没有打出派生");
    assert.ok(hits.length >= 2, side + " 派生没有打中");
    await wait(1500);
  });
}

async function chase({ act, wait, until, npc, id, w, events, seen, measure, place }) {
  harden(npc);
  await measure("chase", async () => {
    place([-1.5, 0.1, -1.3]);
    npc.readyAt = Infinity;
    await act("A", "branch-left", "branch");
    await until("修士恢复", () => !npc.hurt && !npc.launched, 6000);
    await wait(300);
    const from = events.length, at = seen.length;
    await act("A", "drift-on", "drift-on");
    // 让终结段真的把他打飞，再继续点攻去追。
    // 期间不许修士还手，否则会撞成对拼，看不到击飞。终结段打中才放开站位。
    const free = setInterval(() => {
      if (events.slice(-40).some(e => e.tick > w.tick - 30 && e.kind === 6 && e.id === npc.ref.id && (e.skill === 262 || e.skill === 270))) place(undefined);
    }, 20);
    // 打飞前半拍按下的会先起新连段，原版也一样。最多打三套，有一套在击飞后按到即可。
    try {
      for (let n = 0; n < 3 && !seen.slice(at).some(r => r.sample[3]); ++n) {
        await until("修士恢复", () => !npc.hurt && !npc.launched, 6000);
        place([-1.5, 0.1, -1.3]);
        await wait(300);
        await act("A", "combo-chase", "combo");
      }
    } finally { clearInterval(free); }
    const drift = await act("A", "drift-off", "drift");
    const hits = events.slice(from).filter(e => e.kind === 6 && e.id === npc.ref.id);
    const runs = seen.slice(at).filter(r => r.sample[3]);
    const gap = Math.hypot(w.x[id] - w.x[npc.ref.id], w.y[id] - w.y[npc.ref.id], w.z[id] - w.z[npc.ref.id]);
    console.info("PF59B17 CHASE", JSON.stringify({ hits: hits.map(e => [e.castSeq, e.hitIndex, e.tick]), runs: runs.map(r => [r.tick, r.sample[3]]), gap, drift }));
    assert.ok(runs.length > 0, "击飞后没有追身");
    // 对手落定后的受身有片刻打不着，所以只核追到跟前并接上冲刺击、空中连击或落地补踩。
    const next = events.slice(from).find(e => e.kind === 5 && e.id === id && !e.ok && e.tick >= runs[0].tick && [121, 119, 103].includes(e.hitIndex & 255));
    assert.ok(next, "追上后没有接招");
  });
}

// 只取正式单人条件刷出的修士。等待阶段不改时钟、掉血、命中或保护判定。
async function rival(ctx) {
  const { w, room, id, load, until, wait, meleeCase: mode } = ctx;
  const { RivalDirector } = await load("src/server/ai/rival.ts");
  const raid = room.session.raid, find = RivalDirector.prototype.find;
  let npc;
  try {
    RivalDirector.prototype.find = function(ref) {
      const r = find.call(this, ref);
      if (this.w === w && r) npc ??= r;
      return r;
    };
    await until("等待同图修士", () => {
      if (!npc) w.kind.findIndex((_, i) => i >= 40 && w.scene[i] === w.scene[id] &&
        raid.model({ id: i, incarnation: w.incarnation[i] })?.kind === "rival");
      return npc;
    }, 16000);
  } finally {
    RivalDirector.prototype.find = find;
  }
  const other = npc.ref.id, step = w.step;
  const own = () => ({ id, incarnation: w.incarnation[id] });
  // 修士的站位只固定到开招，抡转、击飞、受身期间不覆盖真实轨道。
  let offset = [-1.5, 0.1, -1.3];
  w.step = function(t) {
    // 看派生和追身时修士只挨打，不还手、不格挡、不用罡气挣脱，否则会弹开连段。
    if (mode === "branch" || mode === "chase") {
      npc.readyAt = npc.guardRest = Infinity;
      npc.guardUntil = npc.burst = 0;
    }
    step.call(w, t);
    if (offset && w.incarnation[other] === npc.ref.incarnation && !npc.captive && !npc.holding && !npc.hurt) {
      w.x[other] = w.x[id] + offset[0];
      w.y[other] = w.y[id] + offset[1];
      w.z[other] = w.z[id] + offset[2];
    }
  };
  try {
    npc.readyAt = w.tick + 200;
    await wait(800);
    console.info("PF59B17 RIVAL", JSON.stringify({ id: other, hp: npc.current.hp, lv: npc.stats.level,
      pos: [w.x[id], w.y[id], w.z[id]], floor: raid.damage.scene.floorAt(w.x[id], w.z[id], w.y[id]) }));
    Object.assign(ctx, { npc, own, place: value => { offset = value; } });
    if (mode === "grab") await escape(ctx);
    if (mode === "toss") await toss(ctx);
    if (mode === "impact") await impact(ctx);
    if (mode === "rush") await rush(ctx);
    if (mode === "branch") await branches(ctx);
    if (mode === "chase") await chase(ctx);
  } finally {
    w.step = step;
  }
}

// 以与原修士相同的慢起手安排一次反擒。看到本人受控下行才发按键，不靠服务端读到的起步号抢按。
async function escape({ w, npc, own, act, command, rows, status, inputs, wait, until }) {
  const probes = rows.length;
  for (const paid of [false, true]) {
    const hp = status().hp, offset = rows.length, i = inputs.length;
    npc.target = own();
    npc.attack.start(npc, w.tick, 0.34, 1, false);
    npc.attack.grasp = true;
    const active = await until("擒拿本人受控", () => rows.slice(offset).find(r =>
      r.client === "A" && r.event === "forced" && r.controlled && r.active), 2000);
    const burst = status().burst;
    assert.equal(status().forced?.grab, 0);
    if (paid) {
      await act("A", "guard-down", "focus-key");
      await act("A", "guard-up", "focus-key");
    } else {
      // 普通出招探针会等受控结束。复用对拼的单次 J，未显示对拼时它不会追加按键。
      for (let n = 0; n < 4; ++n) {
        command("A", "brawl-j");
        await wait(90);
      }
    }
    const end = await until("反擒结束", () => rows.slice(offset).find(r =>
      r.client === "A" && r.event === "forced" && r.start === active.start && !r.active), 1800);
    const accepted = inputs.slice(i).filter(r => r.ok && r.kind === "cast" && r.skill === (paid ? 279 : 259));
    console.info("PF59B17 ESCAPE", JSON.stringify({ paid, accepted: accepted.length, start: active.start, end,
      hp, now: status().hp, burst, left: status().burst }));
    assert.equal(accepted.length, paid ? 1 : 4);
    assert.ok(!end.controlled && !npc.holding && end.step < active.start + 13 && status().hp === hp);
    assert.ok(paid ? status().burst < burst - 0.8 : status().burst >= burst);
    npc.readyAt = w.tick + 200;
    await wait(1250);
  }
  // 对拼探针持有本轮视图，等四个单按观察结束再断线，否则会读到已经释放的木偶层。
  await until("单按观察结束", () => rows.slice(probes).filter(r => r.client === "A" && r.event === "brawl" &&
    r.count === 1 && !r.shown).length === 4, 6500);
}

// 涩谷起点正南约十四米是实墙。只固定起手站位与本次不接追踏的随机分支，两次重拳各由正式扫掠认定撞击。
async function impact({ w, npc, own, id, me, place, room, rows, wait, until, act, status }) {
  const force = me.motion.skill.forced, scene = room.session.raid.damage.scene;
  const pos = () => [w.x[id], w.y[id], w.z[id]];
  const advance = npc.attack.tick;
  try {
    for (const floor of [false, true]) {
      const start = rows.length, hp = status().hp, seq = scene.lastSeq, from = pos();
      const slope = (w.y[id] - 1.6) / 14;
      place(floor ? [0.15, 1.7, 0] : [0, 0.1 + 1.55 * slope, -1.55]);
      await wait(200);
      npc.target = own();
      npc.attack.tick = function(r, p, t, a, b, action, read, rng, sup) {
        return advance.call(this, r, p, t, a, b, action, read, this.active ? () => 0.99 : rng, sup);
      };
      npc.attack.start(npc, w.tick, 0.1, 1, false, true);
      const strike = npc.strikeAt;
      await until("修士重击", () => w.tick >= strike && force.blown, 1800);
      place(undefined);
      const ownForce = r => r.client === "A" && r.event === "forced" && r.start === strike;
      await until("本人击飞", () => rows.slice(start).some(r => ownForce(r) && r.active && r.controlled), 1000);
      await act("A", "step-eye", "eye-step");
      const end = await until("解除受控", () => rows.slice(start).find(r => ownForce(r) && !r.active), 2500);
      npc.readyAt = w.tick + 200;
      const err = Math.hypot(...end.pos.map((x, i) => x - end.goal[i]));
      const blasts = scene.snapshot().blasts.filter(b => b.seq > seq);
      const rising = force.rising(w.tick);
      await act("A", "step-eye", "eye-step");
      await wait(550);
      const resumed = pos(), moved = Math.hypot(resumed[0] - end.goal[0], resumed[2] - end.goal[2]);
      console.info("PF59B17 IMPACT", JSON.stringify({ floor, from, strike, hp, now: status().hp,
        blasts, rising, end, err, resumed, moved }));
      assert.ok(!end.controlled && err < 0.02 && moved > 0.1 && hp > status().hp);
      assert.ok(blasts.length && (floor ? rising : blasts.some(b => b.radius100 >= 180 && b.radius100 <= 246)));
      await wait(500);
    }
  } finally {
    npc.attack.tick = advance;
  }
}

// 现有探针只在蓄重末尾按后退。先按御占用按住槽，再在后退帧单独点攻，必须收到真实后拉起手和完整投技三段。
async function toss({ w, npc, status, rows, until, act, wait, command, inputs, seen, place }) {
  const offset = rows.length;
  // 御中按攻本身也能打出首拳，先让对手在选敌范围外，避免这一下提前击杀投技目标。
  place([0, 0.1, 45]);
  await act("A", "guard-down", "focus-key");
  await until("护体生效", () => status()?.focus === "guard", 1000);
  command("A", "charge-down");
  await until("按住阶段", () => rows.slice(offset).some(r => r.event === "key-state" && r.down), 1000);
  await wait(350);
  await act("A", "guard-up", "focus-key");
  await wait(750);
  place([-1.5, 0.1, -1.3]);
  await wait(640);
  const hp = npc.current.hp, before = inputs.length;
  npc.guardUntil = w.tick + 20;
  command("A", "jab");
  await wait(310);
  place(undefined);
  await wait(1450);
  const phases = seen.map(r => r.sample[2]).filter(Number.isInteger);
  const end = rows.slice(offset).find(r => r.event === "forced" && !r.active);
  console.info("PF59B17 TOSS", JSON.stringify({ phases, hp, left: npc.current.hp, end, immune: npc.ungrab }));
  assert.ok(inputs.slice(before).some(i => i.ok && i.kind === "cast" && [281, 344].includes(i.skill)));
  assert.deepEqual(phases, [0, 1, 2]);
  assert.ok(end && !end.controlled && !npc.captive && npc.current.hp < hp);
}

// 首击冲近和击飞后追身分开取证，不能把冲刺击的动作号当作已获得二次追击资格。
async function rush({ w, npc, place, id, inputs, events, act, wait }) {
  const target = npc.ref.id, start = [w.x[id], w.y[id], w.z[id]];
  const point = [start[0] - 15, start[1] + 0.1, start[2] - 13];
  place(undefined);
  // 锁在世界坐标，防止跟随本人移动而使双方间距永远不变。放行伤害、击退和死亡后的实际位置。
  const step = w.step;
  w.step = function(tick) {
    step.call(this, tick);
    if (npc.current.hp > 0 && !npc.hurt && w.incarnation[target] === npc.ref.incarnation)
      [w.x[target], w.y[target], w.z[target]] = point;
  };
  try {
    await wait(750);
    const result = await act("A", "jab", "cast");
    await wait(850);
    const end = [w.x[id], w.y[id], w.z[id]], seq = result.receipt.castSeq;
    const gap = Math.hypot(...point.map((v, i) => v - end[i]));
    const dash = events.some(e => e.castSeq === seq && e.id === id && e.source === id && (e.hitIndex & 255) === 121);
    const hit = events.some(e => e.castSeq === seq && e.id === target && e.kind === 6 && e.amount > 0);
    console.info("PF59B17 RUSH", JSON.stringify({ start, point, end, gap, seq, dash, hit }));
    assert.ok(inputs.some(r => r.seq === seq && r.ok) && dash && gap < 4 && hit);
  } finally {
    w.step = step;
  }
}
