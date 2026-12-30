// 把 wasm 里的异常指令去掉，让 Chromium 92 的 WebView 能实例化锁定模板。
// 引擎只在 FreeType / libpng 等库的 longjmp 上用到异常，正常资源走不到；真走到时会 trap，不会静默出错。
// 用法：node strip_eh.mjs <输入.wasm> <输出.wasm>
import fs from 'node:fs';
const [, , src, dst] = process.argv;
const b = new Uint8Array(fs.readFileSync(src));
let p = 0;
const u = () => { let r = 0, s = 0, c; do { c = b[p++]; r += (c & 127) * 2 ** s; s += 7; } while (c & 128); return r; };
const skip = () => { while (b[p++] & 128); };
const enc = v => { const o = []; do { let c = v % 128; v = Math.floor(v / 128); if (v) c |= 128; o.push(c); } while (v); return o; };
const stat = {};
const hit = k => { stat[k] = (stat[k] || 0) + 1; };

function memarg() { const a = u(); if (a & 64) skip(); skip(); }

// 返回指令起点到终点之间的原字节区间，异常相关的单独改写。
function body(end, out) {
  const locals = p;
  for (let n = u(); n > 0; n--) { skip(); skip(); }
  let keep = locals;             // 尚未输出的原样区间起点
  const flush = to => { if (to > keep) out.push(b.subarray(keep, to)); };
  const stack = [];              // 每层：是否正在丢弃 catch 体
  let drop = 0;                  // >0 表示位于被丢弃的 catch 体内，值为进入时的层数
  const put = bytes => { if (!drop) out.push(Uint8Array.from(bytes)); };
  while (p < end) {
    const at = p, op = b[p++];
    if (op === 0x06) {           // try → block
      const t = p; skip(); hit('try');
      if (!drop) { flush(at); put([0x02]); out.push(b.subarray(t, p)); keep = p; }
      stack.push('try'); continue;
    }
    if (op === 0x07 || op === 0x19) {   // catch / catch_all：丢到配对的 end
      if (op === 0x07) skip(); hit('catch');
      if (!drop) { flush(at); drop = stack.length; }
      continue;
    }
    if (op === 0x18) {           // delegate 同时结束 try
      skip(); hit('delegate'); stack.pop();
      if (!drop) { flush(at); put([0x0b]); keep = p; }
      continue;
    }
    if (op === 0x08 || op === 0x09) {   // throw / rethrow → unreachable
      skip(); hit(op === 8 ? 'throw' : 'rethrow');
      if (!drop) { flush(at); put([0x00]); keep = p; }
      continue;
    }
    if (op === 0x0a || op === 0x1f) throw new Error('新版异常指令，未处理 @' + at);
    if (op === 0x0b) {
      if (drop && drop === stack.length) { drop = 0; keep = at; }
      stack.pop(); continue;     // 最外层 end 时 stack 已空，pop 无影响
    }
    if (op >= 0x02 && op <= 0x04) { skip(); stack.push('b'); continue; }
    if (op === 0x0c || op === 0x0d || op === 0x10 || op === 0x12) { skip(); continue; }
    if (op === 0x0e) { for (let n = u() + 1; n > 0; n--) skip(); continue; }
    if (op === 0x11 || op === 0x13) {   // 表号若用多字节编码，旧内核会当成 reference-types 拒绝
      skip(); const t = p; const table = u();
      if (table !== 0) throw new Error('多表');
      if (p - t > 1) { hit('padded_table'); if (!drop) { flush(t); put([0x00]); keep = p; } }
      continue;
    }
    if (op === 0x1c) { hit('select_t'); for (let n = u(); n > 0; n--) skip(); continue; }
    if (op >= 0x20 && op <= 0x26) { skip(); if (op > 0x24) hit('table.get/set'); continue; }
    if (op >= 0x28 && op <= 0x3e) { memarg(); continue; }
    if (op === 0x3f || op === 0x40) { p++; continue; }
    if (op === 0x41 || op === 0x42) { skip(); continue; }
    if (op === 0x43) { p += 4; continue; }
    if (op === 0x44) { p += 8; continue; }
    if (op === 0xd0 || op === 0xd2) { hit('ref'); skip(); continue; }
    if (op === 0xfc) {
      const s = u();
      if (s <= 7) continue;
      if (s === 8 || s === 10 || s === 12 || s === 14) { skip(); skip(); } else skip();
      if (s >= 12) hit('fc' + s);
      continue;
    }
    if (op === 0xfd) {
      const s = u();
      if (s <= 11 || s === 92 || s === 93) memarg();
      else if (s === 12 || s === 13) p += 16;
      else if (s >= 21 && s <= 34) p++;
      else if (s >= 84 && s <= 91) { memarg(); p++; }
      else if (s >= 256) { hit('relaxed_simd'); }
      continue;
    }
    if (op === 0xfe) { hit('atomic'); const s = u(); if (s === 3) p++; else memarg(); continue; }
    if (op <= 0x01 || op === 0x05 || op === 0x0f || op === 0x1a || op === 0x1b || op === 0xd1 || (op >= 0x45 && op <= 0xc4)) continue;
    throw new Error('未知指令 0x' + op.toString(16) + ' @' + at);
  }
  if (p !== end) throw new Error('函数体边界不符 ' + p + ' ' + end);
  flush(end);
}

const chunks = [b.subarray(0, 8)];
const size = a => a.reduce((n, c) => n + c.length, 0);
const section = (id, parts) => { chunks.push(Uint8Array.from([id, ...enc(size(parts))])); for (const c of parts) chunks.push(c); };
p = 8;
while (p < b.length) {
  const start = p, id = b[p++], len = u(), at = p, end = at + len;
  if (id === 13) { hit('tag_section'); }
  else if (id === 2 || id === 7) {
    // 导入 / 导出里的 tag（类型 4）一并去掉
    const n = u(), keep = [];
    for (let i = 0; i < n; i++) {
      const s = p;
      if (id === 2) { let l = u(); p += l; l = u(); p += l; } else { const l = u(); p += l; }
      const kind = b[p++];
      if (id === 7) skip();
      else if (kind === 0) skip();
      else if (kind === 1) { p++; const f = u(); skip(); if (f & 1) skip(); }
      else if (kind === 2) { const f = u(); skip(); if (f & 1) skip(); }
      else if (kind === 3) p += 2;
      else if (kind === 4) { p++; skip(); }
      else throw new Error('导入类型 ' + kind);
      if (kind === 4) hit(id === 2 ? 'tag_import' : 'tag_export'); else keep.push(b.subarray(s, p));
    }
    section(id, [Uint8Array.from(enc(keep.length)), ...keep]);
  } else if (id === 10) {
    const n = u(), parts = [Uint8Array.from(enc(n))];
    for (let i = 0; i < n; i++) {
      const l = u(), stop = p + l, out = [];
      body(stop, out);
      parts.push(Uint8Array.from(enc(size(out))), ...out);
    }
    section(10, parts);
  } else chunks.push(b.subarray(start, end));
  p = end;
}
fs.writeFileSync(dst, Buffer.concat(chunks));
const made = fs.readFileSync(dst);
console.log(JSON.stringify({ in: b.length, out: made.length, valid: WebAssembly.validate(made), stat }));
