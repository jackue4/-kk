// 在服务端目录用 node --import tsx 执行。只写本机自检材料，探针离线读卷，无须房间、账号或本机服。
import { strict as assert } from "node:assert";
import { mkdirSync, writeFileSync } from "node:fs";
import { ByteWriter } from "../../../../服务端/xiuxian-server/src/shared/bytes.ts";
import { skillCode } from "../../../../服务端/xiuxian-server/src/shared/cast_input.ts";
import { MAP_SHIBUYA as city } from "../../../../服务端/xiuxian-server/src/shared/map_shibuya.ts";
import { Intent, MoveMode, writeUplinkInput } from "../../../../服务端/xiuxian-server/src/shared/protocol.ts";
import { STANDALONE_SESSION as local } from "../../../../服务端/xiuxian-server/src/server/session.ts";
import { createTestDriver, verifyReplay } from "../../../../服务端/xiuxian-server/src/server/tick/test_driver.ts";

const output = new URL("../../../../artifacts/PF-45c-B2/", import.meta.url);
const setup = { mapId: city.mapId, mapVersion: city.mapVersion, seat: 3, seed: 1729, level: 90, recoveryId: 23 };
const writer = new ByteWriter(64), skill = skillCode({ kind: "fajue", slot: 0 });
const ticks = 600;
function input(tick) {
  // 首轮同时移动、出招，之后穿插确认和空步，确保回放不能把移动端的重组结果当成上行原件。
  const combat = tick === 3 || tick % 100 === 0
    ? { kind: "cast", skill, dx: 1, dy: 0, dz: 0, renderTick: tick - 1 } : undefined;
  const motion = tick < 20 ? { mode: MoveMode.WALK, x: 22 + tick * 0.05, y: 0.04, z: 26 } : undefined;
  if (!motion && !combat && tick % 4) return;
  return writeUplinkInput(writer, { inputSeq: tick, ackTick: tick - 1, recoveryId: setup.recoveryId,
    intent: (motion ? Intent.MOVE : 0) | (combat ? Intent.CAST : 0), combat, motion });
}

let text;
for (let round = 1; round <= 3; round++) {
  const driver = createTestDriver(local, setup), times = [];
  for (let tick = 1; tick <= ticks; tick++) {
    const packet = input(tick), start = performance.now();
    assert(driver.step(tick, packet));
    times.push(performance.now() - start);
  }
  times.sort((a, b) => a - b);
  const tape = driver.finish();
  assert.deepEqual(verifyReplay(local, setup, tape), { ok: true, ticks });
  const body = JSON.stringify(tape) + "\r\n";
  if (text) assert(text === body);
  text = body;
  const events = tape.frames.flatMap(f => JSON.parse(f.header).events ?? []);
  console.log({ round, ticks, p50: times[299], p95: times[569], p99: times[593], max: times[599],
    rssMiB: process.memoryUsage().rss / 1048576, wireBytes: driver.wireBytes, fileBytes: Buffer.byteLength(text),
    events: events.map(e => e.kind), seal: tape.seal });
}
// 三轮逐字节一致才交给离线播放器，避免覆盖上次成功的卷。
mkdirSync(output, { recursive: true });
writeFileSync(new URL("city.json", output), text);
