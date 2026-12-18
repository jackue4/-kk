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

  function transaction(mode, action) {
    return new Promise((resolve, reject) => {
      let db, tx, finished = false;
      function finish(error, value) {
        if (finished) return;
        finished = true;
        clearTimeout(timer);
        if (db) db.close();
        if (error) reject(error);
        else resolve(value);
      }
      const timer = setTimeout(() => {
        if (tx) {
          try { tx.abort(); } catch {}
        }
        finish(new Error("IndexedDB 超时或被阻塞"));
      }, storageTimeoutMs);
      let open;
      try { open = indexedDB.open(dbName, 1); }
      catch (error) { finish(error); return; }
      open.onupgradeneeded = () => open.result.createObjectStore(storeName);
      open.onerror = () => finish(open.error);
      open.onblocked = () => finish(new Error("IndexedDB 打开被其他页面阻塞"));
      open.onsuccess = () => {
        db = open.result;
        if (finished) { db.close(); return; }
        db.onversionchange = () => db.close();
        try {
          tx = db.transaction(storeName, mode);
          const request = action(tx.objectStore(storeName));
          tx.oncomplete = () => finish(null, request.result);
          tx.onabort = () => finish(tx.error || request.error || new Error("IndexedDB 事务中止"));
        } catch (error) { finish(error); }
      };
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

  function verify(job, bytes, size, expected) {
    if (!(bytes instanceof Uint8Array) || bytes.length !== size || job.cancelled) return false;
    job.phase = "verify";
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
        const get = await transaction("readonly", store => store.get(key));
        if (job.cancelled) return;
        if (get && get.sha256 === sha && get.size === size && await verify(job, get.bytes, size, sha)) {
          job.bytes = get.bytes;
          return;
        }
        if (job.cancelled) return;
        if (get !== undefined) await transaction("readwrite", store => store.delete(key));
        if (job.cancelled) return;
        job.needsDownload = true;
        job.phase = "download";
        const result = await fetchBytes(url, job, size, true);
        if (job.cancelled) return;
        if (!await verify(job, result.bytes, size, sha)) throw new Error("SHA-256 与清单不符");
        if (job.cancelled) return;
        // 等事务提交才宣告成功，配额不足时由上层给出失败原因，避免把未落盘的文件记成缓存命中。
        await transaction("readwrite", store => store.put({sha256: sha, size, bytes: result.bytes}, key));
        if (!job.cancelled) job.bytes = result.bytes;
      });
    },
    finish(handle) {
      const job = jobs.get(handle);
      if (!job) return;
      job.cancelled = true;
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
        return "";
      } catch (error) { return errorText(error); }
    },
  };
})();
"""
