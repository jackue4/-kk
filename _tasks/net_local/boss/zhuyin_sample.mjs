// 用现有烛阴测试夹具跑完整场，把每次下发的快照写成 JSON，供 zhuyin_check.gd 回放。样本不进仓库。
// 在 服务端/xiuxian-server 下运行：
//   node --import tsx ../../游戏源码/_tasks/net_local/boss/zhuyin_sample.mjs <输出目录> [种子，默认 59]
import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { pathToFileURL } from "node:url";

const [dir, seedArg = "59"] = process.argv.slice(2);
assert(dir, "缺少输出目录");
const out = resolve(dir), base = pathToFileURL(resolve("src") + "/").href;
const { COOLDOWN } = await import(base + "server/ai/zhuyin_actions.ts");
const { ticks } = await import(base + "server/ai/zhuyin_flight.ts");
const EVERY = 4; // 与 session 投递晶渊快照的间隔相同，关键转段另按 update() 补发

// 夹具没有导出。只取首个用例之前的部分，照原样载入，免得另抄一份后各自漂移。
const source = readFileSync("tests/zhuyin_boss.test.ts", "utf8").replaceAll("\r\n", "\n");
const cut = source.indexOf("\ntest(");
assert(cut > 0, "测试夹具结构已变");
const box = mkdtempSync(join(tmpdir(), "PF59c6-"));
let room, fight;
try {
  const file = join(box, "fixture.mts");
  writeFileSync(file, source.slice(0, cut).replaceAll('"../src/', '"' + base) + "\nexport { room, fight };\n");
  ({ room, fight } = await import(pathToFileURL(file).href));
} finally {
  rmSync(box, { recursive: true, force: true });
}

const rng = seed => () => {
  seed = seed + 0x6d2b79f5 | 0;
  let t = Math.imul(seed ^ seed >>> 15, 1 | seed);
  t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t;
  return ((t ^ t >>> 14) >>> 0) / 4294967296;
};

// name=nova 留一颗日核等归墟炸开，name=core 打碎三颗走坠地破绽。
function play(name, cores) {
  const r = room(), { w, run, q, people, foot } = r, packets = [], track = [];
  q.actionRandom = rng(Number(seedArg) + cores);
  const step = () => {
    const now = w.tick + 1;
    if (now === ticks(90) || now < ticks(90)) { r.at(ticks(90)); return; }
    // 两人绕塔走动，落点和朝向才会变化。
    people.forEach((p, i) => {
      const a = now * 0.005 + i, v = 45 * 0.005 * 20;
      w.x[i] = foot.x + 45 * Math.cos(a);
      w.z[i] = foot.z + 45 * Math.sin(a);
      p.velocity = { x: -v * Math.sin(a), y: 0, z: v * Math.cos(a) };
    });
    w.step(now);
    run.step();
  };
  const send = () => {
    // 逐步真实位置，只给自检量显示误差，线上不下发。
    const pos = run.active()?.position;
    if (pos) track.push([w.tick, ...[pos.x, pos.y, pos.z].map(v => Math.round(v * 1000) / 1000)]);
    const key = run.update(), snap = key ?? (w.tick % EVERY ? undefined : run.snapshot());
    if (!snap) return;
    const { timeline, dragon } = snap;
    packets.push(JSON.parse(JSON.stringify({ recoveryId: 1, reliable: !!key?.reliable, timeline, dragon })));
  };
  const go = until => { do { step(); send(); } while (!until()); };
  const seen = new Set();
  const note = () => { const a = run.active()?.snapshot().action; if (a) seen.add(a); };
  const cover = (moves, seconds) => {
    const end = w.tick + ticks(seconds);
    go(() => { note(); return w.tick >= end || moves.every(m => seen.has(m)) && run.active().state === "idle"; });
    const left = moves.filter(m => !seen.has(m));
    assert(!left.length, name + " 未出招：" + left);
  };
  go(() => w.tick >= fight);
  const b = run.active(), max = b.current.maxHp, idle = () => b.state === "idle";
  r.hit("body", max * 0.01);
  cover(["slam", "tail", "breath", "lob", "feathers", "rush"], 240);
  r.hit("wing_l", max * 0.06);
  go(idle);
  r.hit("body", max);
  go(idle);
  cover(["strafe", "dive", "perch", "barrage", "swoop", "ring"], 300);
  r.hit("head", max);
  go(() => b.state === "ult");
  for (let i = 0; i < cores; i++) {
    const at = w.tick + 60;
    go(() => w.tick >= at);
    r.hit("suncore", max, i);
  }
  go(idle);
  if (cores < 3) cover(["rend", "ray", "pillars"], 240);
  r.hit("core", max);
  go(() => run.snapshot().timeline.director === "OUT");
  const tail = w.tick + 40;
  go(() => w.tick >= tail);
  const bytes = packets.map(p => JSON.stringify(p).length), fights = packets.filter(p => p.dragon).map(p => JSON.stringify(p).length);
  const meta = { name, seed: Number(seedArg), every: EVERY, tower: r.tower, hits: r.hits.length };
  writeFileSync(join(out, name + ".json"), JSON.stringify({ meta, packets, track }));
  const count = new Set(packets.filter(p => p.dragon).map(p => p.dragon.serial + p.dragon.state)).size;
  console.log(name, "包", packets.length, "其中可靠", packets.filter(p => p.reliable).length, "状态段", count,
    "招式", [...seen].join(","), "单包字节 均", Math.round(fights.reduce((a, c) => a + c, 0) / fights.length), "大", Math.max(...bytes));
  return seen;
}

mkdirSync(out, { recursive: true });
const all = new Set([...play("nova", 2), ...play("core", 3)]);
const missing = Object.keys(COOLDOWN).filter(m => !all.has(m));
assert(!missing.length, "样本缺招：" + missing);
console.log("PF59c6 样本已写入", out);
