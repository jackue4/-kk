import { GodotTransport } from "../../../../服务端/xiuxian-server/src/client/godot_transport.ts";
import { RECONNECT_SECONDS } from "../../../../服务端/xiuxian-server/src/shared/constants.ts";
import { joinOptions } from "../../../../服务端/xiuxian-server/src/shared/identity.ts";

type Receiver = (kind: string, json: string, positions: Uint8Array) => void;
const empty = new Uint8Array();

function useInvitation(endpoint: string, ticket: string) {
  let listener: Receiver | undefined;
  let link: GodotTransport | undefined;
  let revision = 0;
  let retry: ReturnType<typeof setTimeout> | undefined;

  return {
    start(receive: Receiver) {
      if (listener || typeof receive !== "function") return false;
      listener = receive;
      const current = ++revision;
      const deadline = performance.now() + RECONNECT_SECONDS * 1000 + 5000;
      const status = (state: string) => receive("state", JSON.stringify({ state }), empty);
      const fail = (reason: string) => {
        status("closed");
        receive("error", JSON.stringify({ message: reason }), empty);
      };
      const start = () => {
        if (current !== revision) return;
        // 票据只用于隔离服定位测试身份，账号和余额仍由服务端分配。
        const join = { ...joinOptions(), debugPlayer: ticket };
        const bridge = link = new GodotTransport({ endpoint, join });
        let ready = false;
        bridge.start((kind, json, positions) => {
          if (current !== revision || bridge !== link) return;
          if (kind === "state") {
            const state = JSON.parse(json).state;
            ready = ready || state === "ready";
            if (!ready && state === "closed") return;
          }
          if (kind === "error" && !ready) {
            const message = String(JSON.parse(json).message);
            // 旧页若没能主动离开，等现有短断线租约结束再按同票据入房。
            if (performance.now() < deadline && /duplicate player seat|LEASE_BUSY|room ended \(4409\)/.test(message)) {
              bridge.leave();
              status("reconnecting");
              retry = setTimeout(start, 750);
            } else {
              fail(message);
            }
            return;
          }
          receive(kind, json, positions);
        });
      };
      status("connecting");
      void fetch("/manual-seat/" + ticket, { method: "POST" }).then(response => {
        if (current !== revision) return;
        if (response.ok) start();
        else fail("本次调试链接无效");
      }).catch(error => { if (current === revision) fail(String(error)); });
      return true;
    },
    applied(round: number) { return link?.applied(round) ?? false; },
    switchScene(...args: Parameters<GodotTransport["switchScene"]>) { return link?.switchScene(...args) ?? false; },
    // 本机 Web 复用宿主的地图版本恢复入口，避免两端协议分叉。
    resync(...args: Parameters<GodotTransport["resync"]>) { return link?.resync(...args) ?? false; },
    // 只转交掉落号，认领资格由房间校验。
    pick(round: number, id: string) { return link?.pick(round, id) ?? false; },
    bag(...args: Parameters<GodotTransport["bag"]>) { return link?.bag(...args) ?? false; },
    // 野外图的状态、招式和奖励申报，轮次与长度由共享桥核对。
    relay(round: number, text: string) { return link?.relay(round, text) ?? false; },
    claim(round: number, text: string) { return link?.claim(round, text) ?? false; },
    accountAction(text: string) { return link?.accountAction(text) ?? false; },
    // 模拟测试复用真实宿主采用的采样接口，避免另建移动协议。
    stageMotion(...args: Parameters<GodotTransport["stageMotion"]>) { return link?.stageMotion(...args) ?? false; },
    // 宿主页只代理意图，当前席位和恢复轮次仍由共享桥校验。
    stageCombat(...args: Parameters<GodotTransport["stageCombat"]>) { return link?.stageCombat(...args) ?? false; },
    leave() {
      revision++;
      clearTimeout(retry);
      link?.leave();
      link = undefined;
      listener = undefined;
    },
  };
}

const query = new URLSearchParams(location.search);
const port = Number(query.get("port"));
const client = query.get("client");
const ticket = query.get("seat");

// 注入只属于隔离导出，普通 Godot 页面由平台 Bridge v2 提供房间。
if (location.hostname === "127.0.0.1" && query.get("pf42a4-debug") === "1" &&
    Number.isSafeInteger(port) && port > 0 && port <= 65535 && (client === "A" || client === "B")) {
  let command = "";
  let polling = false;
  let leaving = false;
  const endpoint = "http://127.0.0.1:" + port;
  // 按浏览器渲染帧合并同帧多包的同步转交与解码，加上隔离工程测到的插值开销。
  const samples: number[] = [];
  // 将峰值与对象规模一并上报，避免把建模尖峰误归到连续插值。
  const spikes: number[][] = [];
  let pose = 0, peakPose = 0, peakCombined = 0;
  // 区分转交与表现峰值，定位首包生成和后续插值是否挤在同一帧。
  // 区分单次同步阻塞和浏览器一帧积压多包。
  let packetMax = 0, packets = 0, burst = 0;
  let work = 0, forwarding = 0, interpolation = 0, peakTransfer = 0, peakActors = 0;
  // 浏览器退后台时可能暂停绘制但继续收包。分开记录单包和整帧峰值，避免把积压算成单次转交。
  let resumed = -Infinity, scene = "boot", crossing = false, worstPacket = 0;
  const windows = new Map<string, { frames: number; over: number; max: number; one: number; burst: number; scene: string }>();
  document.addEventListener("visibilitychange", () => {
    crossing = true;
    if (!document.hidden) resumed = performance.now();
  });
  function flush() {
    if (work > 0) {
      const phase = document.hidden ? "hidden" : crossing || performance.now() - resumed < 1000 ? "resume" : "front";
      let bucket = windows.get(phase);
      if (!bucket) {
        bucket = { frames: 0, over: 0, max: 0, one: 0, burst: 0, scene: "" };
        windows.set(phase, bucket);
      }
      bucket.frames++;
      if (work > 1.5) bucket.over++;
      if (work > bucket.max) { bucket.max = work; bucket.scene = scene; }
      bucket.one = Math.max(bucket.one, worstPacket);
      bucket.burst = Math.max(bucket.burst, packets);
    }
    crossing = false;
    worstPacket = 0;
    if (work > 0) samples.push(work);
    burst = Math.max(burst, packets);
    packets = 0;
    peakTransfer = Math.max(peakTransfer, forwarding);
    peakActors = Math.max(peakActors, interpolation);
    peakPose = Math.max(peakPose, pose);
    peakCombined = Math.max(peakCombined, pose + work);
    work = forwarding = interpolation = pose = 0;
    if (!leaving) requestAnimationFrame(flush);
  }
  requestAnimationFrame(flush);
  // 单个网络帧超过预算时，区分桥前的确认与编码、进入引擎后的同步处理。只保留尺寸和耗时，
  // 不采集原包内容或账号，回环探针以外不安装观察器。两段都是墙钟，不能由此断言消耗了等长 CPU。
  const slow: { at: number; scene: string; total: number; engine: number; header: number; bytes: number }[] = [];
  let engine = 0, header = 0, bytes = 0;
  const transport = ticket && /^[0-9a-f]{32}$/.test(ticket) ? useInvitation(endpoint, ticket) : new GodotTransport({ endpoint }, ms => {
    packets++;
    worstPacket = Math.max(worstPacket, ms);
    packetMax = Math.max(packetMax, ms);
    work += ms;
    forwarding += ms;
    if (ms > 1.5 && (slow.length < 8 || slow[7].total < ms)) {
      slow.push({ at: Math.round(performance.now()), scene, total: ms, engine, header, bytes });
      slow.sort((a, b) => b.total - a.total);
      if (slow.length > 8) slow.pop();
    }
  });
  if (transport instanceof GodotTransport) {
    const start = transport.start.bind(transport);
    transport.start = (receiver: Receiver) => start((kind, json, data) => {
      if (kind !== "frame") return receiver(kind, json, data);
      header = json.length;
      bytes = data.byteLength;
      const begin = performance.now();
      receiver(kind, json, data);
      engine = performance.now() - begin;
    });
  }
  const report = (row: object) => fetch("/sample", { method: "POST", body: JSON.stringify({ client, ...row }) });
  Object.assign(window, {
    XiuxianTransport: transport,
    XiuxianMainProbe: {
      // 仅隔离构建的回环探针决定验证路线，正式房间始终以服务端确认的地图为准。
      tower: query.get("pf37") === "tokyo",
      // 仅本机隔离页选择旧金山按键路线，进图等级、版本和搜撤仍由房间确认。
      sfgate: query.get("pf37") === "sfgate",
      // 纽约只验观光导航，不借用东京路线的战斗和撤离前提。
      nyc: query.get("pf37") === "nyc",
      // 涩谷导航专项只改变隔离探针的输入路线，房间仍核对真实账号与地图版本。
      shibuya: query.get("pf37") === "shibuya",
      presentation(usec: number) { pose += usec / 1000; },
      interpolation(usec: number, tags: number, nodes: number) {
        work += usec / 1000;
        interpolation += usec / 1000;
        if (work > 1.5 && spikes.length < 12) spikes.push([samples.length, forwarding, usec, tags, nodes]);
      },
      next() { const next = command; command = ""; return next; },
      event(json: string) {
        const row = JSON.parse(json);
        // 只用当前场景和加载状态定位峰值，不记录账号或连接参数。
        if (row.event === "snapshot") scene = String(row.map) + "/" + row.state + (row.ready ? "/ready" : "/loading");
        leaving = row.event === "left";
        if (row.event === "searched" || leaving) {
          samples.sort((a, b) => a - b);
          row.netMs = { n: samples.length, p50: samples[Math.floor(samples.length / 2)],
            p95: samples[Math.floor(samples.length * 0.95)], max: samples.at(-1), peakTransfer, packetMax, burst, peakActors, peakPose, peakCombined, spikes, slow, windows: Object.fromEntries(windows), over: samples.filter(t => t > 1.5).length };
        }
        void report(row);
      },
    },
  });
  setInterval(async () => {
    if (polling || command || leaving) return;
    polling = true;
    try { command = await (await fetch("/control/" + client, { cache: "no-store" })).text(); }
    catch (error) { void report({ event: "error", message: String(error) }); }
    finally { polling = false; }
  }, 100);
  window.addEventListener("pagehide", () => transport.leave());
  window.addEventListener("error", event => void report({ event: "error", message: event.message }));
}
