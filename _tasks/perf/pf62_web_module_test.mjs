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
let quota = false;

function transaction() {
  const tx = {
    abort() {
      this.error = new DOMException("aborted", "AbortError");
      this.onabort?.();
    },
    objectStore() {
      function request(action) {
        const result = {};
        queueMicrotask(() => {
          try {
            result.result = action();
            tx.oncomplete();
          } catch (error) {
            tx.error = error;
            tx.onabort();
          }
        });
        return result;
      }
      return {
        get: key => request(() => structuredClone(cache.get(key))),
        delete: key => request(() => cache.delete(key)),
        put(value, key) {
          return request(() => {
            if (quota) throw new DOMException("mock quota", "QuotaExceededError");
            cache.set(key, structuredClone(value));
          });
        },
      };
    },
  };
  return tx;
}

const context = vm.createContext({
  URL, Uint8Array, TextDecoder, AbortController, performance, location, clearTimeout,
  setTimeout: (callback, milliseconds) => setTimeout(callback, milliseconds < 1000 ? 1 : milliseconds),
  requestAnimationFrame: callback => setTimeout(callback, 0),
  indexedDB: {
    open(name) {
      assert.equal(name, "xiuxian-content-v1");
      const request = {result: {transaction, close() {}}};
      queueMicrotask(() => request.onsuccess());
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
  assert.equal(api.copyPack(handle, "/tmp/pf62.pck"), "");
  // Godot 模板用 new Uint8Array(buffer) 包装，传 ArrayBuffer 才不会额外复制。
  const copiedBuffer = copied.get("/tmp/pf62.pck");
  assert.equal(copiedBuffer, job.bytes.buffer);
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

quota = true;
payloads.set(local("quota.bin"), good);
assert.match((await settled(requestFile("quota.bin", good))).error, /QuotaExceededError/);
assert.equal(cache.has("quota.bin"), false);
api.finish(handle);

const cancelled = requestFile("hold.bin", good);
await delay(10);
const controller = cancelled.controller;
assert.ok(controller);
api.finish(handle);
assert.equal(controller.signal.aborted, true);
assert.equal(cache.has("hold.bin"), false);
console.log("PF62 JS PASS SHA-256×8、冷热缓存、缓存修复、长度、哈希、404、配额、取消、copyToFS 参数");
