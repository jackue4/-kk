import assert from "node:assert/strict";
import { setTimeout as wait } from "node:timers/promises";

// 两个账号都走真实入图和显示链。只在本机临时房安排相遇和离场，不替代导演、同步和休战判定。
export async function verifyBossView({ room, event, accounts, a, b, load, act, until, webMode }) {
  const { world: w, raid } = room.session;
  const { TICK_HZ } = await load("src/shared/constants.ts");
  const { BossTruce } = await load("src/server/combat/truce.ts");
  const truce = BossTruce.current(w);
  const players = [accounts.A.id, accounts.B.id];
  const clients = ["A", "B"];
  const ids = [a.self, b.self];
  const step = w.step, tick = room.session.tick;
  let left = 0, peak = 0;
  const checks = [];
  const probe = () => Promise.all(clients.map(c => act(c, "aid-view", "aid-view")));
  const protectedBoth = t => players.every((id, i) => truce.blocks(id, players[1-i], t));
  try {
    // 两人一直留在本房；离场只跨过导演的半径，以便原地检查冷却，不用换图清 UI。
    w.step = function (t) {
      step.call(w, t);
      const boss = event.active?.target.id;
      for (const [i, id] of ids.entries()) {
        w.x[id] = (left ? 790 : boss === undefined ? 0 : w.x[boss] + 18) + 3 * i;
        w.z[id] = left ? 790 : boss === undefined ? 0 : w.z[boss] + 15;
        w.y[id] = left || boss === undefined ? 60 : w.y[boss] + 15;
      }
    };
    // 逐模拟步取证，浏览器帧率和网络时延不能用来判断十秒边界。
    room.session.tick = function (t) {
      tick.call(this, t);
      peak = Math.max(peak, raid.aids);
      if (!left) return;
      const delta = t - left;
      if (delta === 9.9 * TICK_HZ || delta === 10.1 * TICK_HZ)
        checks.push([delta, protectedBoth(t), ...players.map(id => truce.active(id, t))]);
    };
    // 只缩短隔离房等待时间，仍由正式导演产生预告、登场和补位。
    event.clock.random = () => 0.1;
    event.clock.deadline = w.tick + 1;
    await until("巨像预告", () => event.clock.phase === "WARN", 4000);
    event.clock.deadline = w.tick + 2;
    await until("巨像登场并补位", () => event.director === "FIGHT" && raid.aids > 0, 18000);
    // 起身结束相对实际开场步核对，轮询间隔和浏览器帧率不应影响结果。
    assert.equal(event.since - event.active.ticket.tick, 144, "开战前演出时长错误");
    assert.ok(protectedBoth(w.tick));
    // 用玩家实际看到的限制文案判断状态，避免只检查服务端标记而漏掉名牌残留。
    let views;
    for (let i = 0; i < 12; i++) {
      await wait(320);
      views = await probe();
      if (views.every(v => v.tip.includes("首领战 · 禁止互攻") && v.peer.includes("禁止互攻") && v.badges.length)) break;
    }
    for (const v of views) {
      assert.ok(v.tip.includes("首领战 · 禁止互攻") && v.peer.includes("禁止互攻") && v.badges.length > 0, JSON.stringify(v));
      assert.equal(v.targetable, 0);
    }
    if (webMode) await Promise.all(clients.map(c => act(c, "aid-frame", "aid-frame")));
    left = w.tick + 1;
    await until("脱战倒计时", () => w.tick >= left + TICK_HZ, 4000);
    for (const v of await probe()) assert.match(v.tip, /禁止互攻剩余/);
    await until("脱战后清除休战", () => w.tick >= left + TICK_HZ * 11, 20000);
    assert.deepEqual(checks, [[9.9 * TICK_HZ, true, true, true], [10.1 * TICK_HZ, false, false, false]]);
    for (const v of await probe()) {
      assert.ok(v.tip.length && !v.tip.includes("禁止互攻") && !v.peer.includes("禁止互攻"));
      assert.equal(v.badges.length, 0);
    }
    console.info("PF59E VIEW PASS", JSON.stringify({ peak, visible: views.map(v => v.badges.length), checks }));
  } finally {
    room.session.tick = tick;
    w.step = step;
  }
}
