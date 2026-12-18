// 本机试玩监控中的 rejected 混有切图旧包。只在本地测试进程分源取样，不接入发行包或改变会话返回值。
export function traceManualMotion(session, decode, report) {
  const seen = new WeakSet();
  const receive = session.receiveBytes, tick = session.tick;
  const next = new Map();
  function note(kind, data) {
    // 同类连续拒绝只记首个和间隔一秒后的样本，记录坐标和模拟步，禁止输出客户端对象或原始消息。
    const now = performance.now();
    if (now < (next.get(kind) ?? 0)) return;
    next.set(kind, now + 1000);
    report({ kind, ...data });
  }
  session.receiveBytes = function (client, payload) {
    const before = this.monitor.input.rejected;
    const result = receive.call(this, client, payload);
    if (this.monitor.input.rejected > before) {
      const seat = this.playerOf(client);
      const input = decode(payload, {}, true);
      const kind = !seat?.ready ? "baseline" : !input ? "invalid" :
        input.recoveryId !== seat.recoveryId ? "old-round" :
        input.ackTick < seat.requiredAck ? "old-ack" : "other-input";
      note(kind, { round: seat?.recoveryId });
    }
    return result;
  };
  session.tick = function (step) {
    // 切图后绑定对象会替换，旧对象由弱集合释放。同一角色只包一层，避免重进时重复记录。
    for (const seat of this.players.values()) {
      const actor = seat.motion;
      if (!actor || seen.has(actor)) continue;
      seen.add(actor);
      const apply = actor.apply;
      let previous;
      actor.apply = function (world, id, birth, input) {
        const ok = apply.call(this, world, id, birth, input);
        if (ok) previous = { tick: this.lastTick, mode: input.mode };
        else note("movement", { previous, tick: this.lastTick, requested: input.mode, approved: this.state?.mode,
          credit: this.budget?.credit, from: [world.x[id], world.y[id], world.z[id]], to: [input.x, input.y, input.z] });
        return ok;
      };
    }
    return tick.call(this, step);
  };
}
