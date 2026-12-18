import { GodotTransport } from "../../../../服务端/xiuxian-server/src/client/godot_transport.ts";
import { startSceneProbe } from "../scene/page.ts";

// 仅供隔离的 Web 导出测试，端口来自本轮本机服，主游戏不允许读取测试开关。
const query = new URLSearchParams(location.search);
const client = query.get("client");
const endpoint = "http://127.0.0.1:" + query.get("port");
const times: number[] = [];
const transport = new GodotTransport({ endpoint }, ms => times.push(ms));
let last = -1, resync = false, done = false, requested = false;
const report = (data: object) => fetch("/sample", { method: "POST", body: JSON.stringify({ client, ...data }) });
// 同一个隔离桥保留原 Web 回归，场景轮次单独由测试服发命令。
Object.assign(window, {
  XiuxianTransport: transport,
  Probe: query.has("scene") && client ? startSceneProbe(client, report) : {
    sample(visible: number, count: number, tick: number, applied: number, readyMs: number, firstMs: number, lastMs: number) {
      if (last === count) return;
      last = count;
      if (visible >= 2 && count > 24 && applied === 1 && !requested) {
        requested = true;
        // A 走页面可见事件分支，B 由 Godot 主动恢复。合成事件不代表手机实际后台调度。
        if (client === "A") queueMicrotask(() => document.dispatchEvent(new Event("visibilitychange")));
        else resync = true;
      }
      const sorted = [...times].sort((a, b) => a - b);
      void report({ visible, count, tick, applied, readyMs, firstMs, lastMs,
        transferP95: sorted[Math.ceil(sorted.length * 0.95) - 1], transferMax: sorted.at(-1) }).then(r => { if (r.status === 202) done = true; });
    },
    resync() { const value = resync; resync = false; return value; },
    done() { return done; },
    left() { void report({ left: true }); },
  },
});
window.addEventListener("error", e => void report({ error: e.message }));
