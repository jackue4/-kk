// PF-165 的临时单席回环服才会安装。指令来自父进程匿名管道，不在网络和游戏协议上暴露站位能力。
import { createInterface } from "node:readline";

export function attachGateProbe(room, sceneOf) {
  const reader = createInterface({ input: process.stdin });
  const seen = new Set();
  let release;
  reader.on("line", map => {
    const { players, raid, world } = room.session;
    if (release || !["sfgate", "tokyo_tower"].includes(map) || players.size !== 1) return;
    const [owner] = players.values(), id = owner.entityId, round = owner.recoveryId;
    if (!owner.combat || sceneOf(world.scene[id]).mapId !== map || seen.has(round)) return;
    seen.add(round);
    const step = world.step, begin = world.tick, seat = owner.combat.seat;
    // 沿用双席自检的遁行隔离。只控制测试席站位，阵法必须属于当前轮且有效，读条与结算完整执行。
    const motion = owner.motion;
    if (!motion || Object.hasOwn(motion, "lastAppliedMode")) return;
    Object.defineProperty(motion, "lastAppliedMode", { configurable: true, get: () => 2 });
    let entered;
    release = () => {
      if (world.step === stand) world.step = step;
      delete motion.lastAppliedMode;
      release = undefined;
    };
    function stand(tick) {
      step.call(world, tick);
      if (players.size !== 1 || owner.recoveryId !== round || owner.combat?.seat !== seat ||
          sceneOf(world.scene[id]).mapId !== map || world.tick - begin > 1000) {
        console.error("PF165 GATE interrupted", map, round);
        release();
        return;
      }
      const status = raid?.status(seat);
      if (status?.result) {
        const elapsed = world.tick - entered;
        if (status.result === "out" && elapsed >= 120) console.info("PF165 GATE out", map, round, elapsed);
        else console.error("PF165 GATE unexpected", map, round, status.result, elapsed);
        release();
        return;
      }
      const gate = status?.gates?.find(g => g.active && g.kind === "gate");
      if (gate) {
        entered ??= world.tick;
        [world.x[id], world.y[id], world.z[id]] = gate.position;
      }
    }
    world.step = stand;
  });
  return () => { release?.(); reader.close(); };
}
