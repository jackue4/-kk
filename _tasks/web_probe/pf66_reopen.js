// 仅由独立脚本向本机隔离页注入。冷页必须亲见目标不存在并由游戏新写，热页才允许改这个测试条目。
(function (cfg) {
  "use strict";
  const page = Number(new URLSearchParams(location.search).get("g"));
  if (location.hostname !== "127.0.0.1" || location.protocol !== "http:" || !location.port ||
      location.pathname !== "/route_probe.html" || window.top !== window || page !== cfg.page) return;
  const db = "xiuxian-content-v1", store = "files", marker = "pf66-test-" + cfg.nonce;
  const events = [], hashes = [];
  const previous = sessionStorage.getItem(marker);
  const report = {page, origin:location.origin, epoch:performance.timeOrigin, previous, events};
  const expected = new Set(cfg.keys);
  const matching = v => v && v.sha256 === cfg.sha && v.size === cfg.size &&
          v.bytes instanceof Uint8Array && v.bytes.length === cfg.size;
  let saved, entered = false, back = false, lost = document.hidden;
  document.addEventListener("visibilitychange", () => { if (document.hidden) lost = true; });
  function check(ok, why) { if (!ok) throw Error(why); }

  // 原 pf66_observer 只记 get 完成；此处区分缺失和命中，只认已经提交的写事务。用原请求值，不另扫库。
  for (const op of ["get","put","delete"]) {
    const proto = IDBObjectStore.prototype, fn = proto[op];
    proto[op] = function() {
      const req = fn.apply(this, arguments), tx = this.transaction;
      const key = arguments[op === "put" ? 1 : 0];
      if (this.name !== store || tx.db.name !== db || !expected.has(key)) return req;
      const note = {op, key, committed:false};
      events.push(note);
      tx.addEventListener("complete", () => { note.committed = true; });
      const value = arguments[0];
      req.addEventListener("success", () => {
        note.ok = true;
        if (op === "delete") return;
        const rec = op === "get" ? req.result : value;
        note.present = rec !== undefined;
        if (!note.present) return;
        note.size = rec.bytes instanceof Uint8Array ? rec.bytes.length : -1;
        if (key !== cfg.key) return;
        note.meta = matching(rec);
        if (!note.meta) return;
        // 仅对约 30 KiB 的单个目标做独立摘要，验证损坏发生在字节而非版本、长度或元数据。
        const bytes = rec.bytes.slice();
        if (op === "get" && page === 1 && cfg.damage) saved = bytes;
        hashes.push(crypto.subtle.digest("SHA-256", bytes).then(hash => {
          note.hash = Array.from(new Uint8Array(hash), b => b.toString(16).padStart(2,"0")).join("");
        }));
      });
      return req;
    };
  }

  function damageOne() {
    // 只用等值游标复查刚才亲见的那条，禁止扫库、升级、建库、删库或清站点数据。
    return new Promise((resolve,reject) => {
      const open = indexedDB.open(db, 1);
      open.onupgradeneeded = () => open.transaction.abort();
      open.onblocked = open.onerror = () => reject(Error("测试条目所在库不可用"));
      open.onsuccess = () => {
        const conn = open.result;
        try {
          const tx = conn.transaction(store, "readwrite");
          conn.close();
          let updated = false;
          tx.onabort = () => reject(Error("目标不符或写入中止"));
          tx.oncomplete = () => updated ? resolve() : reject(Error("未完成测试写入"));
          const req = tx.objectStore(store).openCursor(IDBKeyRange.only(cfg.key));
          req.onsuccess = () => {
            const c = req.result, v = c && c.value;
            if (!c || c.key !== cfg.key || !matching(v) || !saved || !saved.every((b,i) => b === v.bytes[i])) {
              tx.abort();
              return;
            }
            v.bytes[0] ^= 1;
            c.update(v).onsuccess = () => { updated = true; };
          };
        } catch (e) { conn.close(); reject(e); }
      };
    });
  }

  async function finish(r) {
    report.lost = lost;
    check(r.ok && entered && back && !lost && !document.hidden, "页面或路线未完整");
    check(previous === (page ? String(page) : null), "未接续本轮隔离页");
    await Promise.all(hashes);
    check(events.every(e => e.ok && e.committed), "事务未提交");
    for (const key of cfg.keys) {
      const a = events.filter(e => e.key === key);
      const bad = page === 2 && key === cfg.key;
      const order = page === 0 ? "get,put" : bad ? "get,delete,put" : "get";
      check(a.map(e => e.op).join(",") === order && a[0].present === (page > 0), "读取或回填顺序异常");
      if (key === cfg.key) {
        const last = a[a.length-1];
        check(last.meta && last.hash === cfg.sha, "有效测试条目摘要不符");
        if (bad) check(a[0].meta && a[0].hash === cfg.broken, "损坏未复现");
      }
    }
    if (page === 1 && cfg.damage) {
      check(sessionStorage.getItem(marker) === "1" && !lost, "本次冷页证据缺失");
      await damageOne();
      report.changed = cfg.key;
    }
    sessionStorage.setItem(marker, String(page+1));
    report.ok = true;
  }

  const send = window.__pfRoutePost;
  window.__pfRoutePost = r => {
    if (r.seg === "city.enter1") entered = r.ok === true;
    if (r.seg === "city.back1") back = true;
    if (r.seg !== "done") return send(r);
    // 等写事务成功才让原路线跳页，避免跳页取消写入。出错也把真实原因和原始事件发给主控。
    finish(r).catch(e => { report.error=String(e); }).finally(() => send({...r, reopen:report}));
  };
})(__PF66_CONFIG__);
