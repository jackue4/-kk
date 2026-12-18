import test from "node:test";
import assert from "node:assert/strict";
import { traceManualMotion } from "./motion_trace.mjs";

// 用只含测试字段的会话把相同总数拆开，避免把切图中的在途消息算成角色移动回拉。
function room() {
  const rows = [];
  const seat = { ready: false, recoveryId: 3, requiredAck: 100 };
  const session = {
    players: new Map([[1, seat]]), monitor: { input: { rejected: 0 } },
    playerOf() { return seat; },
    receiveBytes(_client, payload) {
      if (!seat.ready || !payload || payload.recoveryId !== 3 || payload.ackTick < 100 || payload.extra)
        this.monitor.input.rejected++;
      return payload;
    },
    tick(step) { return step; },
  };
  traceManualMotion(session, x => x, row => rows.push(row));
  return { rows, seat, session };
}

test("本机手测将换代与未就绪从移动拒绝分开，保留原返回值和拒绝总数", () => {
  const { rows, seat, session } = room();
  const client = { detail: "不应写入" };
  const valid = { recoveryId: 3, ackTick: 100 };
  session.receiveBytes(client, valid);
  seat.ready = true;
  assert.equal(session.receiveBytes(client, valid), valid);
  session.receiveBytes(client, undefined);
  session.receiveBytes(client, { ...valid, recoveryId: 2 });
  session.receiveBytes(client, { ...valid, ackTick: 99 });
  session.receiveBytes(client, { ...valid, extra: "不应写入" });
  assert.deepEqual(rows.map(r => r.kind), ["baseline", "invalid", "old-round", "old-ack", "other-input"]);
  assert.equal(session.monitor.input.rejected, 5);
  assert.ok(!JSON.stringify(rows).includes("不应写入"));
});

test("同一绑定不重包，换图后重绑，连续拒绝限量且不改判定", () => {
  const { rows, seat, session } = room();
  const world = { x: [2], y: [3], z: [4] };
  const motion = () => ({ lastTick: 12, state: { mode: 2 }, budget: { credit: 18.75 },
    apply(_world, _id, _birth, m) { return this.state.mode === m.mode; } });
  seat.motion = motion();
  assert.equal(session.tick(12), 12);
  const wrapped = seat.motion.apply;
  session.tick(13);
  assert.equal(seat.motion.apply, wrapped);
  assert.ok(seat.motion.apply(world, 0, 1, { mode: 2 }));
  const input = { mode: 3, x: 5, y: 6, z: 7 };
  for (let i = 0; i < 8; i++) assert.equal(seat.motion.apply(world, 0, 1, input), false);
  assert.deepEqual(rows, [{ kind: "movement", previous: { tick: 12, mode: 2 }, tick: 12, requested: 3,
    approved: 2, credit: 18.75, from: [2, 3, 4], to: [5, 6, 7] }]);
  seat.motion = motion();
  const next = seat.motion.apply;
  session.tick(14);
  assert.notEqual(next, seat.motion.apply);
});
