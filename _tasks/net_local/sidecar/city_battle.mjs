import assert from "node:assert/strict";

// 隔离房只提前活动、缩短赶路。两席均靠主场景按键参战，保留原血量、转阶锁血、助战和奖励账本。
export async function verifyGiant({ room, load, act, accounts, wait, until }) {
  const { CityBossEvent } = await load("src/server/ai/event.ts");
  const { CrystalBoss } = await load("src/server/ai/boss.ts");
  const { RoomMotion } = await load("src/server/movement.ts");
  const { CRYSTAL_LOOT, RESTORE, restoreTicks } = await load("src/server/raid/boss_loot_rules.ts");
  const { realmOf } = await load("src/server/account/schema.ts");
  const { PROGRESSION } = await load("src/server/account/progression.ts");
  const { world: w, raid, players } = room.session;
  const event = CityBossEvent.current(w), clients = ["A", "B"];
  const seat = c => players.get(accounts[c].id);
  const drops = c => raid.visibleDrops(seat(c).sessionId, seat(c).recoveryId);
  const both = f => Promise.all(clients.map(f));
  const stats = clients.map(() => ({ moves: 0, rejected: 0, damage: 0, hits: 0, picked: [], denied: [] }));
  const random = event.clock.random, pick = raid.pick, clean = [];
  const place = async (c, at) => {
    // 先等旧落点的最后一批真实移动收完，再恢复测试站位，避免在途采样撞上新落点。
    await act(c, "giant-pause", "giant-pause");
    await wait(260);
    if (typeof at === "function") at = at();
    const p = seat(c), { entityId: id, incarnation, motion } = p;
    assert(p.ready && p.combat && w.scene[id] === CRYSTAL_LOOT.scene);
    // restored 只清除旧位移预算。借用正式入场校验设置落点，保留原移动对象、蓝量、模式和战斗绑定。
    assert(RoomMotion.enter(w, id, incarnation, { ...motion.binding, spawn: at }));
    motion.restored(at);
    w.history.invalidate(id);
    p.correctionPending = true;
    const reply = await act(c, "giant-place/" + JSON.stringify({ ...at, tick: w.tick, round: p.recoveryId }), "giant-place");
    assert.equal(reply.round, p.recoveryId);
    if (process.env.PF42D_MELEE && place.boss) {
      const near = n => Math.round(n * 10) / 10;
      console.info("PF42D PARTS", c, w.tick, JSON.stringify(Object.fromEntries(Object.entries(reply.parts).map(([name, v]) => {
        const part = place.boss.part(name), s = part && place.boss.sphere(part);
        return [name, [v.map(near), s && [s.center.x, s.center.y, s.center.z, s.r].map(near)]];
      }))));
    }
    if (reply.melee === event.active?.target.id && event.director === "FIGHT") {
      const id = reply.melee;
      console.info("PF42D AIM", c, id, w.tick, [w.x[id], w.y[id], w.z[id]], reply.gap);
    }
  };
  const inspect = async (c, test) => {
    let view;
    for (let n = 0; n < 15; n++) {
      view = await act(c, "inspect-giant", "giant");
      if (view.round === seat(c).recoveryId && test(view)) return view;
      await wait(200);
    }
    assert.fail(c + " 巨像画面未同步 " + JSON.stringify(view));
  };
  try {
    // 按会话层口径单独计主动移动，重复拾取的业务拒绝不能算成移动拒绝。
    for (const [i, c] of clients.entries()) {
      const { motion } = seat(c), apply = motion.apply;
      motion.apply = function(...args) {
        const ok = apply.apply(this, args);
        if (!this.controlled) {
          stats[i].moves++;
          if (!ok && ++stats[i].rejected <= (process.env.PF42D_MELEE ? 60 : 5)) {
            const [, id, , m] = args;
            console.info("PF42D REJECT", c, w.tick, [w.x[id], w.y[id], w.z[id]], m.mode, [m.x, m.y, m.z], JSON.stringify(motion.skill.leaps));
          }
        }
        return ok;
      };
      clean.push(() => { motion.apply = apply; });
    }
    raid.pick = function(session, round, input) {
      const i = clients.findIndex(c => seat(c).sessionId === session && seat(c).recoveryId === round);
      try {
        const result = pick.call(this, session, round, input);
        if (i >= 0 && result.count > 0) stats[i].picked.push(input.dropId);
        return result;
      } catch (error) {
        if (i >= 0) stats[i].denied.push([input.dropId, error.code]);
        throw error;
      }
    };
    await both(c => act(c, "drift-on", "drift-on"));
    await both(c => act(c, "lift", "lift-input"));
    await until("双席空战", () => clients.every(c => [4, 5].includes(seat(c).motion.lastAppliedMode)), 6000);
    await wait(800);
    await both((c, i) => place(c, { x: i * 6, y: 45, z: 0 }));
    if (event.clock.phase === "IDLE") {
      event.clock.random = () => 0.1;
      event.clock.deadline = w.tick + 1;
      await until("巨像预告", () => event.clock.phase === "WARN", 3000);
      event.clock.random = random;
    }
    if (event.clock.phase === "WARN") event.clock.deadline = w.tick + 2;
    await until("巨像正式开战", () => event.director === "FIGHT", 16000);
    const life = event.active, ref = life.target, generation = raid.damage.generation;
    const boss = CrystalBoss.open(w, { mapVersion: life.ticket.mapVersion }).active();
    assert.equal(boss.current, life.current);
    const hit = boss.hit;
    // 按同代部位原件与真实出招人取证，排除助战、界钉和同帧多球未使本体丢血的命中。
    boss.hit = function(contact) {
      const result = hit.call(this, contact);
      if (result?.hpLost > 0) {
        const i = clients.findIndex(c => contact.source === seat(c).combat.seat);
        if (i >= 0) {
          stats[i].damage += result.hpLost;
          stats[i].hits++;
          console.info("PF42D HIT", clients[i], contact.part.name, contact.skill, contact.castSeq, result.hpLost, result.hpAfter);
        }
      }
      return result;
    };
    clean.push(() => { delete boss.hit; });
    const shown = (c, phase) => inspect(c, v => v.birth === ref.incarnation && v.visible && v.phase === phase && v.hp > 0);
    console.info("PF42D FIGHT", ref, life.current.maxHp, generation);
    // PF42D_MELEE=1 时先贴身、再从远处各打几轮普攻，核对追向部位的走位不被拒。
    if (process.env.PF42D_MELEE) {
      place.boss = boss;
      for (const far of [0, 12, 24, 0, 12, 24]) {
        await until("可出手", () => boss.part("body") && boss.state !== "ult" && !clients.some(c => seat(c).motion.controlled), 20000);
        await both((c, i) => place(c, () => {
          const at = boss.sphere(boss.part("body")).center;
          return { x: at.x + i * 2, y: at.y - 1, z: at.z + boss.sphere(boss.part("body")).r + 1.5 + far };
        }));
        const before = stats.map(s => ({ ...s }));
        await both(c => act(c, "combo-j", "combo"));
        await wait(900);
        console.info("PF42D MELEE", far, JSON.stringify(stats.map((s, i) => ({ hits: s.hits - before[i].hits,
          moves: s.moves - before[i].moves, rejected: s.rejected - before[i].rejected }))));
      }
      await both((c, i) => place(c, { x: w.x[ref.id] + 95 + 6 * i, y: w.y[ref.id] + 105, z: w.z[ref.id] }));
    }
    const end = performance.now() + 260000;
    const ready = { quake: 0, heat: 0, breath: 0 };
    for (const phase of [0, 1, 2]) {
      assert.equal(boss.phase, phase);
      await both(c => shown(c, phase));
      await until("转阶结束", () => boss.part("body"), 5500);
      // 界钉爆发覆盖半径 230 米，退到场内安全带。导演仍自行召钉、引爆和收招。
      if (boss.state === "ult") {
        await both((c, i) => place(c, { x: w.x[ref.id] + 260 + 5 * i, y: 100, z: w.z[ref.id] }));
        await until("晶渊崩界结束", () => boss.state !== "ult", 20000);
      }
      while (boss.phase === phase && !life.death) {
        assert(performance.now() < end, "巨像战斗超时");
        const key = Object.keys(ready).find(k => ready[k] <= w.tick);
        if (!key || clients.some(c => seat(c).motion.controlled)) { await wait(120); continue; }
        // 普攻会追向附近其他目标。站在当步躯干球前，用不会主动追身的真实 E、Q、R 在冷却间轮换。
        await both((c, i) => place(c, () => {
          const part = boss.part("body"), at = part && boss.sphere(part)?.center;
          return at ? { x: at.x + i * 0.4, y: at.y - 1.6, z: at.z + 3 } :
            { x: w.x[ref.id], y: w.y[ref.id] + 45, z: w.z[ref.id] };
        }));
        if (life.death || boss.phase !== phase) break;
        const hp = clients.map(c => raid.status(seat(c).combat.seat)?.hp);
        console.info("PF42D TURN", w.tick, phase, boss.state, life.current.hp, hp, key);
        assert(hp.every(n => n > 0), "真人已阵亡");
        ready[key] = w.tick + { heat: 130, breath: 160, quake: 300 }[key];
        await both(c => act(c, key, "cast").catch(e => {
          // 受击可能打断单次起手，只按服务端部位正伤判定。超时、技能号错误和脚本异常仍须失败。
          if (e.code !== "ERR_ASSERTION" || e.expected !== true || ![false, undefined].includes(e.actual)) throw e;
        }));
        await wait(850);
        // 两端都在等冷却时离开近身攻击区，避免随机连招使测试席在第三阶段前阵亡。
        if (boss.phase === phase && !life.death && Math.min(...Object.values(ready)) > w.tick + 20 &&
            clients.every(c => !seat(c).motion.controlled)) {
          await both((c, i) => place(c, { x: w.x[ref.id] + 95 + 6 * i, y: w.y[ref.id] + 105, z: w.z[ref.id] }));
        }
      }
    }
    assert(stats.every(s => s.damage > 0), "两席均须打中部位并造成正伤");
    assert.equal(life.current.hp, 0);
    assert.equal(raid.deathOf(ref), life.death);
    assert(clients.some(c => accounts[c].id === life.death.userId));
    // 远离散落区再核对名册，避免客户端在采样前自动领走奖励。
    await both((c, i) => place(c, { x: w.x[ref.id] + 32 + i * 4, y: w.y[ref.id] + 45, z: w.z[ref.id] }));
    const win = await until("碎裂签发胜利", () => life.win, 7500);
    assert.equal(win.death, life.death);
    assert.equal(raid.damage.generation, generation);
    const prior = new Set(clients.flatMap(c => drops(c).map(d => d.id)));
    const fresh = c => drops(c).filter(d => !prior.has(d.id));
    const due = win.tick + restoreTicks(RESTORE.wait + RESTORE.end);
    await until("复原并落地", () => {
      if (w.tick < due || raid.damage.generation === generation) {
        assert(clients.every(c => !fresh(c).length), "复原完成前提前发奖");
        return false;
      }
      return !raid.pending && clients.every(c => fresh(c).length);
    }, 18000);
    assert.equal(raid.damage.generation, generation + 1);
    const loot = clients.map(fresh);
    // 一份由本区保底装备和九件混合物组成，额外材料独立散落，不能拿图标总数作为份数。
    const { region, level } = CRYSTAL_LOOT.site();
    const [low, high] = PROGRESSION.REGION_TAG_BAND[region];
    const count = 16 + Math.min(4, Math.max(low, Math.min(high, realmOf(level))));
    for (const list of loot) assert.equal(list.flatMap(d => d.items).length, count);
    assert(!loot[0].some(a => loot[1].some(b => b.id === a.id)), "两席遗藏串号");
    const items = loot.map(list => list.find(d => d.items[0]?.kind === "gear"));
    assert(items.every(d => typeof d?.items[0].uid === "string"));
    assert.notEqual(items[0].items[0].uid, items[1].items[0].uid);
    console.info("PF42D LAND", win.tick, due, w.tick, raid.damage.generation, count, loot.map(l => l.length));
    await both(async (c, i) => {
      const restored = await act(c, "observe", "observe");
      assert(restored.installed && restored.generation === generation + 1 && restored.round === seat(c).recoveryId);
      assert(restored.applied > win.tick);
      const item = items[i];
      const uid = item.items[0].uid;
      const view = await inspect(c, v => !v.visible && v.markers.includes(item.id));
      assert(!loot[1 - i].some(d => view.markers.includes(d.id)));
      const [x, y, z] = item.position;
      await place(c, { x, y: y + 0.5, z });
      const s = stats[i];
      await until(c + " 自动拾取本人装备", () => s.picked.includes(item.id), 10000);
      const received = v => !v.markers.includes(item.id) && v.gear.filter(id => id === uid).length === 1;
      await inspect(c, received);
      const start = s.denied.length;
      assert((await act(c, "giant-repeat/" + item.id, "giant-repeat")).sent);
      await until(c + " 已核销编号被拒绝", () => s.denied.slice(start).some(([id, code]) =>
        id === item.id && code === "DROP_NOT_FOUND"), 4000);
      const confirmed = await inspect(c, received);
      assert(!confirmed.gear.includes(items[1 - i].items[0].uid));
      assert.equal(s.picked.filter(id => id === item.id).length, 1);
      assert(!fresh(c).some(d => d.id === item.id || !loot[i].some(e => e.id === d.id)));
      assert(!loot[1 - i].some(d => s.picked.includes(d.id)));
      console.info("PF42D PICK", c, item.id, uid, "DROP_NOT_FOUND");
    });
  } finally {
    for (const restore of clean) restore();
    raid.pick = pick;
    event.clock.random = random;
    console.info("PF42D STATS", JSON.stringify(stats));
  }
  await both(c => act(c, "drift-off", "drift"));
  assert(stats.every(s => s.moves > 0 && !s.rejected), "巨像战存在移动拒绝或未采样");
  console.info("PF42D PASS");
}
