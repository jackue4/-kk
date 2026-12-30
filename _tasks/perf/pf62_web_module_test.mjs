import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { setTimeout as delay } from "node:timers/promises";
import vm from "node:vm";

// 取实际注入的源码。用替身隔离浏览器 API，断言模块逻辑，真实事务和 wasm 桥接由 Edge 验收。
const file = new URL("../../scripts/content/web/content_web_module.gd", import.meta.url);
const source = readFileSync(file, "utf8").split('"""')[1];
const location = new URL("http://192.168.0.2:8180/site/index.html");
const cache = new Map();
const fetches = new Map();
const payloads = new Map();
const copied = new Map();
// 只接管缓存的六秒定时器，HTTP 和校验仍走原异步路径，避免靠睡眠猜超时先后。
const timers = new Set(), paused = [], calls = [], warnings = [];
let stall = "", failure = "", opened = 0, closed = 0, pagehide;
const live = new Set();
// 删除、升级或外部关闭后必须按需重开，正常读写期间不应反复连接。
function changeVersion() {
  for (const db of live) db.onversionchange();
  assert.equal(live.size, 0);
}
function schedule(stage, resume) {
  calls.push(stage);
  if (stage === stall) paused.push(resume);
  else queueMicrotask(resume);
}

async function untilPaused() {
  for (let i = 0; i < 100 && !paused.length; i++) await delay(2);
  assert.equal(paused.length, 1, "必须停在指定的缓存操作");
  return paused.shift();
}

function fastForward() {
  assert.equal(timers.size, 1);
  [...timers][0]();
}

function transaction() {
  const tx = {
    abort() {
      this.error = new DOMException("aborted", "AbortError");
      this.onabort?.();
    },
    objectStore() {
      function request(stage, action) {
        const result = {};
        schedule(stage, () => {
          // 模拟已排入队列的旧提交、旧中止同时迟到，不真的改动已被中止的缓存。
          if (tx.error) {
            tx.oncomplete();
            tx.onabort();
            return;
          }
          try {
            if (failure === stage) throw new DOMException("mock abort", "AbortError");
            result.result = action();
            tx.oncomplete();
          } catch (error) {
            tx.error = result.error = error;
            if (error.name === "QuotaExceededError") result.onerror?.();
            tx.onabort();
          }
        });
        return result;
      }
      return {
        get: key => request("get", () => structuredClone(cache.get(key))),
        delete: key => request("delete", () => cache.delete(key)),
        put(value, key) {
          return request("put", () => {
            if (failure === "quota") throw new DOMException("mock quota", "QuotaExceededError");
            cache.set(key, structuredClone(value));
          });
        },
      };
    },
  };
  return tx;
}

const context = vm.createContext({
  URL, Uint8Array, TextDecoder, AbortController, performance, location,
  console: {warn: text => warnings.push(text)},
  setTimeout(callback, milliseconds) {
    if (milliseconds !== 6000) return setTimeout(callback, milliseconds < 1000 ? 1 : milliseconds);
    timers.add(callback);
    return callback;
  },
  clearTimeout(token) {
    if (!timers.delete(token)) clearTimeout(token);
  },
  requestAnimationFrame: callback => setTimeout(callback, 0),
  addEventListener(name, listener) {
    assert.equal(name, "pagehide");
    pagehide = listener;
  },
  indexedDB: {
    open(name) {
      assert.equal(name, "xiuxian-content-v1");
      if (failure === "private") throw new DOMException("storage unavailable", "SecurityError");
      const request = {result: {transaction, close() { assert.ok(live.delete(this)); closed++; }}};
      schedule("open", () => {
        if (failure === "blocked") request.onblocked();
        live.add(request.result);
        opened++;
        request.onsuccess();
      });
      return request;
    },
  },
  async fetch(url, {signal}) {
    fetches.set(url, (fetches.get(url) ?? 0) + 1);
    if (url.endsWith("/hold.bin")) {
      await new Promise((_, reject) => signal.addEventListener("abort", () => reject(signal.reason), {once: true}));
    }
    return payloads.has(url) ? new Response(payloads.get(url)) : new Response("missing", {status: 404});
  },
  putInFs(path, bytes) {
    copied.set(path, bytes);
  },
});
vm.runInContext("const engine = { copyToFS: putInFs };", context);
vm.runInContext(source, context);
const api = context.XiuxianWeb.content;
assert.equal(context.crypto, undefined);

async function settled(job) {
  for (let n = 0; n < 250 && !["done", "error"].includes(job.phase); n++) await delay(4);
  assert.ok(["done", "error"].includes(job.phase), "JS 文件任务应结束");
  return job;
}

let handle = 0;
const local = path => new URL(path, location).href;
const digest = bytes => createHash("sha256").update(bytes).digest("hex");
const requestFile = (path, bytes, key = path) => api.startFile(++handle, local(path), key, bytes.length, digest(bytes));

payloads.set(local("content_manifest.json"), '{"format":1,"root":"./content/","packs":{}}');
const manifest = await settled(api.startManifest(++handle, "content_manifest.json", 256));
assert.equal(manifest.phase, "done");
assert.equal(api.resolveRoot(JSON.parse(manifest.text).root, manifest.url), local("content/"));
api.finish(handle);

for (const size of [0, 55, 56, 63, 64, 65, 16385, 262145]) {
  const path = "data/" + size + ".bin";
  const key = "common_pf62_js/1234567890abcdef/" + path;
  const bytes = Uint8Array.from({length: size}, (_, index) => (index * 17 + 12) & 255);
  payloads.set(local(path), bytes);
  const job = await settled(requestFile(path, bytes, key));
  assert.equal(job.phase, "done", job.error);
  assert.equal(job.needsDownload, true);
  assert.equal(job.doneBytes, size);
  api.selectChunk(handle, 0, 128 * 1024);
  assert.deepEqual(job.chunk, bytes.subarray(0, 128 * 1024));
  assert.deepEqual(cache.get(key).bytes, bytes);
  const original = job.bytes.buffer;
  assert.equal(api.copyPack(handle, "/tmp/pf62.pck"), "");
  assert.equal(job.bytes, null);
  assert.equal(job.chunk, null);
  // Godot 模板用 new Uint8Array(buffer) 包装，传 ArrayBuffer 才不会额外复制。
  const copiedBuffer = copied.get("/tmp/pf62.pck");
  assert.equal(copiedBuffer, original);
  assert.deepEqual(new Uint8Array(copiedBuffer), bytes);
  api.finish(handle);
  assert.equal(job.bytes, null);

  const hot = await settled(requestFile(path, bytes, key));
  assert.equal(hot.needsDownload, false);
  assert.equal(hot.phase, "done", hot.error);
  api.finish(handle);
  assert.equal(fetches.get(local(path)), 1);

  if (size > 0) {
    cache.get(key).bytes[0] ^= 255;
    const repaired = await settled(requestFile(path, bytes, key));
    assert.equal(repaired.phase, "done", repaired.error);
    assert.equal(fetches.get(local(path)), 2);
    api.finish(handle);
    cache.delete(key);
    assert.equal((await settled(requestFile(path, bytes, key))).phase, "done");
    assert.equal(fetches.get(local(path)), 3);
    api.finish(handle);
  }
}

const good = Uint8Array.of(128, 128);
payloads.set(local("bad.bin"), Uint8Array.of(1, 2));
assert.match((await settled(requestFile("bad.bin", good))).error, /SHA-256/);
assert.equal(cache.has("bad.bin"), false);
api.finish(handle);
payloads.set(local("long.bin"), Uint8Array.of(1, 2, 3));
assert.match((await settled(requestFile("long.bin", good))).error, /字节数/);
api.finish(handle);
assert.match((await settled(requestFile("missing.bin", good))).error, /HTTP 404/);
assert.equal(fetches.get(local("missing.bin")), 4);
api.finish(handle);

assert.equal(opened, 1);
assert.equal(closed, 0);
changeVersion();
failure = "private";
assert.match((await settled(requestFile("private.bin", good))).error, /SecurityError/);
api.finish(handle);
failure = "";
// 两槽同时等待首次连接，其中一个退出后另一槽仍要完成，意外关闭后应能重新取回。
stall = "open";
const abandoned = requestFile("never.bin", good);
payloads.set(local("shared.bin"), good);
const shared = requestFile("shared.bin", good);
const resume = await untilPaused();
api.finish(handle - 1);
stall = "";
resume();
assert.equal((await settled(shared)).phase, "done");
assert.equal(abandoned.cancelled, true);
assert.equal(fetches.has(local("never.bin")), false);
assert.equal(opened, 2);
api.finish(handle);
const [expired] = live;
expired.close();
expired.onclose();
assert.equal((await settled(requestFile("shared.bin", good))).needsDownload, false);
assert.equal(opened, 3);
api.finish(handle);

// 两个等待者的看门狗回调可能被一次微任务隔开。重试必须共享新连接，不能再次依附旧请求。
changeVersion();
stall = "open";
calls.length = warnings.length = 0;
const openingPair = [requestFile("shared.bin", good), requestFile("shared.bin", good)];
const delayedPair = await untilPaused();
const watch = [...timers];
assert.equal(watch.length, 2);
watch[0]();
await delay(0);
if (timers.has(watch[1])) watch[1]();
await delay(0);
assert.deepEqual(calls, ["open", "open"], "双槽不能再次等待已经超时的开库");
const recoverPair = await untilPaused();
stall = "";
delayedPair();
assert.equal(live.size, 0);
recoverPair();
for (const job of openingPair) assert.equal((await settled(job)).phase, "done");
assert.equal(live.size, 1);
assert.equal(timers.size, 0);
api.finish(handle - 1);
api.finish(handle);

failure = "quota";
calls.length = 0;
payloads.set(local("quota.bin"), good);
assert.match((await settled(requestFile("quota.bin", good))).error, /QuotaExceededError/);
assert.equal(cache.has("quota.bin"), false);
assert.deepEqual(calls, ["get", "put"]);
api.finish(handle);
failure = "";

const cancelled = requestFile("hold.bin", good);
await delay(10);
const controller = cancelled.controller;
assert.ok(controller);
api.finish(handle);
assert.equal(controller.signal.aborted, true);
assert.equal(cache.has("hold.bin"), false);
// 同一操作只重试一次。写缓存超时时复用原来校验过的缓冲，不能重跑下载。
for (const stage of ["open", "get", "delete", "put"]) {
  if (stage === "open") changeVersion();
  const path = stage + ".bin";
  payloads.set(local(path), good);
  if (stage === "delete") cache.set(path, {size: 1});
  const hot = stage === "get" || stage === "open";
  if (hot) cache.set(path, {sha256: digest(good), size: good.length, bytes: good});
  calls.length = warnings.length = 0;
  stall = stage;
  const job = requestFile(path, good);
  const late = await untilPaused();
  fastForward();
  const retry = await untilPaused();
  assert.equal(warnings.length, 1);
  assert.match(warnings[0], /IndexedDB 超时或被阻塞/);
  assert.ok(warnings[0].includes(stage));
  late();
  await delay(0);
  assert.equal(timers.size, 1, "旧回调不能清掉下一次定时器");
  assert.notEqual(job.phase, "done");
  assert.notEqual(job.phase, "error");
  stall = "";
  retry();
  assert.equal((await settled(job)).phase, "done", job.error);
  assert.deepEqual(job.bytes, good);
  assert.equal(fetches.get(local(path)) ?? 0, hot ? 0 : 1);
  assert.equal(calls.filter(v => v === stage).length, 2);
  assert.equal(timers.size, 0);
  api.finish(handle);
}

// 第二次到期仍须保留探针识别的原因，即使 abort() 同步先触发了事务回调。
stall = "put";
calls.length = warnings.length = 0;
payloads.set(local("twice.bin"), good);
const twice = requestFile("twice.bin", good);
for (let n = 0; n < 2; n++) {
  const late = await untilPaused();
  fastForward();
  late();
}
assert.match((await settled(twice)).error, /IndexedDB 超时或被阻塞.*put.*第 2 次/);
assert.deepEqual(calls, ["get", "put", "open", "put"]);
assert.equal(warnings.length, 1);
assert.equal(fetches.get(local("twice.bin")), 1);
assert.equal(cache.has("twice.bin"), false);
assert.ok(api.copyPack(handle, "/tmp/failed.pck"));
api.finish(handle);
stall = "";

// 取消可能发生在超时回调和重试微任务之间，也可能在打开数据库或提交写入期间。
for (const stage of ["open", "get", "delete", "put"]) {
  if (stage === "open") changeVersion();
  const path = "cancel-" + stage + ".bin";
  payloads.set(local(path), good);
  if (stage === "delete") cache.set(path, {size: 1});
  stall = stage;
  calls.length = warnings.length = 0;
  const job = requestFile(path, good);
  const late = await untilPaused();
  const count = calls.length;
  if (stage === "get") fastForward();
  api.finish(handle);
  late();
  await delay(0);
  assert.equal(job.bytes, null);
  assert.equal(calls.length, count);
  assert.equal(warnings.length, 0);
  assert.equal(timers.size, 0);
  assert.equal(fetches.get(local(path)) ?? 0, stage === "put" ? 1 : 0);
  assert.equal(cache.has(path), stage === "delete");
}
stall = "";

// 写操作超时后，在重开数据库期间取消并复用句柄。旧打开请求不能碰到下一轮的缓存。
payloads.set(local("replace.bin"), good);
stall = "put";
const replaced = requestFile("replace.bin", good);
const oldWrite = await untilPaused();
stall = "open";
fastForward();
const oldOpen = await untilPaused();
api.finish(handle);
const replacement = Uint8Array.of(3, 4);
payloads.set(local("replace.bin"), replacement);
stall = "";
const newJob = api.startFile(handle, local("replace.bin"), "replace.bin", replacement.length, digest(replacement));
assert.equal((await settled(newJob)).phase, "done");
const count = calls.length;
oldWrite();
oldOpen();
await delay(0);
assert.equal(calls.length, count);
assert.equal(replaced.bytes, null);
assert.deepEqual(cache.get("replace.bin").bytes, replacement);
assert.equal(fetches.get(local("replace.bin")), 2);
api.finish(handle);

// 真实阻塞和非本模块发起的中止都不能被当成看门狗超时。
for (failure of ["blocked", "get"]) {
  changeVersion();
  calls.length = warnings.length = 0;
  const job = await settled(requestFile("failed.bin", good));
  assert.match(job.error, failure === "blocked" ? /IndexedDB.*open.*阻塞/ : /IndexedDB.*get.*AbortError/);
  assert.deepEqual(calls, failure === "blocked" ? ["open"] : ["open", "get"]);
  assert.equal(warnings.length, 0);
  assert.equal(fetches.has(local("failed.bin")), false);
  api.finish(handle);
}
assert.equal(timers.size, 0);
assert.equal(live.size, 1);
pagehide();
assert.equal(opened, closed);
console.log("PF62 JS PASS 单页复用、共等取消、无痕不可用、升级关闭、意外关闭、退出关闭、SHA-256×8、冷热缓存、缓存修复、长度、哈希、404、配额、取消、copyToFS 参数、缓存四阶段重试与取消、重试上限、迟到回调、真实阻塞与中止");
