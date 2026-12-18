import assert from "node:assert/strict";

// 只固定本机双端和协助席的位置。首领激活、出招命中、击杀归属、阵位与遗藏全部沿用正式同房逻辑。
export async function verifyLairs({ room, load, until, act, accounts, wait, recover, helpers }) {
  const { skillCode } = await load("src/shared/cast_input.ts");
  const { SceneId } = await load("src/shared/scene.ts");
  const { createTokyoRaid } = await load("src/server/raid/tokyo_encounter.ts");
  const { tokyoMap } = await load("src/server/maps/tokyo_package.ts");
  const { world: w, combat, raid, players } = room.session;
  const names = { tk_bull: "镇寺牛魔", tk_warden: "霓虹机卫" };
  const clients = ["A", "B"];
  const seat = c => players.get(accounts[c].id);
  const state = c => seat(c).combat && raid.status(seat(c).combat.seat);
  const drops = c => raid.visibleDrops(seat(c).sessionId, seat(c).recoveryId);
  const party = await helpers(), seq = party.map(p => p.lastReceivedInputSeq);
  const skill = skillCode({ kind: "hero", id: "yujian", form: "base", slot: 3 });
  const modes = [], step = w.step;
  const place = (p, x, y, z, sync) => {
    const id = p.entityId;
    if (p.connected && p.ready && w.scene[id] === SceneId.TOKYO_TOWER) {
      [w.x[id], w.y[id], w.z[id]] = [x, y, z];
      if (sync) { p.motion?.restored({ x, y, z }); p.correctionPending = true; }
    }
  };
  const inspect = async (client, verify) => {
    for (let n = 0; n < 14; ++n) {
      await wait(210);
      const v = await act(client, "inspect-tokyo-raid", "tokyo-raid");
      if (v.round === seat(client).recoveryId && verify(v)) return v;
    }
    assert.fail(client + " 未显示本轮首领或镇守阵");
  };
  try {
    // 辅助席只有 SDK 没有键盘控制器，给它们固定空战姿态。真人席必须用原始状态。
    for (const { motion } of party) {
      assert(motion && !Object.hasOwn(motion, "lastAppliedMode"));
      Object.defineProperty(motion, "lastAppliedMode", { configurable: true, get: () => 4 });
      modes.push(motion);
    }
    const sites = createTokyoRaid(tokyoMap()).lairs;
    assert.equal(sites.length, 2);
    for (const site of sites) {
      const { x, y, z } = site.pos, title = names[site.id];
      const before = new Set(clients.flatMap(c => drops(c).map(e => e.id)));
      const boss = () => state("A")?.lair;
      let first = -1, attacks = 0;
      w.step = function(tick) {
        const ref = boss(), live = ref?.kind === site.id;
        if (first >= 0 && live) for (const [i, p] of party.entries()) {
          if ((w.tick - first - i) % 60 || !p.combat || !p.ready) continue;
          seq[i] = Math.max(seq[i], p.lastReceivedInputSeq) + 1;
          if (combat.input(p.combat, tick, seq[i], { kind: "cast", skill, dx: 1, dy: 0, dz: 0,
            renderTick: w.tick })) attacks++;
        }
        step.call(w, tick);
        // 在场的真人席避开落点，防止自动拾取使两端比对时条数变化。
        for (const [i, c] of clients.entries()) place(seat(c), x + 2 * i, y + 36, z, true);
        for (const p of party) {
          if (live) place(p, w.x[ref.id], w.y[ref.id] + 0.1, w.z[ref.id], false);
          else place(p, x, y + 0.1, z, false);
        }
      };
      await wait(250);
      for (const c of clients) await act(c, "step-eye", "eye-step");
      await until("同图首领 " + title, () => clients.every(c => state(c)?.lair?.kind === site.id), 9000);
      const ref = boss();
      const shown = v => v.caption.includes(title + " Lv." + ref.level) && v.caption.includes("%");
      for (const c of clients) await inspect(c, shown);
      if (site === sites[0]) {
        await recover();
        await inspect("A", shown);
        assert.equal(boss().incarnation, ref.incarnation);
      }
      console.info("PF59C2 进场", title, ref.id, ref.hp);
      const open = c => state(c)?.gates?.find(g => g.kind === "boss" && !prior.has(g.id));
      const prior = new Set(state("A").gates.filter(g => g.kind === "boss").map(g => g.id));
      first = w.tick;
      await until("击败 " + title, () => raid.deathOf(ref) && clients.every(open), 66000);
      assert(attacks > 0 && raid.deathOf(ref).victim.kind === "mob");
      const gate = open("A").id;
      assert.equal(open("B").id, gate);
      // 剑海可能同时击败附近小怪，公共掉落不能混入私有遗藏。用同图第三席剔除公物，
      // 不可用甲乙互相作差，否则会掩盖两人错误共享的遗藏。
      const fresh = c => {
        const witness = party[0];
        assert(witness.combat && witness.ready && w.scene[witness.entityId] === SceneId.TOKYO_TOWER);
        const publicIds = new Set(raid.visibleDrops(witness.sessionId, witness.recoveryId).map(d => d.id));
        return drops(c).filter(e => !before.has(e.id) && !publicIds.has(e.id));
      };
      await until("两席私有遗藏", () => clients.every(c => fresh(c).length), 6000);
      const loot = clients.map(fresh);
      for (const list of loot) {
        assert.equal(list.flatMap(e => e.items).length, 5);
        assert.equal(list.flatMap(e => e.extras ?? []).reduce((n, e) => n + (e.kind === "shard" ? e.n : 0), 0), 40);
      }
      assert(!loot[0].some(a => loot[1].some(b => a.id === b.id)));
      for (const c of clients) await inspect(c, v => !v.caption.includes(title) && v.gates.includes("gate:" + gate));
      console.info("PF59C2 双端通过", title, { gate, attacks, loot: loot.map(l => l.length) });
    }
  } finally {
    w.step = step;
    for (const motion of modes) delete motion.lastAppliedMode;
  }
}

// 烛阴整场。只缩短活动等待并摆放测试席，登场、三阶段、断塔、击败、复原与遗藏全部沿用正式同房逻辑。
// 两台客户端各自用真实按键打出正伤取得资格，辅助席负责输出。
export async function verifyDragon({ room, load, until, act, accounts, wait, recover, helpers }) {
  const { ZhuyinRoom } = await load("src/server/ai/zhuyin_boss.ts");
  const { skillCode } = await load("src/shared/cast_input.ts");
  const { SceneId } = await load("src/shared/scene.ts");
  const { EventKind } = await load("src/shared/sync_frame.ts");
  const { createTokyoRaid } = await load("src/server/raid/tokyo_encounter.ts");
  const { tokyoMap } = await load("src/server/maps/tokyo_package.ts");
  const { world: w, combat, raid, players } = room.session;
  const boss = raid.zhuyin, clients = ["A", "B"], seat = c => players.get(accounts[c].id);
  assert(boss, "正式东京房没有装配烛阴");
  const status = p => p.combat && raid.status(p.combat.seat), snap = () => boss.snapshot();
  const drops = c => { try { return raid.visibleDrops(seat(c).sessionId, seat(c).recoveryId); } catch { return []; } };
  const tower = raid.tokyoDamage.scene.tower, { foot } = tower, field = raid.tokyoDamage.scene;
  const { bounds } = createTokyoRaid(tokyoMap()).surface;
  const party = await helpers(), seq = party.map(p => p.lastReceivedInputSeq);
  const rotation = [3, 0, 2, 0, 0, 0].map(slot => skillCode({ kind: "hero", id: "yujian", form: "base", slot }));
  const step = w.step, advance = ZhuyinRoom.prototype.step, emit = combat.emit, pick = raid.pick, modes = [];
  const deaths = [];
  const phases = new Set(), spots = new Map(), hurt = { A: 0, B: 0 }, picked = { A: new Set(), B: new Set() };
  let first = -1, attacks = 0, renewed = 0, castOk = 0, castNo = 0, cutSeen = false, quiet = false, near, saved;
  const put = (p, x, y, z, sync) => {
    const id = p.entityId;
    if (p.connected && p.ready && w.scene[id] === SceneId.TOKYO_TOWER) {
      [w.x[id], w.y[id], w.z[id]] = [x, y, z];
      if (sync) { p.motion?.restored({ x, y, z }); p.correctionPending = true; }
    }
  };
  const hold = v => ({ x: Math.min(bounds.maxX - 2, Math.max(bounds.minX + 16, v.x)), y: v.y, z: Math.min(bounds.maxZ - 2, Math.max(bounds.minZ + 2, v.z)) });
  const inspect = async (c, verify, label) => {
    let v;
    for (let n = 0; n < 16; ++n) {
      v = await act(c, "inspect-zhuyin", "zhuyin");
      if (v.round === seat(c).recoveryId && verify(v)) return v;
      await wait(200);
    }
    assert.fail(`${c} ${label} ${JSON.stringify(v)}`);
  };
  try {
    // 辅助席没有真实移动样本，固定按空战算。阵亡再起会换移动对象，要重新设上，否则之后的出招全被拒。
    const hover = () => {
      for (const { motion } of party) if (motion && !modes.includes(motion)) {
        Object.defineProperty(motion, "lastAppliedMode", { configurable: true, get: () => 4 });
        modes.push(motion);
        renewed++;
      }
    };
    hover();
    // 活动时钟仍由导演推进，只把空场和预告的截止点提前。
    ZhuyinRoom.prototype.step = function(...args) {
      if (this.w === w && (this.clock.phase === "IDLE" || this.clock.phase === "WARN") && !snap().dragon && first < 0)
        this.clock.deadline = Math.min(this.clock.deadline, w.tick + (this.clock.phase === "WARN" ? 40 : 1));
      return advance.apply(this, args);
    };
    const helpersIds = () => party.some(p => p.entityId === undefined) ? [] : party.map(p => p.entityId);
    combat.emit = function(e) {
      if (e.kind === EventKind.CAST && helpersIds().includes(e.id)) e.ok ? castOk++ : castNo++;
      if (e.kind === EventKind.DAMAGE && e.amount > 0 && e.id === boss.active()?.target.id)
        for (const c of clients) if (e.source === seat(c).entityId) hurt[c] += e.amount;
      return emit.call(this, e);
    };
    raid.pick = function(session, round, input) {
      const result = pick.call(raid, session, round, input);
      for (const c of clients) if (seat(c).sessionId === session && result.count > 0) picked[c].add(input.dropId);
      return result;
    };
    w.step = function(tick) {
      hover();
      const live = boss.active(), target = live && !live.death && boss.targets(foot, Infinity)[0];
      if (live) phases.add(live.phase);
      if (tower.at(field.lastTick).cut) cutSeen = true;
      if (target && !quiet && snap().timeline.director === "FIGHT") {
        if (first < 0) first = w.tick;
        for (const [i, p] of party.entries()) {
          if ((w.tick - first - i) % 8 || !p.combat || !p.ready || !(status(p)?.hp > 0)) continue;
          seq[i] = Math.max(seq[i], p.lastReceivedInputSeq) + 1;
          if (combat.input(p.combat, tick, seq[i], { kind: "cast", skill: rotation[Math.floor((w.tick - first) / 8) % rotation.length],
            dx: 1, dy: 0, dz: 0, renderTick: w.tick })) attacks++;
        }
      }
      step.call(w, tick);
      const aim = target && hold(target.aim);
      for (const [i, c] of clients.entries()) {
        const spot = spots.get(c);
        if (spot === null) continue;
        if (spot) put(seat(c), spot.x, spot.y, spot.z, true);
        else if (near === c && aim) put(seat(c), aim.x - 3, aim.y - 0.95, aim.z, true);
        else put(seat(c), hold({ x: foot.x - 170 }).x - 4 * i, foot.y + 120, foot.z + 120, true);
      }
      for (const p of party) {
        if (aim) put(p, aim.x - 4, aim.y - 0.95, aim.z, false);
        else put(p, foot.x - 60, foot.y + 70, foot.z, false);
      }
    };
    await wait(250);
    for (const c of clients) await act(c, "step-eye", "eye-step");
    await until("烛阴开战", () => snap().timeline.director === "FIGHT", 40000);
    const ref = { ...boss.active().target }, full = snap().dragon.maxHp;
    console.info("PF59C4 开战", ref, full, party.length);
    for (const c of clients) {
      const v = await inspect(c, v => v.visible && v.hp > 0, "没有画出龙");
      const d = snap().dragon.position;
      console.info("PF59C4 画面", c, v.phase, Math.round(Math.hypot(v.at[0] - d.x, v.at[1] - d.y, v.at[2] - d.z)));
    }
    await recover();
    await inspect("A", v => v.visible, "重连后没有接回同一条龙");
    assert.equal(boss.active().target.incarnation, ref.incarnation);
    await until("打入三阶段", () => snap().dragon?.phase >= 2 && cutSeen || raid.deathOf(ref), 200000);
    assert(!raid.deathOf(ref), "没来得及核对断塔画面就已击败");
    for (const c of clients) await inspect(c, v => v.cut, "没有画出断塔");
    // 真人出手期间辅助席停火，免得还没轮到真人龙就倒了。
    quiet = true;
    near = undefined;
    // 击飞途中阵亡再起：只压低气血等龙自己打倒，不伪造死亡。再起后必须能起跳、能出手。
    {
      const c = "B", body = () => raid.status(seat(c).combat.seat);
      near = c;
      let fell = false;
      for (let n = 0; n < 1200 && !fell && !raid.deathOf(ref); ++n) {
        const s = body();
        if (s?.hp > 0 && s.hp < 100) deaths.push(Math.round(s.hp));
        fell = !!s && s.hp <= 0;
        await wait(50);
      }
      near = undefined;
      if (fell) {
        spots.delete(c);
        await until("再起", () => body()?.hp > 0, 12000);
        const x = foot.x - 126, z = foot.z + 60;
        spots.set(c, { x, y: field.floorAt(x, z) + 0.1, z });
        await wait(900);
        spots.set(c, null);
        let ok = false;
        for (let n = 0; n < 8 && !ok; ++n) {
          await until("再起后可动", () => !body()?.forced?.active, 6000).catch(() => {});
          const r = await act(c, "lift", "lift-input");
          ok = r.allowed && await until("再起后空战", () => [4, 5].includes(seat(c).motion.lastAppliedMode), 2500).then(() => true, () => false);
        }
        spots.delete(c);
        assert(ok, "阵亡再起后不能行动");
        console.info("PF59C4 再起后可行动", c);
      } else console.info("PF59C4 再起未触发");
    }
    for (const c of clients) {
      near = c;
      // 出招要在空战里。先用真实按键离地，等房间确认后再打。
      // 辅助席停火后龙只盯着真人，常被打飞或打倒。每次等他活着且能动了再出手。
      for (let n = 0; n < 40 && !hurt[c] && !raid.deathOf(ref); ++n) {
        await until("真人可动 " + c, () => status(seat(c))?.hp > 0 && !status(seat(c)).forced?.active && !seat(c).motion.controlled, 9000).catch(() => {});
        const modes = [seat(c).motion.lastAppliedMode];
        if (![4, 5].includes(modes[0])) {
          const x = foot.x - 120 - 6 * clients.indexOf(c), z = foot.z + 60;
          spots.set(c, { x, y: field.floorAt(x, z) + 0.1, z });
          await wait(600);
          spots.set(c, null);
          await wait(900);
          await act(c, "lift", "lift-input");
          await until("房间确认空战 " + c, () => [4, 5].includes(seat(c).motion.lastAppliedMode), 4000).catch(() => {});
          modes.push(seat(c).motion.lastAppliedMode);
          spots.delete(c);
          await wait(350);
          modes.push(seat(c).motion.lastAppliedMode);
        }
        // 单次起手可能正好撞上受击被拒，只看有没有真的打中。
        console.info("PF59C4 出手前", c, modes, status(seat(c)).hp, status(seat(c)).forced);
        await act(c, "jab", "cast").catch(e => { if (e.code !== "ERR_ASSERTION") throw e; });
      }
      near = undefined;
      console.info("PF59C4 真人出手", c, hurt[c], status(seat(c)).hp);
      assert(hurt[c] > 0, c + " 没有用真实按键打中龙");
    }
    quiet = false;
    // 打不死时要能看出是龙脱战回去了，还是辅助席没在输出。
    const watch = setInterval(() => console.info("PF59C4 进度", snap().timeline.director, snap().dragon?.state, snap().dragon?.hp, { attacks, castOk, castNo, renewed, at: snap().dragon?.position },
      party.filter(p => status(p)?.hp > 0).length, boss.active()?.target.incarnation === ref.incarnation), 5000);
    try { await until("击败烛阴", () => raid.deathOf(ref), 200000); } finally { clearInterval(watch); }
    assert.deepEqual([...phases].sort(), [0, 1, 2]);
    const before = new Set(clients.flatMap(c => drops(c).map(d => d.id))), generation = field.generation;
    await until("复原", () => field.generation > generation && !tower.at(field.lastTick).cut, 40000);
    const fresh = c => {
      const shared = new Set(raid.visibleDrops(party[0].sessionId, party[0].recoveryId).map(d => d.id));
      return drops(c).filter(d => !before.has(d.id) && !shared.has(d.id));
    };
    await until("两席私有遗藏", () => clients.every(c => fresh(c).length), 20000);
    const loot = clients.map(fresh);
    for (const list of loot) assert.equal(list.flatMap(e => e.items).length, 21);
    assert(!loot[0].some(a => loot[1].some(b => a.id === b.id)), "遗藏串号");
    // 遗藏只下发给附近的本人，落点随机，先走到自己那份三十米外再看。
    for (const [i, c] of clients.entries()) {
      const [x, y, z] = loot[i].find(e => e.items.length).position;
      spots.set(c, { x, y: y + 30, z });
    }
    await wait(1500);
    for (const c of clients) await inspect(c, v => !v.cut && v.drops > 0, "没有画出复原的塔或本人遗藏");
    for (const [i, c] of clients.entries()) {
      const goal = loot[i].find(e => e.items.length);
      // 放到上方后松手，双方自然落地，再走一步由客户端自己拾取。
      spots.set(c, { x: goal.position[0], y: goal.position[1] + 1, z: goal.position[2] });
      await wait(700);
      spots.set(c, null);
      await wait(900);
      await act(c, "step-eye", "eye-step");
      await until("客户端领取本人遗藏 " + c, () => loot[i].some(e => picked[c].has(e.id)), 12000);
      assert(!loot[1 - i].some(e => picked[c].has(e.id)), "领到了别人的遗藏");
      spots.delete(c);
      console.info("PF59C4 领取", c, picked[c].size);
    }
    // 断线重进和继续推进都不能再多出一份。
    const left = fresh("B").map(e => e.id).sort();
    saved = await recover();
    await wait(1500);
    assert.deepEqual(fresh("B").map(e => e.id).sort(), left);
    assert(fresh("A").every(e => loot[0].some(x => x.id === e.id)), "重连后又发了一份");
    console.info("PF59C4 PASS", { attacks, hurt, phases: [...phases], loot: loot.map(l => l.length) });
    return saved;
  } finally {
    w.step = step;
    combat.emit = emit;
    raid.pick = pick;
    ZhuyinRoom.prototype.step = advance;
    for (const motion of modes) delete motion.lastAppliedMode;
  }
}
