// PF-60：sha256.js 正确性和速度自检。用法：node 游戏源码/_tasks/content_pack/web_probe/sha256_test.mjs
import { createHash, randomBytes } from "node:crypto";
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
