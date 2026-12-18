import assert from "node:assert/strict";

// 仅本地回环把一名真实修士排在本人面前，接到起手请求时让修士同步出轻拳。结算、配对、保护和连点继续走正式房间。
export async function verifyBrawl({ room, accounts, load, act, until, wait, counterInput }) {
  const { CombatKind } = await load("src/shared/combat_event.ts");
  const { RivalDirector } = await load("src/server/ai/rival.ts");
  const { world: w, raid, players, combat } = room.session;
  const me = players.get(accounts.A.id), peer = players.get(accounts.B.id), id = me.entityId;
  const status = () => raid.status(me.combat.seat);
  const rival = await until("等同图修士", () => {
    const found = w.kind.findIndex((_, i) => i >= 40 && w.scene[i] === w.scene[id] &&
      raid.model({ id: i, incarnation: w.incarnation[i] })?.kind === "rival");
    return found >= 0 && { id: found, incarnation: w.incarnation[found] };
  }, 16000);
  const step = w.step, react = RivalDirector.prototype.react, emit = combat.emit;
  const find = RivalDirector.prototype.find;
  // 世界步刚结束时修士本步尚未结算，直接读状态会把发出去的闪键提示记成未开启。
  const client = room.clients.find(c => c.sessionId === me.sessionId);
  const send = client.send;
  let counterHits = 0, flashes = 0, paid = 0, pressAt = -1, opened = -1, arrived = -1;
  let npc, started = false, hits = 0, taps = 0, high = 0;
  try {
    if (counterInput) client.send = function(type, data, ...rest) {
      if (type === "game:raid-state" && data?.flash && opened < 0) opened = data.tick;
      return send.call(this, type, data, ...rest);
    };
    // 必须在生产 meeting 判定前排好对方起手。只旁听导演实际查到的同代角色，不改变命中与判定。
    RivalDirector.prototype.find = function(ref) {
      const found = find.call(this, ref);
      if (this.w === w && found?.ref.id === rival.id && found.ref.incarnation === rival.incarnation) npc = found;
      return found;
    };
    raid.model(rival);
    w.step = function(tick) {
      step.call(w, tick);
      if (!started && w.incarnation[rival.id] === rival.incarnation) {
        w.x[rival.id] = w.x[id] - 1.25;
        w.z[rival.id] = w.z[id] - 1.04;
        w.y[rival.id] = w.y[id] + 0.2;
      }
    };
    RivalDirector.prototype.react = function(source, target, hit, meet) {
      if (this.w === w && source.id === id && target.id === rival.id && target.incarnation === rival.incarnation) {
        console.info("PF59B10 相遇", w.tick, !!meet, hit.heavy, hit.launch, npc?.strikeAt, npc?.safeUntil);
      }
      return react.call(this, source, target, hit, meet);
    };
    combat.emit = function(e) {
      // 致死一击会同时广播扣血和死亡，不能把同序号的死亡事件再算一次伤害。
      if (e.id === rival.id && e.hitIndex === 60002) {
        console.info("PF59B10 交锋", e.kind, e.castSeq, e.amount);
        if (e.kind === CombatKind.DAMAGE && e.amount > 0) hits++;
      }
      if (e.kind === CombatKind.HIT && e.id === id && e.source === id && e.claimSeq === 0 && (e.hitIndex & 255) === 105) counterHits++;
      return emit.call(this, e);
    };
    const input = combat.input;
    combat.input = function(stream, tick, seq, cmd) {
      const pair = status()?.brawl;
      if (counterInput && stream === me.combat && cmd.kind === "cast")
        console.info("PF59B11 出招", tick, cmd.skill, cmd.renderTick, !!status().flash);
      if (counterInput && stream === me.combat && cmd.kind === "cast" && cmd.skill === 355) {
        flashes++;
        pressAt = tick;
      }
      if (!started && npc && stream === me.combat && cmd.kind === "cast") {
        npc.target = { id, incarnation: w.incarnation[id] };
        npc.attack.start(npc, tick, 0.1, 1, false);
        started = true;
        console.info("PF59B10 相向", tick, cmd.skill, npc.strikeAt);
      }
      const ok = input.call(this, stream, tick, seq, cmd);
      if (pair && cmd.kind === "cast" && taps < 3) console.info("PF59B10 连点", tick, cmd.skill, ok, pair.u);
      if (pair && stream === me.combat && cmd.kind === "cast" && ok) {
        taps++;
        high = Math.max(high, pair.u);
      }
      return ok;
    };
    try {
      await wait(850);
      const hp = status().hp;
      if (counterInput) {
        // 修士使用已有轻拳的前摇，甲只能看本人下行提示出手，测试端不补发按键或改判定时间。
        assert.ok(npc);
        const startMp = status().mp, enemy = npc.current.hp, x = w.x[id], z = w.z[id];
        const pending = act("A", "counter-j", "counter");
        await wait(450);
        started = true;
        npc.target = { id, incarnation: w.incarnation[id] };
        npc.attack.start(npc, w.tick, 0.65, 1, false);
        const strike = npc.strikeAt;
        const move = w.step;
        w.step = function(t) {
          move.call(w, t);
          paid = Math.max(paid, startMp - status().mp);
          if (Math.hypot(w.x[id] - x, w.z[id] - z) > 1.7 && arrived < 0) arrived = w.tick;
        };
        const result = await pending;
        // 甲的探针在发出反击时就返回，往返后还要等正式反击的 60 毫秒前摇，不能在动作回执当步断言伤害。
        const deadline = Date.now() + 1500;
        while (result.moved && Date.now() < deadline && (!counterHits || npc.current.hp >= enemy)) await wait(50);
        console.info("PF59B11 COUNTER", JSON.stringify({ result, flashes, counterHits, paid, strike, opened,
          pressAt, arrived, hp, now: status().hp, enemy, left: npc.current.hp }));
        assert.ok(result.seen && result.moved && flashes === 1 && pressAt <= strike && arrived >= 0);
        assert.ok(counterHits === 1 && paid >= 8 && status().hp === hp && npc.current.hp < enemy);
        console.info("PF59B11 COUNTER PASS");
        return;
      }
      const result = await act("A", "brawl-j", "brawl");
      console.info("PF59B10 操作", JSON.stringify({ result, started, hits, taps, high, hp, now: status()?.hp }));
      assert.ok(started && result.shown && result.count >= 3 && result.done);
      assert.ok(taps >= 3 && high > 0.5);
      assert.ok(!peer.combat && !status().brawl);
      assert.equal(hits, 1);
      assert.equal(status().hp, hp);
      console.info("PF59B10 BRAWL PASS");
    } finally {
      combat.input = input;
    }
  } finally {
    w.step = step;
    combat.emit = emit;
    if (counterInput) client.send = send;
    RivalDirector.prototype.find = find;
    RivalDirector.prototype.react = react;
  }
}

// 只固定对手位置，防止其自主走出镜头。角色位置、加速、耗蓝和授权均取自实际收发。
export async function verifyWind({ room, accounts, act, until, wait }) {
  const { world: w, raid, players, combat } = room.session;
  const me = players.get(accounts.A.id), id = me.entityId;
  const status = () => raid.status(me.combat.seat);
  const rival = await until("等御风目标", () => {
    const found = w.kind.findIndex((_, i) => i >= 40 && w.scene[i] === w.scene[id] &&
      raid.model({ id: i, incarnation: w.incarnation[i] })?.kind === "rival");
    return found >= 0 && { id: found, incarnation: w.incarnation[found] };
  }, 16000);
  const step = w.step, input = combat.input, apply = me.motion.apply;
  const x = w.x[id], z = w.z[id], y = w.y[id];
  let casts = 0, rejects = 0, auth, spent = 0, far = 0, mp;
  try {
    w.step = function(tick) {
      step.call(w, tick);
      if (w.incarnation[rival.id] !== rival.incarnation) return;
      w.x[rival.id] = x - 36;
      w.z[rival.id] = z;
      w.y[rival.id] = y;
      const state = status();
      if (state?.wind) auth = state.wind;
      if (state && mp !== undefined) spent = Math.max(spent, mp - state.mp);
      far = Math.max(far, x - w.x[id]);
    };
    combat.input = function(stream, tick, seq, cmd) {
      const ok = input.call(this, stream, tick, seq, cmd);
      if (stream === me.combat && cmd.kind === "cast" && cmd.skill === 356 && ok) casts++;
      return ok;
    };
    me.motion.apply = function(...args) {
      const ok = apply.apply(this, args);
      if (!ok && ++rejects <= 3) console.info("PF59B11 WIND REJECT", w.tick, args[3]);
      return ok;
    };
    await wait(850);
    mp = status().mp;
    const result = await act("A", "wind-run", "wind");
    console.info("PF59B11 WIND", JSON.stringify({ result, rival, auth, casts, spent, far, rejects, x, y, z }));
    assert.ok(casts && auth?.id === rival.id && auth.incarnation === rival.incarnation);
    assert.ok(spent > 0 && far > 15 && result.seen && result.peak > 18 && result.released);
    assert.equal(rejects, 0);
    await until("等御风授权结束", () => !status()?.wind, 3000);
    console.info("PF59B11 WIND PASS");
  } finally {
    w.step = step;
    combat.input = input;
    me.motion.apply = apply;
  }
}
