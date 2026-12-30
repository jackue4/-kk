extends RefCounted
## 内嵌独立 JS 模块，因为当前导出预设不保证把裸 .js 放进首包。
## 挂在共享 XiuxianWeb 命名空间，以便 PF-42 能接入同一宿主并提供引擎对象。

const SOURCE: String = """
(() => {
  const host = globalThis.XiuxianWeb ??= {};
  if (host.content) return;

  // 复用 PF-60 已对照标准向量的增量实现，因为局域网 HTTP 没有 crypto.subtle。
  const K = new Int32Array([
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2]);

  function createSha256() {
    const H = new Int32Array([0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]);
    const W = new Int32Array(64);
    const buf = new Uint8Array(64);
    let bufLen = 0;
    let total = 0;

    function block(src, off) {
      for (let i = 0; i < 16; i++) {
        const j = off + i * 4;
        W[i] = (src[j] << 24) | (src[j + 1] << 16) | (src[j + 2] << 8) | src[j + 3];
      }
      for (let i = 16; i < 64; i++) {
        const w15 = W[i - 15], w2 = W[i - 2];
        const s0 = ((w15 >>> 7) | (w15 << 25)) ^ ((w15 >>> 18) | (w15 << 14)) ^ (w15 >>> 3);
        const s1 = ((w2 >>> 17) | (w2 << 15)) ^ ((w2 >>> 19) | (w2 << 13)) ^ (w2 >>> 10);
        W[i] = (W[i - 16] + s0 + W[i - 7] + s1) | 0;
      }
      let a = H[0], b = H[1], c = H[2], d = H[3], e = H[4], f = H[5], g = H[6], h = H[7];
      for (let i = 0; i < 64; i++) {
        const S1 = ((e >>> 6) | (e << 26)) ^ ((e >>> 11) | (e << 21)) ^ ((e >>> 25) | (e << 7));
        const ch = (e & f) ^ (~e & g);
        const t1 = (h + S1 + ch + K[i] + W[i]) | 0;
        const S0 = ((a >>> 2) | (a << 30)) ^ ((a >>> 13) | (a << 19)) ^ ((a >>> 22) | (a << 10));
        const mj = (a & b) ^ (a & c) ^ (b & c);
        const t2 = (S0 + mj) | 0;
        h = g; g = f; f = e; e = (d + t1) | 0; d = c; c = b; b = a; a = (t1 + t2) | 0;
      }
      H[0] = (H[0] + a) | 0; H[1] = (H[1] + b) | 0; H[2] = (H[2] + c) | 0; H[3] = (H[3] + d) | 0;
      H[4] = (H[4] + e) | 0; H[5] = (H[5] + f) | 0; H[6] = (H[6] + g) | 0; H[7] = (H[7] + h) | 0;
    }

    return {
      update(u8) {
        let i = 0;
        total += u8.length;
        if (bufLen) {
          while (bufLen < 64 && i < u8.length) buf[bufLen++] = u8[i++];
          if (bufLen === 64) { block(buf, 0); bufLen = 0; }
        }
        for (; i + 64 <= u8.length; i += 64) block(u8, i);
        while (i < u8.length) buf[bufLen++] = u8[i++];
        return this;
      },
      hex() {
        const bits = total * 8;
        const pad = new Uint8Array(((bufLen < 56) ? 56 : 120) - bufLen + 8);
        pad[0] = 0x80;
        const hi = Math.floor(bits / 0x100000000), lo = bits >>> 0;
        const n = pad.length;
        pad[n - 8] = hi >>> 24; pad[n - 7] = hi >>> 16; pad[n - 6] = hi >>> 8; pad[n - 5] = hi;
        pad[n - 4] = lo >>> 24; pad[n - 3] = lo >>> 16; pad[n - 2] = lo >>> 8; pad[n - 1] = lo;
        total -= pad.length; // update() 会把填充也计进 total，这里先扣掉
        this.update(pad);
        let s = "";
        for (let i = 0; i < 8; i++) s += (H[i] >>> 0).toString(16).padStart(8, "0");
        return s;
      },
    };
  }

  const dbName = "xiuxian-content-v1";
  const storeName = "files";
  const attempts = 4;
  const timeoutMs = 45000;
  const storageTimeoutMs = 6000;
  const hashes = [];
  const jobs = new Map();

  function errorText(error) {
    return error?.name ? error.name + ": " + error.message : String(error);
  }

  // 黑鲨上短时卡顿会触发本模块的六秒看门狗。只有这个定时器能触发一次重试，
  // 浏览器自己的中止、配额不足和跨页面阻塞仍直接失败，不能把失败的写入当成命中。
  class StorageTimeout extends Error {}

  async function transaction(job, operation, action) {
    try {
      return await storageAttempt(job, operation, action, 1);
    } catch (error) {
      if (job.cancelled || !(error instanceof StorageTimeout)) throw error;
      console.warn("[content] " + error.message + "，重试一次");
      return storageAttempt(job, operation, action, 2);
    }
  }

  // 两槽首次读取也应只开一次库。每个文件独立事务和计时，取消一个请求不能关闭另一槽的连接。
  let connection = null, opening = null;
  function retire(db) {
    if (connection !== db || !db) return;
    connection = null;
    db.close();
  }

  function acquire(ready) {
    if (connection) { ready(null, connection); return; }
    if (!opening) {
      const open = indexedDB.open(dbName, 1);
      const waiting = opening = new Set();
      function publish(error, db) {
        // 均已超时或取消的轮次不可重新发布旧连接，也不能清掉下一轮首次打开的等待者。
        if (opening !== waiting) { db?.close(); return; }
        opening = null;
        if (db) {
          connection = db;
          db.onversionchange = () => retire(db);
          db.onclose = () => { if (connection === db) connection = null; };
        }
        for (const listener of waiting) listener(error, db);
        waiting.clear();
      }
      open.onupgradeneeded = () => {
        // 打开请求不能直接撤销，过期后若仍收到升级事件，不能留下一个没有对象仓的新库。
        if (opening !== waiting) { open.transaction.abort(); return; }
        open.result.createObjectStore(storeName);
      };
      open.onerror = () => publish(open.error);
      open.onblocked = () => publish(new Error("打开被其他页面阻塞"));
      open.onsuccess = () => publish(null, open.result);
    }
    opening.add(ready);
  }

  // 进入浏览器的页面缓存时也要让其他页面能够删库。返回本页后的第一次事务再按需打开。
  globalThis.addEventListener?.("pagehide", () => retire(connection));

  function storageAttempt(job, operation, action, attempt) {
    return new Promise((resolve, reject) => {
      let db, tx, finished = false;
      let stage = "open→" + operation;
      function finish(error, value, abort = false) {
        if (finished) return;
        // 先封住回调再中止。同步或迟到的 AbortError 都不能抢走超时原因或影响下一次尝试。
        finished = true;
        clearTimeout(timer);
        job.cancelStorage = null;
        if (abort && tx) {
          try { tx.abort(); } catch {}
        }
        if (opening?.delete(ready)) {
          // 双槽共享一次开库。旧请求超时后先断开整组再通知，避免第一次重试重新排到同一旧请求上。
          if (error instanceof StorageTimeout) {
            const stalled = opening;
            opening = null;
            for (const listener of stalled) listener(error);
            stalled.clear();
          } else if (!opening.size) opening = null;
        }
        // 仅超时或失效的连接需要退役。事务中止或配额不足按原原因上报，不能整页反复重试。
        if (error instanceof StorageTimeout || error?.name === "InvalidStateError") retire(db);
        if (!error) resolve(value);
        else if (error instanceof StorageTimeout) reject(error);
        else reject(new Error("IndexedDB " + stage + "（第 " + attempt + " 次）" + errorText(error)));
      }
      const timer = setTimeout(() => {
        finish(new StorageTimeout("IndexedDB 超时或被阻塞（" + stage + "，第 " + attempt + " 次）"), null, true);
      }, storageTimeoutMs);
      job.cancelStorage = () => finish(new Error("内容请求已取消"), null, true);
      function ready(error, opened) {
        if (error) { finish(error); return; }
        db = opened;
        stage = operation;
        try {
          tx = db.transaction(storeName, operation === "get" ? "readonly" : "readwrite");
          const request = action(tx.objectStore(storeName));
          // 写入是否成功以提交为准。配额错误可能先到请求再到事务，不能让期间的定时器误发重试。
          request.onerror = () => finish(request.error);
          tx.oncomplete = () => { if (!finished) finish(null, request.result); };
          tx.onabort = () => {
            if (!finished) finish(tx.error || request.error || new Error("事务中止"));
          };
        } catch (error) { finish(error, null, true); }
      }
      try { acquire(ready); }
      catch (error) { finish(error); }
    });
  }

  function runHashes() {
    // 每次 rAF 共用这一段预算，避免并发校验各自扫完整文件造成长帧。
    const deadline = performance.now() + 0.6;
    do {
      const item = hashes.shift();
      if (item.job.cancelled) { item.resolve(false); continue; }
      const end = Math.min(item.offset + 16 * 1024, item.bytes.length);
      item.hash.update(item.bytes.subarray(item.offset, end));
      item.offset = end;
      if (end === item.bytes.length) item.resolve(item.hash.hex() === item.expected);
      else hashes.push(item);
    } while (hashes.length && performance.now() < deadline);
    if (hashes.length) requestAnimationFrame(runHashes);
  }

  // 浏览器可能为异步摘要保存输入快照。两槽下载共用一条摘要队列，避免同时复制两份大文件。
  // 直接传实际视图，既不预先复制整块，也不能把切片前后的其他字节计入摘要。
  let digestTail = Promise.resolve();
  async function verify(job, bytes, size, expected) {
    if (!(bytes instanceof Uint8Array) || bytes.length !== size || job.cancelled) return false;
    job.phase = "verify";
    if (globalThis.isSecureContext) {
      try {
        const subtle = globalThis.crypto?.subtle;
        if (typeof subtle?.digest === "function") {
          const result = digestTail.then(async () => {
            if (job.cancelled) return false;
            const digest = await subtle.digest("SHA-256", bytes);
            // 原生摘要不能撤销，迟到结果不能发布给已取消或复用句柄的新一轮。
            return !job.cancelled && Array.from(new Uint8Array(digest),
              x => x.toString(16).padStart(2, "0")).join("") === expected;
          });
          digestTail = result.then(() => {}, () => {});
          return await result;
        }
      } catch {
        // 宿主可能拒绝访问或执行 Web Crypto。仅能力失败时改用分帧算法，摘要不一致直接拒绝。
        if (job.cancelled) return false;
      }
    }
    return new Promise(resolve => {
      if (!hashes.length) requestAnimationFrame(runHashes);
      hashes.push({job, bytes, expected, resolve, offset: 0, hash: createSha256()});
    });
  }

  async function fetchBytes(url, job, capacity, fixedSize) {
    let last;
    for (let attempt = 0; attempt < attempts && !job.cancelled; attempt++) {
      const controller = new AbortController();
      job.controller = controller;
      const timer = setTimeout(() => controller.abort(), timeoutMs);
      try {
        const response = await fetch(url, {
          signal: controller.signal, cache: "no-store", credentials: "same-origin",
        });
        if (!response.ok) throw new Error("HTTP " + response.status);
        if (!response.body) throw new Error("响应缺少字节流");
        const bytes = new Uint8Array(capacity);
        const reader = response.body.getReader();
        let offset = 0;
        for (;;) {
          const part = await reader.read();
          if (part.done) break;
          if (part.value.length + offset > capacity) {
            const error = new Error("字节数超出清单或大小上限");
            error.integrity = true;
            throw error;
          }
          bytes.set(part.value, offset);
          offset += part.value.length;
          // 重试期间按同一文件的最高进度计数，避免重复字节把进度推过总量。
          job.doneBytes = Math.max(job.doneBytes, offset);
        }
        if (fixedSize && offset !== capacity) {
          const error = new Error("字节数与清单不符");
          error.integrity = true;
          throw error;
        }
        return {bytes: bytes.subarray(0, offset), url: response.url || url};
      } catch (error) {
        last = controller.signal.aborted ? new Error("请求超时或取消") : error;
        controller.abort();
        if (error.integrity || job.cancelled) throw last;
      } finally {
        clearTimeout(timer);
        job.controller = null;
      }
      if (attempt + 1 < attempts) await new Promise(resolve => setTimeout(resolve, 250 * 2 ** attempt));
    }
    throw new Error(errorText(last) + "（重试已用完）");
  }

  function start(handle, work) {
    const job = {phase: "check", doneBytes: 0, needsDownload: false, error: "", cancelled: false};
    jobs.set(handle, job);
    work(job).then(() => {
      if (!job.cancelled) job.phase = "done";
    }).catch(error => {
      if (!job.cancelled) {
        job.error = errorText(error);
        job.phase = "error";
      }
    });
    return job;
  }

  function httpUrl(url, base) {
    const result = new URL(url, base);
    if (result.protocol !== "http:" && result.protocol !== "https:") throw new Error("内容地址须使用 HTTP(S)");
    return result.href;
  }

  host.content = {
    startManifest(handle, fallback, limit) {
      return start(handle, async job => {
        const url = httpUrl(host.contentConfig?.manifest || fallback, location.href);
        const result = await fetchBytes(url, job, limit, false);
        job.text = new TextDecoder("utf-8", {fatal: true}).decode(result.bytes);
        job.url = result.url;
        job.rootOverride = host.contentConfig?.root || "";
      });
    },
    resolveRoot(root, url) {
      try { return httpUrl(root, url); }
      catch { return ""; }
    },
    startFile(handle, url, key, size, sha) {
      return start(handle, async job => {
        const get = await transaction(job, "get", store => store.get(key));
        if (job.cancelled) return;
        if (get && get.sha256 === sha && get.size === size && await verify(job, get.bytes, size, sha)) {
          // 校验完成的微任务可能晚于释放，不能重新挂住已清掉的大数组。
          if (!job.cancelled) job.bytes = get.bytes;
          return;
        }
        if (job.cancelled) return;
        if (get !== undefined) await transaction(job, "delete", store => store.delete(key));
        if (job.cancelled) return;
        job.needsDownload = true;
        job.phase = "download";
        const result = await fetchBytes(url, job, size, true);
        if (job.cancelled) return;
        if (!await verify(job, result.bytes, size, sha)) throw new Error("SHA-256 与清单不符");
        if (job.cancelled) return;
        // 等事务提交才宣告成功，配额不足时由上层给出失败原因，避免把未落盘的文件记成缓存命中。
        await transaction(job, "put", store => store.put({sha256: sha, size, bytes: result.bytes}, key));
        if (!job.cancelled) job.bytes = result.bytes;
      });
    },
    finish(handle) {
      const job = jobs.get(handle);
      if (!job) return;
      job.cancelled = true;
      // 释放时连同缓存等待一起结束，避免迟到的打开回调继续发读写或下载。
      job.cancelStorage?.();
      job.controller?.abort();
      job.bytes = null;
      job.chunk = null;
      jobs.delete(handle);
    },
    selectChunk(handle, offset, length) {
      const job = jobs.get(handle);
      job.chunk = job.bytes.subarray(offset, offset + length);
    },
    copyPack(handle, path) {
      try {
        // PCK 和需要 seek 的数据共用内存文件系统，避免数据先整份复制到 wasm。
        // 默认 Godot 壳的 engine 是全局词法变量。自定义壳可通过共享命名空间提供实例。
        const instance = host.engine ?? (typeof engine === "undefined" ? null : engine);
        if (!instance?.copyToFS) throw new Error("找不到 engine.copyToFS");
        const job = jobs.get(handle);
        // 取消、校验或缓存写入期间都不能发布文件路径，防止读到半份内容。
        if (job?.phase !== "done" || !job.bytes) throw new Error("内容文件尚未校验完毕");
        const bytes = job.bytes;
        // 模板会 new Uint8Array(buffer)，传完整 ArrayBuffer 可以省掉一份整包临时副本。
        const buffer = bytes.byteOffset === 0 && bytes.byteLength === bytes.buffer.byteLength
          ? bytes.buffer : bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
        instance.copyToFS(path, buffer);
        // 内存文件已接管内容。挂载还要等待下一帧，此时无需继续持有下载缓冲和切片。
        job.bytes = job.chunk = null;
        return "";
      } catch (error) { return errorText(error); }
    },
  };
})();
"""
