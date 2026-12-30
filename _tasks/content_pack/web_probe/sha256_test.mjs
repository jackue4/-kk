// PF-60：sha256.js 正确性和速度自检。用法：node 游戏源码/_tasks/content_pack/web_probe/sha256_test.mjs
import assert from "node:assert/strict";
import { createHash, randomBytes, webcrypto } from "node:crypto";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

const src = readFileSync(fileURLToPath(new URL("./sha256.js", import.meta.url)), "utf8");
const ctx = { globalThis: null };
ctx.globalThis = ctx;
vm.runInNewContext(src, ctx);
const sha = ctx.pf60Sha256;

let fail = 0;
const lens = [0, 1, 55, 56, 63, 64, 65, 119, 120, 127, 128, 1000, 65536, 1048577];
for (const n of lens) {
  const b = randomBytes(n);
  const want = createHash("sha256").update(b).digest("hex");
  const got = sha().update(new Uint8Array(b)).hex();
  // 分块喂（每次 7 字节起跳），验证增量接口
  const h = sha();
  for (let i = 0; i < n; i += 7 + (i % 13)) h.update(new Uint8Array(b.subarray(i, Math.min(n, i + 7 + (i % 13)))));
  const got2 = h.hex();
  if (got !== want || got2 !== want) { fail++; console.log("不一致", n, want, got, got2); }
}
if (sha().update(new TextEncoder().encode("abc")).hex() !== "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad") fail++;
const big = new Uint8Array(randomBytes(16 * 1048576));
const t0 = performance.now();
const hx = sha().update(big).hex();
const ms = performance.now() - t0;
console.log(`正确性：${lens.length + 1} 组 ${fail ? "失败 " + fail : "全部通过"}；node 下 16 MiB 用时 ${ms.toFixed(0)} ms（${(16 / ms * 1000).toFixed(0)} MiB/s），${hx.slice(0, 16)}…`);
process.exitCode = fail ? 1 : 0;

// 旧向量只能检验探针自己的算法。以下直接运行游戏注入模块，给浏览器存储和网络提供内存替身。
// 时间来自 Node 的真实摘要调用。帧回调用 setImmediate 模拟，只统计让出次数，不冒充手机帧时。
const loader = readFileSync(new URL("../../../scripts/content/web/content_web_module.gd", import.meta.url), "utf8").split('"""')[1];
const sum = bytes => createHash("sha256").update(bytes).digest("hex");
const tick = () => new Promise(resolve => setImmediate(resolve));

function fixture(secure, mode = "native") {
  const cache = new Map();
  const count = {fetch: 0, frames: 0, copies: 0, digests: 0, active: 0, peak: 0, open: 0};
  const state = {body: null, failures: 0, pause: null};
  function db() {
    return {
      close() {},
      transaction() {
        const tx = {abort() { tx.onabort?.(); }};
        function request(fn) {
          const item = {};
          queueMicrotask(() => { item.result = fn(); tx.oncomplete(); });
          return item;
        }
        tx.objectStore = () => ({
          get: key => request(() => cache.get(key)),
          put: (v, key) => request(() => cache.set(key, v)),
          delete: key => request(() => cache.delete(key)),
        });
        return tx;
      },
    };
  }
  const subtle = {
    async digest(algorithm, bytes) {
      count.digests++;
      count.active += bytes.byteLength;
      count.peak = Math.max(count.peak, count.active);
      try {
        if (mode === "reject") throw new Error("宿主禁用摘要");
        if (state.pause) await state.pause;
        return await webcrypto.subtle.digest(algorithm, bytes);
      } finally {
        count.active -= bytes.byteLength;
      }
    },
  };
  const context = {
    Uint8Array, URL, performance, AbortController, clearTimeout,
    setTimeout: (fn, ms) => setTimeout(fn, ms < 2500 ? 1 : ms),
    requestAnimationFrame(fn) { count.frames++; setImmediate(fn); },
    isSecureContext: secure, crypto: mode === "missing" ? {} : {subtle},
    indexedDB: {open() {
      count.open++;
      const req = {result: db()};
      queueMicrotask(() => req.onsuccess());
      return req;
    }},
    async fetch() {
      count.fetch++;
      if (state.failures > 0) { state.failures--; throw new Error("临时断网"); }
      return new Response(state.body);
    },
    XiuxianWeb: {engine: {copyToFS() { count.copies++; }}},
  };
  if (mode === "denied") Object.defineProperty(context, "crypto", {get() { throw new Error("属性访问受限"); }});
  vm.runInNewContext(loader, context);
  const api = context.XiuxianWeb.content;
  function start(id, key, expected, size = expected.length, sha256 = sum(expected)) {
    return api.startFile(id, "https://test.invalid/" + key, key, size, sha256);
  }
  return {api, cache, state, count, start};
}

async function waitFor(test) {
  const deadline = performance.now() + 15000;
  while (!test()) {
    assert.ok(performance.now() < deadline, "加载器未在限定时间内完成");
    await tick();
  }
}

async function settled(job, phase = "done") {
  await waitFor(() => ["done", "error"].includes(job.phase));
  assert.equal(job.phase, phase, job.error);
}

for (const [secure, mode] of [[true, "native"], [false, "native"], [true, "missing"], [true, "denied"], [true, "reject"]]) {
  const {api, cache, state, count, start} = fixture(secure, mode);
  // 使用非零偏移的切片，若摘要覆盖原始底层数组，热缓存就会被误判为损坏。
  const view = new Uint8Array(randomBytes(65544)).subarray(3, 65540);
  const key = "pack/1234567890abcdef/file.bin";
  cache.set(key, {bytes: view, size: view.length, sha256: sum(view)});
  const hot = start(1, key, view);
  await settled(hot);
  assert.equal(count.fetch, 0);
  assert.equal(hot.needsDownload, false);
  api.finish(1);
  const good = Uint8Array.from(view);
  state.body = good;
  view[0] ^= 255;
  const repair = start(2, key, good);
  await settled(repair);
  assert.equal(count.fetch, 1);
  assert.deepEqual(repair.bytes, good);
  assert.equal(api.copyPack(2, "/check"), "");
  api.finish(2);
  // 坏网络载荷即使同长度也必须拒绝，不能缓存或挂载。重新发起后按原网络策略重试。
  cache.clear();
  state.body = view;
  const bad = start(3, key, good);
  await settled(bad, "error");
  assert.match(bad.error, /SHA-256/);
  assert.ok(api.copyPack(3, "/bad"));
  assert.equal(count.copies, 1);
  assert.ok(!cache.has(key));
  api.finish(3);
  state.failures = 1;
  state.body = good;
  await settled(start(4, key, good));
  assert.equal(count.fetch, 4);
  api.finish(4);
  for (const n of [0, 55, 56, 64, 65]) {
    state.body = Uint8Array.from(randomBytes(n));
    await settled(start(5, "small-" + n, state.body));
    api.finish(5);
  }
  assert.equal(count.digests > 0, secure && ["native", "reject"].includes(mode));
  // 同一页冷热、纠错与重试共用一次开库，不能因摘要算法切换而重建连接。
  assert.equal(count.open, 1);
  assert.equal(count.frames === 0, secure && mode === "native");
  console.log("加载器 PASS", secure, mode, "原生调用", count.digests, "让帧", count.frames);
}

// 原生摘要已提交时释放，排队中的另一份也取消，再用原句柄发起。旧轮次不能删缓存、落盘或挂包。
{
  const {api, cache, state, count, start} = fixture(true);
  const bytes = Uint8Array.of(1, 2, 3);
  state.body = bytes;
  let release;
  state.pause = new Promise(resolve => { release = resolve; });
  const a = start(1, "old", bytes);
  const b = start(2, "waiting", bytes);
  await waitFor(() => count.digests === 1 && b.phase === "verify");
  api.finish(1);
  api.finish(2);
  const c = start(1, "new", bytes);
  release();
  await settled(c);
  assert.equal(count.digests, 2);
  assert.deepEqual([...cache.keys()], ["new"]);
  assert.equal(a.bytes, null);
  assert.equal(b.bytes, null);
  api.finish(1);
}

// 热缓存按原引用交给校验器，避免把模拟 IndexedDB 自身克隆或构造测试数据的成本算成摘要。
const key = "full";
const expected = sum(big);
for (const secure of [false, true]) {
  const {api, cache, count, start} = fixture(secure);
  cache.set(key, {bytes: big, size: big.length, sha256: expected});
  const cpu = process.cpuUsage();
  const time = performance.now();
  await settled(start(1, key, big, big.length, expected));
  const used = process.cpuUsage(cpu);
  assert.equal(count.fetch, 0);
  assert.equal(count.peak, secure ? big.length : 0);
  console.log("16 MiB 热缓存", secure ? "异步" : "分帧",
    "墙钟毫秒", (performance.now() - time).toFixed(2), "进程 CPU 毫秒", ((used.user + used.system) / 1000).toFixed(2),
    "让帧", count.frames, "提交摘要在途字节峰值", count.peak, "进程累计峰值 KiB", process.resourceUsage().maxRSS);
  api.finish(1);
}
