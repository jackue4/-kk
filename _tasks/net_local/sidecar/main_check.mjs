import assert from "node:assert/strict";
import { spawn, execFile } from "node:child_process";
import { promisify } from "node:util";
import { randomBytes } from "node:crypto";
import { createServer } from "node:http";
import { createReadStream, existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { createInterface } from "node:readline";
import { setTimeout as wait } from "node:timers/promises";
import { fileURLToPath, pathToFileURL } from "node:url";
import { serverRequire, serverRoot } from "./dependencies.mjs";

// 传承只走隔离桌面房，沿用涩谷内容包与同一套入口，避免落到默认大厅路线。
const inheritArg = process.argv.find(v => v.startsWith("--inherit="));
// 本卡有独立的出伤与次数判据，沿用传承入口，不扩大原十套接管路线的断言范围。
const pf20Ids = { dry: "xukong_sheshi", near: "xukong_sheshi", far: "xukong_sheshi", cool: "xukong_sheshi", empty: "xukong_sheshi",
  flower: "luoying_huifeng", awakeKit: "xukong_sheshi", awakeBase: "luoying_huifeng" };
const pf20 = Object.hasOwn(pf20Ids, inheritArg?.slice(10));
const inheritRoute = pf20 ? { resolveId: key => pf20Ids[key], run: runInheritanceCheck }
  : inheritArg && await import("./inherit_route.mjs");
const inheritId = inheritRoute?.resolveId(inheritArg.slice(10));
if (inheritId) process.argv.push("--shibuya");
const webMode = process.argv.includes("--web");
// 后台验证只操作本次启动的甲端临时浏览器。用单独空白页触发真实可见性变化，不向游戏伪发事件。
const background = process.argv.includes("--background");
if (background) assert.ok(webMode && !process.argv.includes("--manual"));
// 单图用独立导出的真实包和临时高境界账号，保留原涩谷入口的验收条件。
// 跨图路线专验同房隔离与引用移交，移动专项仍按各自的单图参数执行。
const crossMap = process.argv.includes("--cross-map");
const tokyo = process.argv.includes("--tokyo") || crossMap;
// 旧金山按独立版本和 21 级门槛进图，两席均走搜撤，不沿用纽约的直接回厅请求。
const sf = process.argv.includes("--sfgate");
const gateMap = tokyo || sf;
// 渊瞳用例在独立双席房增加同图协助者，保持正式战斗工厂、入图门槛与账号隔离。
// 同一组双端探针分别验东京和旧金山，辅助席的地图版本也必须走对应的正式入口。
// 烛阴整场与两镇守共用东京辅助席和进图流程。
const dragonBattle = process.argv.includes("--zhuyin-battle");
const lairBattle = dragonBattle || process.argv.includes("--lair-battle");
if (lairBattle) assert.ok(tokyo && !sf && !crossMap && !process.argv.includes("--air"));
// 巨像只在隔离双席房走涩谷，避免与其他路线的站位、出招和账号配置相互干扰。
const giantBattle = process.argv.includes("--giant-battle");
// 巨像回归也走独立双席网页，仍只开放同一路线和原有的延时开关。
if (giantBattle) assert.ok(process.argv.slice(2).every(arg => ["--giant-battle", "--shibuya", "--rtt150", "--web"].includes(arg)));
const seaBattle = process.argv.includes("--sf-battle");
if (seaBattle) assert.ok(sf && !process.argv.includes("--air") && !process.argv.includes("--manual"));
// 本机回环才有此开关。先用真实按键完成两席起跳和落地，避免拿初始静止状态代替移动中的受击。
const impact = process.argv.includes("--impact");
if (impact) assert.ok(gateMap && process.argv.includes("--air") && process.argv.includes("--maneuver"));
// 观光席不进搜撤，单独验证真实步行、同图互见、退场和原席恢复。
const nyc = process.argv.includes("--nyc");
// 单独选涩谷移动路线，原默认双端进退图仍只让甲号离开大厅。
// 第一批以地面搜点、同图可见与再入为独立路线。高速飞行仍保留原门槛，交由超能飞行专项复验。
// 综合探针只在一次性本机测试房运行，不能通过宿主或游戏客户端启用。
// 拾取和结算的中断独立于常规回归，使用相同的隔离账号、装备与真实房间流程。
const interruptLoot = process.argv.includes("--interrupt-loot");
const batch = process.argv.includes("--batch") || interruptLoot;
const raid = process.argv.includes("--raid") || batch;
// 只给隔离双席跑助战视图，避免与手测和综合战斗路线混用种子。
const aidView = process.argv.includes("--aid-view");
// 进图后验证本人伤害事件在两席上的表现差异；不依赖当次随机战斗恰好掷出暴击。
const critView = process.argv.includes("--crit-view");
// 进图后用真实 E、Q 键测持续施法，和会改动站位的战斗场景分开运行。
// 苍鸿测试席在入房之前就装备剑，换图和重连时仍读取同一个角色档案。
const swordHold = process.argv.includes("--sword-hold");
// 独立故障路线只中断隔离房间的真实连接，不替换正式重连、冷却或角色输入。
const interruptHold = process.argv.includes("--interrupt-hold");
const interruptTour = process.argv.includes("--interrupt-tour");
if (interruptTour) assert.ok(nyc && !process.argv.includes("--air") && !process.argv.includes("--maneuver"));
// 独立双席验证本人本命请求、服务端确认后的按键映射与重连状态，常规英雄存档不改。
const zeusInput = process.argv.includes("--zeus-input");
if (zeusInput) assert.ok(!swordHold && !interruptHold && !process.argv.includes("--holds"));
// 觉醒测试单独进房，以免与其他按住或切形态测试共用同一套冷却。
// 两套同键不同招的动作都等本人回执，防止只在客户端换了特效。
const comboMouse = process.argv.includes("--combo-mouse");
if (comboMouse) assert.ok(webMode && !background && !process.argv.includes("--manual"));
const comboTest = comboMouse || process.argv.includes("--combo-j");
const swordCycle = process.argv.includes("--sword-cycle");
const fistCycle = process.argv.includes("--fist-cycle");
const cycleTest = swordCycle || fistCycle;
if (fistCycle) assert.ok(!swordCycle && !process.argv.includes("--awake-sword") && !process.argv.includes("--focus-input"));
const swordAwake = swordCycle || process.argv.includes("--awake-sword");
const touchAwake = process.argv.includes("--touch-awake");
const focusInput = process.argv.includes("--focus-input");
const rideInput = process.argv.includes("--ride-input");
const reverseRide = rideInput && process.argv.includes("--ride-reverse");
const awakeInput = rideInput || comboTest || fistCycle || focusInput || swordAwake || touchAwake || process.argv.includes("--awake-input");
// 触屏用例走桌面 Godot 的真实按钮命中与按下、抬起事件，不把键盘模拟算作触摸。
if (touchAwake) assert.ok(!webMode && !process.argv.includes("--manual"));
if (awakeInput) assert.ok(!zeusInput && !swordHold && !interruptHold && !process.argv.includes("--holds"));
// 低空路线独立于高空测速，不能用高空没有遇到楼来证明破坏后的预测一致。
const ramInput = process.argv.includes("--ram-input");
// 甲为 90 级，乙为初始境界；保持地面起手，不让测试脚本代按空格。
const fromGround = process.argv.includes("--ground-input");
const meters = process.argv.includes("--meters");
function checkMeter(sample, id) {
  const m = sample.meter;
  assert.ok(m.hud && m.touch && m.active === !!id);
  assert.equal(m.id, id);
  if (!id) {
    assert.equal(m.time, 0);
    assert.deepEqual(m.slots, [-1, -1, -1, -1]);
  } else {
    assert.ok(m.time > 0 && m.slots.length === 4 && m.slots.every(t => t >= 0));
    if (id === "hualong") assert.ok(m.fuel >= 0 && m.fuel <= 48);
  }
  console.info("PF59B12 METER", JSON.stringify(m));
}
const windInput = process.argv.includes("--wind-input");
const counterInput = process.argv.includes("--counter-input");
// 修士只在单人进图时出现。拳剑旁观复测沿用双席进图，修士专项沿用对拼的留厅条件。
const meleeCase = process.argv.find(v => v.startsWith("--melee="))?.slice(8);
if (meleeCase) assert.ok(!webMode && ["keys", "brawl", "counter", "grab", "toss", "impact", "rush", "branch", "chase"].includes(meleeCase));
const brawlInput = counterInput || process.argv.includes("--brawl-input") || !!meleeCase && meleeCase !== "keys";
const holds = !!meleeCase || windInput || brawlInput || fromGround || ramInput || awakeInput || process.argv.includes("--holds") || swordHold || interruptHold || zeusInput;
if (interruptHold) assert.ok(!swordHold && !process.argv.includes("--holds"));
// 驭龙也要经过东京和旧金山各自的导航与撤离链；纽约仅开放观光，保持原有互斥。
const shibuya = giantBattle || process.argv.includes("--shibuya") || raid || aidView || critView || (holds && !(rideInput && gateMap));
if (rideInput) assert.ok(!seaBattle && !lairBattle);
assert.ok(Number(tokyo) + Number(sf) + Number(shibuya) + Number(nyc) <= 1, "一次只测一张图");
// 未指定地图的飞行回归也需要走默认涩谷的移动入口，否则会跳过空战和急转断言。
const navigation = gateMap || shibuya || nyc || process.argv.includes("--air");
const routeArg = sf ? "--pf37-sfgate" : nyc ? "--pf37-nyc" : tokyo ? "--pf37-tokyo" : "--pf37-shibuya";
const routeQuery = sf ? "&pf37=sfgate" : nyc ? "&pf37=nyc" : tokyo ? "&pf37=tokyo" : shibuya ? "&pf37=shibuya" : "";
const target = sf ? "sfgate" : nyc ? "nyc" : tokyo ? "tokyo_tower" : "city";
const packId = sf ? "map_sfgate" : nyc ? "map_nyc" : tokyo ? "map_tokyo_tower" : "map_shibuya";
const manual = process.argv.includes("--manual");
// 花钱操作要求全新大厅账号，不能和已有地图路线共用初始档案。
const spend = process.argv.includes("--spend");
assert.ok(!spend || !(manual || navigation));
if (swordHold) assert.ok(!process.argv.includes("--holds"));
if (holds) assert.ok(!aidView && !critView && !crossMap);
if (aidView || critView || holds) assert.ok(!manual && !raid && !process.argv.includes("--air"));
if (crossMap && manual) throw new Error("跨图自动路线不能与手动入口合用");
if (batch && manual) throw new Error("综合用例与手测入口互斥");
const manualTickets = { A: randomBytes(16).toString("hex"), B: randomBytes(16).toString("hex") };
const project = fileURLToPath(new URL("../../../", import.meta.url));
const root = fileURLToPath(new URL("../../", serverRoot));
const artifact = resolve(process.env.PF42_MAIN_WEB || join(root, "artifacts/PF-42a4-web/web"));
const content = resolve(process.env.PF64_CONTENT_SITE || join(root, crossMap ? "artifacts/B2-42a4-site" : tokyo ? "artifacts/PF-108/versioned" : "artifacts/PF-64-content/site"));
const scratch = mkdtempSync(join(tmpdir(), "xiuxian-main-room-"));
const { matchMaker } = await import(pathToFileURL(serverRequire.resolve("@colyseus/core")));
const load = rel => import(new URL(rel, serverRoot));
const { createGameServer } = await load("src/server/server.ts");
const { GameRoom } = await load("src/server/GameRoom.ts");
const { createGameKV } = await load("src/server/game-kv/index.ts");
const { KvStoreAdapter } = await load("src/server/account/store.ts");
const { createAccount } = await load("src/server/account/schema.ts");
const { GAME_ID } = await load("src/shared/identity.ts");
const { openFileKV } = await load("tests/file-kv.mjs");

const children = new Map();
const rows = [];
const errors = [];
const commands = new Map();
const accounts = { A: { id: "main-check-a", balance: spend ? 200000 : 55 }, B: { id: "main-check-b", balance: 77 } };
const routes = new Map();
const assets = new Set();
const pageTypes = new Map([
  ["/index.html", "text/html; charset=utf-8"], ["/index.js", "text/javascript"],
  ["/room-main.js", "text/javascript"], ["/index.wasm", "application/wasm"],
  ["/index.pck", "application/octet-stream"], ["/index.png", "image/png"],
  ["/index.icon.png", "image/png"], ["/index.apple-touch-icon.png", "image/png"],
  ["/index.audio.worklet.js", "text/javascript"], ["/index.audio.position.worklet.js", "text/javascript"],
]);
// 如果浏览器收到入口 404，它不会运行任何探针。应在启动前报告缺失的文件，不能等到账号超时。
if (webMode) {
  for (const file of ["index.html", "index.js", "room-main.js", "index.wasm", "index.pck"]) {
    assert.ok(existsSync(join(artifact, file)), "缺少主工程导出 " + join(artifact, file));
  }
  assert.match(readFileSync(join(artifact, "index.html"), "utf8"), /src="room-main\.js"/);
  console.info("PF42A4 WEB", artifact);
}
let fixture, kv, game, joining;
let corrupt = false;
// 只扣住一次正常下载，在内容包还没交给切图入口时切断房间连接，随后放行原始文件。
let deferDownload = false, resumeDownload;

// 只有本机手测才分源记录被拒的上行。自动双人路线仍使用自己的区间计数。
const manualTrace = manual && shibuya ? await import("./motion_trace.mjs") : undefined;
// 只在测量时看溢出实际影响的输入种类，避免把加载中积压的空确认当作玩家丢招。
const traceQueue = rideInput || zeusInput || interruptHold || interruptTour || interruptLoot || process.argv.includes("--trace-queue");
const manualProtocol = manualTrace || traceQueue ? await load("src/shared/protocol.ts") : undefined;
function watchQueue(session) {
  const receive = session.receiveBytes;
  const stats = new Map();
  session.receiveBytes = function (client, payload) {
    const seat = this.playerOf(client);
    const q = seat?.queue;
    // 战斗席满时拒绝新输入，观光席满时剔除最早的一条，必须在原方法覆盖前读取。
    const oldest = q && q.size === q.capacity ? q.intents[q.head] : undefined;
    const { rejected, queueOverflow } = this.monitor.input;
    // 到达时拆开客户端显示到随包确认、确认到服务器两个步差，另与战斗入口对照排队时间。
    // 点按后切换化龙时要区分松手没到与战斗层未消费，不能只看本地已发送。
    if ((cycleTest || comboTest || rideInput) && seat?.seat === 0) {
      const frame = manualProtocol.readUplinkInput(payload, {}, true);
      if (frame?.combat && frame.combat.kind !== "claim") {
        console.info("PF59B6 到包", JSON.stringify({ tick: this.world.tick, seq: frame.inputSeq,
          action: frame.combat.kind, shown: frame.combat.renderTick, ack: frame.ackTick,
          buffered: frame.ackTick - frame.combat.renderTick, transit: this.world.tick - frame.ackTick,
          waiting: q.size }));
      }
    }
    const result = receive.call(this, client, payload);
    const overflow = this.monitor.input.queueOverflow > queueOverflow;
    if (overflow || this.monitor.input.rejected > rejected) {
      const input = manualProtocol.readUplinkInput(payload, {}, true);
      const reason = overflow ? (seat?.combat ? "busy" : "evicted") : !seat?.ready ? "baseline" :
        !input ? "invalid" : input.recoveryId !== seat.recoveryId ? "old-round" :
          input.ackTick < seat.requiredAck ? "old-ack" : "other";
      const lost = reason === "evicted" ? oldest : input?.intent;
      const key = [seat?.seat, seat?.recoveryId, reason, lost].join("/");
      stats.set(key, (stats.get(key) ?? 0) + 1);
      if (stats.get(key) === 1) console.info("PF42 QUEUE", key, this.world.tick);
    }
    return result;
  };
  return () => Object.fromEntries(stats);
}
class MainRoom extends GameRoom {
  sessionOptions() {
    const options = super.sessionOptions();
    // 东京靠正式战斗工厂选择同版外圈出生点。替换工厂会误走旧观光出生点，连飞行复测也失真。
    if (!batch) return options;
    // 与双席 SDK 阵法用例相同，仅在固定撤离站位时用遁行隔离周围营地仇恨。
    // 不更改读条、受击中断、结算时长与带出规则，不给正式房增加任何控制入口。
    return { ...options, combat: (world, sources) => options.combat(world, {
      ...sources, motionMode: seat => this.gateProbe === seat.userId ? 2 : sources.motionMode(seat),
    }) };
  }
  async onCreate(options) {
    // 按需地图可能跨事件循环准备，不能在房间导演建立前挂计时或允许客户端入场。
    await super.onCreate(options);
    if (traceQueue) this.inputCounts = watchQueue(this.session);
    if (manualTrace) manualTrace.traceManualMotion(this.session, manualProtocol.readUplinkInput,
      row => console.info("PF37E MANUAL", JSON.stringify(row)));
  }
  onAuth(client, options) {
    const auth = super.onAuth(client, options);
    if (!auth) return false;
    // 手动链接持有本次运行的随机票据，服务端据票据分配账号，失败或重开不会耗掉它。
    const userId = manual ? userForTicket(options?.debugPlayer) : joining;
    joining = undefined;
    return userId ? { ...auth, userId } : false;
  }
  localAccount(client) { return { kv, userId: client.auth.userId }; }
}

function userForTicket(ticket) {
  if (ticket === manualTickets.A) return accounts.A.id;
  if (ticket === manualTickets.B) return accounts.B.id;
  return undefined;
}

// 客户端新增破坏数据后旧包仍能下载。对照当前源清单，避免错误沿用旧版 21 项包。
// 正式地图的怪物已独立分包。给双席提供完整依赖，并继续逐个断言必取文件实际下载。
const requiredRoutes = new Set(["/content_manifest.json"]);
function prepareContent(id = packId, required = true, chain = []) {
  assert.match(id, /^[a-z][a-z0-9_]*$/);
  assert.ok(!chain.includes(id), "内容包依赖成环");
  const manifest = join(content, "content_manifest.json");
  const data = JSON.parse(readFileSync(manifest, "utf8"));
  const pack = data.packs?.[id];
  const desc = JSON.parse(readFileSync(join(project, "content", id, "pack.json"), "utf8"));
  assert.equal(data.root, "content/");
  assert.equal(pack?.id, id);
  assert.match(pack.version, /^[0-9a-f]{16}$/);
  assert.equal(pack.map_version, desc.map_version ?? "");
  assert.deepEqual(pack.deps, desc.deps);
  for (const dep of desc.deps) prepareContent(dep, required, [...chain, id]);
  // 只有已声明的涩谷桌面精细网格是流式项，双席网页不应为满足自检去拉桌面资源。
  const streams = id === "map_shibuya" ? ["data/hero_d.bin"] : [];
  assert.deepEqual(pack.files.filter(f => f.load === "stream").map(f => f.path), streams);
  assert.deepEqual(pack.files.map(f => f.path).sort(), [...desc.required, ...streams, id + ".pck"].sort(),
    id + " 清单与源目录不同，请重新导出内容包");
  routes.set("/content_manifest.json", manifest);
  for (const item of pack.files) {
    assert.equal(item.load, streams.includes(item.path) ? "stream" : "required");
    assert.ok(item.path === id + ".pck" || /^data\/[a-z0-9_][a-z0-9_.-]+$/.test(item.path));
    const route = "/content/" + id + "/" + pack.version + "/" + item.path;
    const file = join(content, route.slice(1));
    assert.ok(existsSync(file), route);
    routes.set(route, file);
    if (required && item.load === "required") requiredRoutes.add(route);
  }
}

function record(client, row) {
  // 量到客户端领取、切武器和改槽位各阶段，避免把浏览器调度停顿算作服务端出招超时。
  if (row.event === "equip-phase" || row.event === "equipped") console.info("PF42 EQUIP", client, row.id,
    row.phase ?? "reply", Math.round(performance.now()), row.elapsed);
  if (row.event === "error") errors.push(client + " " + row.message);
  else rows.push({ ...row, client });
}

// 仅在自动回环测试记录已知静态资源名和探针阶段，手测地址不带诊断代码。
const seenRoutes = new Set();
const web = createServer((req, res) => {
  const route = new URL(req.url, "http://127.0.0.1").pathname;
  if (webMode && !manual && (pageTypes.has(route) || route.startsWith("/control/")) && !seenRoutes.has(route)) {
    seenRoutes.add(route);
    res.once("finish", () => console.info("PF42A4 GET", route, res.statusCode));
  }
  if (req.method === "POST" && route === "/sample") {
    let raw = "";
    req.on("data", chunk => { raw += chunk; if (raw.length > (aidView && webMode ? 2_000_000 : 4096)) req.destroy(); });
    req.on("end", () => {
      try {
        const row = JSON.parse(raw);
        if (row.client !== "A" && row.client !== "B") throw new Error("无效测试端");
        // 仅本机双席验证时各存一张实际画面，文件名只取已校验的席位，图像不写日志。
        if (aidView && webMode && row.event === "aid-frame") {
          const jpg = Buffer.from(row.jpg, "base64");
          assert.ok(jpg.length > 1024 && jpg.readUInt16BE() === 0xffd8);
          writeFileSync(join(scratch, row.client + ".jpg"), jpg, { flag: "wx" });
          delete row.jpg;
        }
        record(row.client, row);
      } catch { res.statusCode = 400; }
      res.end();
    });
    return;
  }
  if (manual && req.method === "POST" && route.startsWith("/manual-seat/")) {
    const owner = userForTicket(route.slice("/manual-seat/".length));
    if (!owner) { res.writeHead(404).end(); return; }
    // 同一测试链接重开时礼貌关闭仍在线的旧连接，真实账号由文件 KV 保留。
    void matchMaker.query({}).then(listed => {
      for (const { roomId } of listed) {
        const room = matchMaker.getLocalRoomById(roomId);
        const previous = room?.clients.find(client => client.auth?.userId === owner);
        previous?.leave(4000);
      }
      res.writeHead(204).end();
    }).catch(() => res.writeHead(500).end());
    return;
  }
  if (req.method === "GET" && ["/control/A", "/control/B"].includes(route)) {
    const client = route.at(-1);
    res.setHeader("Cache-Control", "no-store");
    if (commands.get(client)?.startsWith("equip-"))
      console.info("PF42 EQUIP", client, "delivery", Math.round(performance.now()));
    res.end(commands.get(client) ?? "");
    commands.delete(client);
    return;
  }
  if (req.method !== "GET") { res.writeHead(404).end(); return; }
  if (routes.has(route)) {
    const file = routes.get(route);
    res.setHeader("Cache-Control", "no-store");
    res.setHeader("Content-Type", route.endsWith(".json") ? "application/json" : "application/octet-stream");
    if (deferDownload && route.endsWith("/boxes.bin.gz")) {
      deferDownload = false;
      resumeDownload = () => {
        if (!res.destroyed) createReadStream(file).pipe(res);
      };
      return;
    }
    if (corrupt && route.endsWith(sf ? "/collision.bin.gz" : nyc ? "/boxes.bin.gz" : tokyo ? "/coll.bin.gz" : "/bldg.bin")) {
      const payload = readFileSync(file);
      payload[0] ^= 255;
      res.end(payload);
    } else {
      assets.add(route);
      createReadStream(file).pipe(res);
    }
    return;
  }
  const type = webMode && pageTypes.get(route);
  if (!type) { res.writeHead(404).end(); return; }
  const file = join(artifact, route.slice(1));
  if (!existsSync(file)) { res.writeHead(404).end(); return; }
  res.setHeader("Content-Type", type);
  if (!manual && route === "/index.html") {
    // Windows 下无窗口 Chrome 可能没有标准错误输出，脚本错误应在首次房间事件前就可见。
    const capture = `<script>
      const party = new URLSearchParams(location.search).get("client");
      if (${background} && party === "A") document.addEventListener("visibilitychange", () =>
        navigator.sendBeacon("/sample", JSON.stringify({event:"visibility", client:party, state:document.visibilityState})));
      const reportStartup = message => fetch("/sample", { method:"POST",body:JSON.stringify({
        event:"error", client:party, message:String(message).slice(0,300) }) });
      // 退出时页面可能先于探针关闭，保留浏览器异常栈前几帧以便区分循环、暂停和首次播放。
      if (${process.argv.includes("--quit-outage")}) addEventListener("error", e => {
        if (e.error?.stack) console.info("PF42 退出异常", String(e.error.stack).split("\\n").slice(0, 5).join(" / "));
      });
      const originalError = console.error;
      console.error = (...args) => {
        originalError.apply(console, args);
        if (/SCRIPT ERROR|Parse Error|Compile Error|Failed to load script|Aborted\\(/i.test(args.join(" ")))
          reportStartup(args.join(" "));
      };
      addEventListener("unhandledrejection", e => {
        // 自动测试没有鼠标手势，浏览器会拒绝锁定指针。保留控制台记录，其余异常仍中止本次测试。
        if (e.reason?.name === "NotAllowedError" &&
            e.reason.message === "A user gesture is required to request Pointer Lock.") return;
        reportStartup(e.reason);
      });
    </script>`;
    res.end(readFileSync(file, "utf8").replace("<head>", "<head>" + capture));
    return;
  }
  createReadStream(file).pipe(res);
});

// Windows 上 Edge 有时把临时配置交给另一个进程后以零码退出。只认本次独立目录中的无窗口浏览器主进程，
// 不能把普通窗口、渲染子进程或另一席的进程当作接手者。配置路径通过环境变量传递，不拼接命令。
// 第二席启动时第一席已在房内，系统查询若同步等待会卡住房间时钟，干扰落脚和断线判定。
const runFile = promisify(execFile);
async function edgeOwner(profile) {
  const result = await runFile("powershell.exe", ["-NoProfile", "-NonInteractive", "-Command",
    `$ErrorActionPreference='Stop'
     $needle='(?:^|\\s)--user-data-dir=(?:"'+[regex]::Escape($env:PF42_PROFILE)+'"|'+[regex]::Escape($env:PF42_PROFILE)+')(?:\\s|$)'
     Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" | Where-Object {
       $_.CommandLine -and ($_.CommandLine -match $needle) -and
       $_.CommandLine.Contains('--headless=new') -and -not $_.CommandLine.Contains('--type=')
     } | Select-Object -ExpandProperty ProcessId`],
    { env: { ...process.env, PF42_PROFILE: profile }, windowsHide: true, encoding: "utf8", timeout: 8000 }).catch(() => undefined);
  const pid = result?.stdout?.trim();
  return pid && /^[1-9][0-9]+$/.test(pid) ? Number(pid) : undefined;
}

async function stopClient(instance) {
  // 回收前再核目录和进程号，避免进程复用。普通启动不增加外部查询。
  const edgePid = await instance.edgeCheck;
  if (edgePid && (await edgeOwner(instance.profile)) === edgePid) {
    try { process.kill(edgePid); } catch (err) { if (err.code !== "ESRCH") throw err; }
  }
  if (instance.engine.exitCode == null) instance.engine.kill();
}

function launch(client, port, http) {
  joining = accounts[client].id;
  const profile = mkdtempSync(join(scratch, "profile-" + client + "-"));
  const commandFile = join(profile, "command.txt");
  const env = { ...process.env, APPDATA: profile, LOCALAPPDATA: profile, XDG_DATA_HOME: profile, XDG_CONFIG_HOME: profile,
    TEMP: profile, TMP: profile, TMPDIR: profile, XIUXIAN_PF42_COMMAND: commandFile, XIUXIAN_SIDECAR_NODE: process.execPath };
  const exe = webMode ? process.env.CHROME ?? "C:/Program Files/Google/Chrome/Application/chrome.exe" :
    process.env.GODOT_BIN ?? process.env.GODOT ?? "E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe";
  // 首帧之前失败时还没有探针事件。只记录此临时浏览器的主工程错误，避免把带座位的 URL 写入报告。
  const args = webMode ? ["--headless=new", "--enable-logging=stderr", "--no-first-run", "--disable-default-apps", "--user-data-dir=" + profile,
    `http://127.0.0.1:${http}/index.html?pf42a4-debug=1&port=${port}&client=${client}${routeQuery}`] :
    ["--headless", "--path", project, "--rendering-method", "gl_compatibility", "--max-fps", "60",
      "--log-file", join(profile, "godot.log"), "--script", "res://_tasks/net_local/sidecar/main_headless_probe.gd",
      "--", "--xiuxian-desktop", ...(touchAwake ? ["--touch"] : []), ...(navigation ? [routeArg] : []), "--server=http://127.0.0.1:" + port,
      "--content-manifest=http://127.0.0.1:" + http + "/content_manifest.json"];
  // 仅给隔离进程传两条匿名管道，不打开调试端口，不连接用户日常浏览器。
  const tabs = (background || comboMouse) && client === "A";
  if (tabs) args.unshift("--remote-debugging-pipe");
  const engine = spawn(exe, args, { cwd: project, env, windowsHide: true,
    stdio: tabs ? ["ignore", "pipe", "pipe", "pipe", "pipe"] : ["ignore", "pipe", "pipe"] });
  const instance = { engine, profile, commandFile, expectedExit: false };
  children.set(client, instance);
  engine.once("error", error => errors.push(client + " " + error.message));
  engine.once("exit", async (code, signal) => {
    // 只处理明确交接，其他退出码、找不到实际进程及未按时收到页面回报仍按失败处理。
    if (webMode && process.platform === "win32" && /[\\/]msedge\.exe$/i.test(exe) && code === 0 && !signal) {
      instance.edgeCheck = edgeOwner(profile);
      if (await instance.edgeCheck) {
        console.info("PF42A4 网页进程已交接", client);
        return;
      }
    }
    if (!instance.expectedExit) errors.push(client + " 提前退出 " + JSON.stringify({ code, signal }));
  });
  for (const stream of [engine.stdout, engine.stderr]) {
    createInterface({ input: stream }).on("line", line => {
      if (line.startsWith("PF42A4 ")) {
        try { record(client, JSON.parse(line.slice("PF42A4 ".length))); }
        catch (error) { errors.push(client + " " + error.message); }
      } else if (line.includes("SCRIPT ERROR")) errors.push(client + " " + line);
      if (webMode && /CONSOLE|WebGL|GPU process/i.test(line) && !/seat=|ticket|token|invitation/i.test(line)) {
        console.info(`[${client}] ${line.replace(/\?[^\s"]*/g, "?…").slice(0, 400)}`);
      }
      if (line && !webMode) console.info(`[${client}] ${line}`);
    });
  }
}

function command(client, value) {
  if (value.startsWith("equip-")) console.info("PF42 EQUIP", client, value, "start", Math.round(performance.now()));
  if (webMode) {
    assert.ok(!commands.has(client), "前一命令尚未领取");
    commands.set(client, value);
  } else writeFileSync(children.get(client).commandFile, value + "\r\n", { flag: "wx" });
}

async function until(label, condition, timeout = 80_000) {
  const end = performance.now() + timeout;
  for (;;) {
    assert.deepEqual(errors, []);
    const value = condition();
    if (value) return value;
    assert.ok(performance.now() < end, JSON.stringify({ label, rows: rows.slice(-28) }));
    await wait(30);
  }
}

function snapshot(client, select, after = 0) {
  return rows.slice(after).find(row => row.client === client && row.event === "snapshot" && select(row));
}

async function accountReady(client) {
  return until(client + " 已授权大厅和本人账号",
    () => snapshot(client, row => row.ready && row.map === "lobby" && row.account && row.balance === accounts[client].balance));
}

// PF-59b20 单独编排键序，避免把开门、自动反斩和觉醒误当成持续接管。
async function runInheritanceCheck(id, { port, http }) {
  const test = inheritArg.slice(10);
  const opening = test.startsWith("awake");
  const flower = test === "flower";
  const keys_list = [];
  const tap = (key, ms, length = 85) => keys_list.push([ms, key, true], [ms + length, key, false]);
  // 横向折返可能触发位移校正。补一条直线耗尽后再开门的路线，避免把回拉当成次数不足。
  if (test === "dry") {
    tap("SHIFT", 0); tap("SHIFT", 400); tap("Z", 820, 105);
    tap("W", 1420, 125); tap("SHIFT", 1840);
  } else tap(opening ? "V" : flower ? "Q" : "Z", 0, 105);
  if (!opening && !flower && test !== "dry") {
    // 自动穿门半径只有 1.4 米，短移后停住，留出房间确认脚点的时间。
    if (test === "far") tap("D", 920, 365);
    else {
      if (test === "empty") {
        tap("D", 810, 240); tap("SHIFT", 880);
        tap("A", 1260, 240); tap("SHIFT", 1330);
      }
      tap("W", test === "empty" ? 1730 : 960, 82);
    }
    tap("SHIFT", test === "empty" ? 2210 : 1620);
    if (test === "cool") tap("SHIFT", 1860, 60);
  }
  const plan = { run: "move", pf20: test, duration: 3450, keys_list: keys_list.sort((a, b) => a[0] - b[0]) };
  console.info("PF20 PLAN", id, JSON.stringify(plan));
  if (process.argv.includes("--inherit-solo")) {
    // 试剑台复用原临时档入口，仅对照自由按闪，怪物与满槽夹具只在隔离房提供。
    assert.ok(!opening && !flower);
    const profile = mkdtempSync(join(scratch, "solo-"));
    const env = { ...process.env, APPDATA: profile, LOCALAPPDATA: profile, XDG_DATA_HOME: profile,
      XDG_CONFIG_HOME: profile, TEMP: profile, TMP: profile, PF59B19_SOLO: JSON.stringify(plan) };
    const exe = env.GODOT_BIN ?? env.GODOT ?? "E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe";
    const child = spawn(exe, ["--headless", "--path", project, "--rendering-method", "gl_compatibility",
      "--max-fps", "60", "--log-file", join(profile, "godot.log"), "--script",
      "res://_tasks/net_local/sidecar/main_headless_probe.gd", "--", "--inherit-grant=" + id + ":10:0:6"],
      { cwd: project, env, windowsHide: true, timeout: 75000, stdio: ["ignore", "inherit", "inherit"] });
    return new Promise((ok, fail) => {
      child.once("error", fail);
      child.once("close", code => code === 0 ? ok() : fail(new Error("单机退出 " + code)));
    });
  }
  launch("A", port, http);
  assert.equal((await accountReady("A")).profile_check.bound, id);
  launch("B", port, http);
  await accountReady("B");
  const rooms = await matchMaker.query({});
  assert.equal(rooms.length, 1);
  const room = matchMaker.getLocalRoomById(rooms[0].roomId);
  const session = room.session, w = session.world, owner = session.players.get(accounts.A.id);
  for (const who of ["B", "A"]) {
    command(who, "enter");
    await until("进入涩谷", () => snapshot(who, r => r.map === "city" && r.ready && r.motion), 60000);
  }
  const city = await until("双端互见", () => snapshot("A", r => r.map === "city" && r.ready && r.others === 1 && r.motion));
  command("A", "lift");
  await until("甲号离地", () => [4, 5].includes(owner.motion.lastAppliedMode), 4500);
  await wait(800);
  command("A", "transform");
  const form = await until("X 变身", () => rows.find(r => r.event === "form"), 6500);
  assert.equal(form.active, id);
  const seat = owner.combat.seat, motion = owner.motion;
  const pos = i => [w.x[i], w.y[i], w.z[i]];
  const status = () => session.raid.status(seat);
  const restore = [], server = [], hits = [];
  // 仅观察本进程的原方法返回值，防止把本人和旁观各一条回执算成两次结算。
  function watch(obj, key, after) {
    const fn = obj[key], own = Object.hasOwn(obj, key);
    obj[key] = function (...args) {
      const result = fn.apply(this, args);
      after(this, result, ...args);
      return result;
    };
    restore.push(() => { if (own) obj[key] = fn; else delete obj[key]; });
  }
  let director, mob, gate, screen, rejected = 0, accepted = 0, passes = 0;
  const input = session.monitor.input;
  // 监控在步末上报并清零，先收本步增量，再用上报后的值作为下一步基线，避免漏算跨窗的最后一笔。
  let prev = [input.rejected, input.queueOverflow], inputRejected = 0, overflow = 0;
  try {
    const { MobDirector } = await load("src/server/ai/spawn.ts");
    const { BattleDamage } = await load("src/server/combat/damage.ts");
    const { XukongActions } = await load("src/server/combat/inherit_xukong.ts");
    const { LuoyingActions } = await load("src/server/combat/inherit_luoying.ts");
    watch(MobDirector.prototype, "step", d => { if (d.w === w && d.map.scene === seat.scene) director = d; });
    watch(BattleDamage.prototype, "apply", (_, r, h) => {
      if (h.source.id === seat.id) hits.push({ tick: w.tick, seq: h.castSeq, target: h.target.id,
        birth: h.target.incarnation, skill: h.skill, index: h.hitIndex, units: r?.units, amount: r?.amount, hp: r?.hpAfter });
    });
    watch(XukongActions.prototype, "resolve", (kit, r) => {
      gate = kit.view.pairs[0];
      passes += r?.state.passes.length ?? 0;
    });
    watch(LuoyingActions.prototype, "resolve", (_, r) => { screen = r?.state.screen; });
    watch(motion, "apply", (_, ok, world, i, birth, request) => {
      if (ok) accepted++;
      else console.info("PF20 REJECT", ++rejected, w.tick, JSON.stringify(request));
    });
    watch(session.monitor, "endTick", () => {
      inputRejected += input.rejected - prev[0];
      overflow += input.queueOverflow - prev[1];
    });
    watch(session, "tick", () => {
      const st = status(), m = mob?.current;
      prev = [input.rejected, input.queueOverflow];
      server.push({ t: Date.now(), tick: w.tick, pos: pos(seat.id), dash: motion.skill.blink?.charges,
        mode: motion.lastAppliedMode, readyAt: motion.blinkReady, form: st?.inherit, kit: st?.forced?.kit,
        // 冷却拒绝会在连续几步重复同一回执，复核时按序号去重。
        hp: st?.hp, awake: st?.awake, gauge: st?.awaken, miss: st?.flashMiss, gate, passes, screen,
        mob: m && { id: m.id, birth: m.incarnation, pos: pos(m.id), hp: m.hp, state: mob.state, target: mob.target?.id },
        accepted, rejected, inputRejected, overflow });
    });
    if (opening) {
      // 沿用觉醒联验的实际槽时钟，按 V 之前撤掉补槽，不能用自动觉醒替代真实按键。
      const { Awaken } = await load("src/server/combat/awaken.ts");
      watch(Awaken.prototype, "step", (a, _, tick, level) => { if (level === 90 && !a.active(tick)) a.hit(tick, 100); });
      await until("觉醒满槽", () => status()?.awaken === 100, 3000);
      restore.pop()();
    }
    await wait(550);
    command("B", "inherit/" + JSON.stringify({ ...plan, peer: city.self, keys_list: [], duration: 7500 }));
    await until("乙开始观察", () => rows.some(r => r.client === "B" && r.event === "kit"), 3000);
    if (opening || flower) {
      // 出生区随机野怪不稳定，只布置一只近战怪和仇恨。保留原索敌、前摇、近战命中与伤害账。
      assert.ok(director);
      const [x, y, z] = pos(seat.id);
      const position = { x, y, z: z - (flower ? 2 : 5) };
      mob = director.create({ camp: -1, slot: 0, position, home: position, kind: "city_bat", elite: true });
      assert.ok(mob, "野怪生成失败");
      mob.target = { id: seat.id, incarnation: seat.incarnation };
      mob.state = "chase";
      // 高等级本人会秒杀出生区小怪。提高靶血量，留出观察第二次扣血的窗口。
      mob.current.hp = mob.current.maxHp = 1e12;
      watch(mob, "contact", (_, result, target, ranged) =>
        console.info("PF20 CONTACT", JSON.stringify({ tick: w.tick, target: target.id, ranged, state: mob.state })));
      // 花幕首跳会打断来袭。等前摇只余三步再按，让扑击先于花幕首跳触达。
      if (flower) await until("野怪前摇后段", () => mob.state === "wind" && mob.until - w.tick <= 3, 3000);
    }
    command("A", "inherit/" + JSON.stringify(plan));
    await until("甲乙采样完成", () => rows.filter(r => r.event === "kit-end").length === 2, 12000);
  } finally {
    for (const undo of restore.reverse()) undo();
    for (const r of server) console.info("PF20 SERVER", JSON.stringify(r));
    console.info("PF20 RESULT", JSON.stringify({ test, accepted, rejected, inputRejected,
      overflow, passes, hits }));
  }
  for (const [who, instance] of children) {
    instance.expectedExit = true;
    command(who, "done");
  }
  await until("双席离房", () => rows.filter(r => r.event === "left").length === 2 && !matchMaker.getLocalRoomById(room.roomId), 10000);
  verifyInheritanceCheck(test, keys_list, rows, server, mob?.current, hits, passes);
  // 计次一致仍可能落地回拉，不能把两边各扣一次当作完整位移通过。
  assert.equal(rejected, 0, "出现移动拒绝，复核首个被拒脚点和落地模式");
}

function verifyInheritanceCheck(test, keys_list, rows, server, target, hits, passes) {
  const flower = test === "flower", opening = test.startsWith("awake");
  // 出招被取消、甲乙只有一端见到结果或低血目标提前死亡时，都不能用进程正常退出代替验收。
  const samples = rows.filter(r => r.event === "kit" && r.client === "A");
  const taps = rows.filter(r => r.event === "kit-key" && r.down);
  assert.deepEqual(taps.map(r => r.key), keys_list.filter(k => k[2]).map(k => k[1]));
  assert.ok(rows.some(r => r.event === "kit" && r.client === "B" && r.pos));
  if (opening || flower) {
    const paid = hits.filter(h => h.target === target.id && h.birth === target.incarnation && h.amount > 0);
    assert.ok(target.hp > 0, "目标过早死亡，无法排除重复扣血");
    // 反斩和花幕自身周期伤害共用施放号，按反斩保留段单独数，排除高境界分身。
    const main = flower ? paid.filter(h => h.index >= 2000 && h.index < 3000) : paid;
    assert.equal(main.length, 1, "反斩主击或觉醒开场应当只扣一次");
    const [hit] = main;
    if (flower) assert.equal(Math.max(...server.map(r => r.screen?.counters ?? 0)), 1);
    else {
      assert.equal(hit.skill, 275);
      // 传承十级熟练倍率为 1.18，觉醒增幅为 1.3，通用气浪没有熟练加成。
      assert.ok(Math.abs(hit.units - (test === "awakeKit" ? 0.3 * 1.18 : 0.5) * 1.3) < 1e-6);
    }
    for (const who of ["A", "B"]) {
      const received = rows.filter(r => r.event === "kit-notice" && r.client === who && r.data.kind === 6 &&
        r.data.id === hit.target && r.data.incarnation === hit.birth && r.data.castSeq === hit.seq &&
        r.data.skill === hit.skill && r.data.hitIndex === hit.index);
      assert.equal(received.length, 1, who + " 伤害回执份数");
    }
  } else {
    const cost = list => list.filter((r, i) => i && list[i - 1].dash - r.dash > 0.5).length;
    const empty = test === "empty" || test === "dry";
    const shift = taps.filter(k => k.key === "SHIFT")[empty ? 2 : 0];
    // 抬键才会触发普通短点，横移回拉时按下在圈内也可能已经无效。
    const release = rows.find(r => r.event === "kit-key" && r.key === "SHIFT" && !r.down && r.ms >= shift.ms);
    const at = samples.find(r => r.ms === release.ms);
    const door = at.gates.find(g => g[0] === "in" && g[1]);
    assert.ok(door && (test === "far" ? door[2] > 3 : door[2] > 1.4 && door[2] <= 3), "未站在指定距离");
    if (empty) {
      const prior = server.findLast(r => r.t <= at.t && r.gate?.open);
      assert.ok(at.dash < 1 && prior?.dash < 1, "房间和本人都须不足一次");
      const c = prior.gate.in.c;
      const distance = Math.hypot(prior.pos[0] - c.x, prior.pos[1] + 0.95 - c.y, prior.pos[2] - c.z);
      assert.ok(distance > 1.4 && distance <= 3, "房间脚点已离开按闪范围");
    }
    assert.equal(passes, test === "near" || test === "cool" ? 1 : 0);
    assert.equal(cost(samples), cost(server), "本人和房间扣次不一致");
    assert.equal(cost(server), empty || test === "cool" ? 2 : 1);
  }
}

async function keepManualPage(port, http) {
  // 操作者自行打开两个地址并进退图，停止时一起清理临时站点和独立服。
  for (const client of ["A", "B"]) {
    console.info(`PF42A4 ${client} http://127.0.0.1:${http}/index.html?pf42a4-debug=1&port=${port}&client=${client}${routeQuery}&seat=${manualTickets[client]}`);
  }
  console.info("按 Ctrl+C 停服");
  await new Promise(resolve => {
    process.once("SIGINT", resolve);
    process.once("SIGTERM", resolve);
  });
}

try {
  // 浏览器验证使用探针专用主包。手动试玩仍只开放已验证的原生入口。
  assert.ok(!gateMap || !webMode || !manual, "搜撤地图手动试玩请去掉 --web");
  assert.ok(!manual || webMode || navigation, "手动模式需要 --web、--shibuya 或 --tokyo");
  console.info("PF42A4 logs", scratch);
  prepareContent();
  if (crossMap) prepareContent("map_shibuya");
  // 音乐由实际战况和偏好决定，不作为地图完成条件。仍校验每个可选包的本地清单和路径。
  if (webMode) for (const name of ["explore", "battle", "boss_city", "boss_dragon", "gacha", "duel"])
    prepareContent("common_bgm_" + name, false);
  fixture = await openFileKV(join(scratch, "kv"));
  const { baseUrl, fetch: localFetch } = fixture.sdkOptions;
  assert.equal(baseUrl, "http://game-kv.invalid");
  assert.notEqual(localFetch, globalThis.fetch);
  kv = createGameKV({ baseUrl, fetch: localFetch, env: "local", gameId: GAME_ID });
  // 只在隔离自动用例构造有历史进度的乙号。它应保留六份和原本命，甲号应只有化龙。
  // 觉醒花碎片（AWK-01），和得到次数没有关系，直接写。
  const owned = (n, cnt, lv, aw = 0) => ({ n, cnt, lv, xp: 0, aw });
  const earned = owned(7, 6, 5);
  for (const { id, balance } of Object.values(accounts)) {
    const store = new KvStoreAdapter({ kv, userId: id }, { log() {} }, "seed");
    const account = { ...createAccount(id), lingshi: balance };
    // 只给本地甲号准备四槽已开放、尚未升阶的化龙，乙号继续用独立雷神档。
    // 只绑定隔离账号，保留原有入场校验和乙号观察视角。
    if (inheritId && id === accounts.A.id) {
      // 两组觉醒都给已觉醒槽，排除未升阶导致的通用回落。
      const awake = pf20 && inheritArg.startsWith("--inherit=awake");
      account.inherit.owned[inheritId] = owned(1, 1, 10, awake ? 3 : 0);
      account.inherit.bound = inheritId;
    }
    if (rideInput && id === accounts.A.id) account.inherit.owned.hualong.lv = 10;
    if (spend && id === accounts.A.id) {
      const { gearRandom, identifyItem, makeGear } = await load("src/server/gear/roll.ts");
      // 重校要 31 级和史诗装备，定制要 21 级。
      account.lv = 31;
      account.inherit.owned.liuxia_fuxianling = owned(2, 2, 1);
      account.stash = [makeGear({ tier: 3, slot: "badge", ilv: 31 }, gearRandom(51n))];
      identifyItem(account.stash[0], gearRandom(52n));     // 没鉴定的不能重校
    }
    if (navigation && (batch || crossMap || aidView || lairBattle || giantBattle || id === accounts.A.id)) account.lv = 90;
    // 甲负责满级高速飞行，乙验证真实最低等级可以入场并领取阵位。
    if (sf && id === accounts.B.id) account.lv = seaBattle ? 90 : 21;
    // 低境尚未解锁剑，两条路线都用拳，高境分别验证剑击和防御。
    if ((swordHold || swordAwake) && id === accounts.A.id ||
        fromGround && id === accounts.A.id) account.weapon = "sword";
    if (zeusInput && id === accounts.A.id) {
      account.inherit.owned.leishen_zeus = earned;
      account.inherit.bound = "leishen_zeus";
    }
    // 乙号扩过仓库、有两辆车、花掉过星钻，甲号是新号，两端都要读到自己的那份。
    if (!manual && id === accounts.B.id) {
      account.inherit.owned.leishen_zeus = earned;
      Object.assign(account, { diamonds: 1230, stashCap: 80, garage: ["meteor", "kite"] });
    }
    await store.writeAccount(account, null);
  }
  // 只计本进程内真实文件 KV 的账号写耗时，跳过测试种子和读档。
  const writes = [];
  if (spend) {
    const write = KvStoreAdapter.prototype.writeAccount;
    KvStoreAdapter.prototype.writeAccount = async function (...args) {
      const start = performance.now();
      const saved = await write.apply(this, args);
      writes.push(Number((performance.now() - start).toFixed(2)));
      return saved;
    };
  }
  // 与试玩服相同，先校验四图。仅历史综合回归包装了战斗工厂，它仍需预解路径。
  const { prepareMaps } = await load("src/server/maps/prepare_maps.ts");
  await prepareMaps(batch ? "staged" : "demand");
  game = createGameServer(MainRoom);
  // 仅对本次隔离测试服务器模拟双向延迟，避免把浏览器加载时间计作网络时延。
  if (process.argv.includes("--rtt150")) {
    // 默认进图也要在同样延迟下验证断网恢复，手测仍禁用模拟延迟。
    assert.ok(!manual && (navigation || ["--long-outage", "--quit-outage", "--seat-ended"].some(flag => process.argv.includes(flag))));
    game.simulateLatency(150);
    console.info(shibuya ? "PF37E RTT 150ms" : "PF37D RTT 150ms");
  }
  await game.listen(0, "127.0.0.1");
  await new Promise(resolve => web.listen(0, "127.0.0.1", resolve));
  const port = game.transport.server.address().port;
  const http = web.address().port;
  if (manual && navigation && !webMode) {
    // 只给这次本地文件 KV 的临时甲号最高境界。退出游戏时一并关闭本轮回环服务。
    const profile = join(scratch, "desktop");
    mkdirSync(profile);
    const env = { ...process.env, APPDATA: profile, LOCALAPPDATA: profile, XIUXIAN_SIDECAR_NODE: process.execPath };
    const exe = process.env.GODOT_BIN ?? process.env.GODOT ?? "E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64.exe";
    const args = ["--path", project, "--log-file", join(profile, "manual.log"), "--", "--xiuxian-desktop",
      // 手动路线保留进退图快捷按钮，普通启动和自动联验使用大厅传送门。
      routeArg, "--room-shortcuts", "--server=http://127.0.0.1:" + port, "--debug-player=" + manualTickets.A,
      "--content-manifest=http://127.0.0.1:" + http + "/content_manifest.json"];
    await new Promise((finish, fail) => {
      const gameWindow = spawn(exe, args, { cwd: project, env, stdio: "ignore" });
      gameWindow.once("error", fail);
      gameWindow.once("exit", code => code === 0 ? finish() : fail(new Error("试玩窗口退出码 " + code)));
    });
  } else if (manual) {
    await keepManualPage(port, http);
  } else if (inheritRoute) {
    // 独立走传承取证，避免其他路线的固定账号断言和进退图干扰。
    assert.ok(!webMode && !gateMap && !nyc);
    await inheritRoute.run(inheritId, { launch, port, http, accountReady, matchMaker, accounts, children,
      command, rows, snapshot, until, project, scratch });
  } else if (spend) {
    async function probe(client, event) {
      const start = rows.length;
      command(client, event);
      const result = await until(event, () => rows.slice(start).find(r => r.client === client && r.event === event));
      assert.ok(!result.fail, JSON.stringify(result));
      return result.book;
    }
    // 界面看到的和正式存档要一致。重校、定制的结果是随机的，只核对件数。
    async function saved() {
      const { value } = await new KvStoreAdapter({ kv, userId: accounts.A.id }, { log() {} }, "spend").readAccount();
      return { stash: value.stash.length, garage: value.garage, cap: value.stashCap, credits: value.lingshi,
        orders: value.weekly.orders, bound: value.inherit.bound, count: value.inherit.owned.liuxia_fuxianling.cnt };
    }
    let other, expected;
    for (const relogin of [false, true]) {
      // 第二轮使用新进程、新目录和新房间，不能靠当前进程缓存或上一轮快照通过。
      const start = rows.length;
      for (const client of ["A", "B"]) {
        launch(client, port, http);
        await until("大厅授权", () => snapshot(client, r =>
          r.ready && r.map === "lobby" && r.account && r.balance === (relogin && client === "A" ? expected.credits : accounts[client].balance), start));
      }
      const rooms = await matchMaker.query({});
      assert.equal(rooms.length, 1);
      const room = matchMaker.getLocalRoomById(rooms[0].roomId);
      assert.equal(room.clients.length, 2);
      if (!relogin) {
        other = await probe("B", "ledger");
        const a = snapshot("A", r => r.ready && r.account);
        const offset = writes.length;
        const book = await probe("A", "spend");
        expected = await saved();
        assert.deepEqual(book, expected);
        assert.deepEqual({ ...expected, credits: 0 }, { stash: 2, garage: ["meteor"], cap: 70, credits: 0, orders: 1,
          bound: "liuxia_fuxianling", count: 1 });
        // 车价加第一次扩仓库是固定的，定制和重校另外还要花钱。
        assert.ok(expected.credits < accounts.A.balance - 38800 - 15000 && expected.credits >= 0);
        const ms = writes.slice(offset);
        console.info("SPEND KV ms", JSON.stringify(ms));
        assert.equal(ms.length, 6);
        room.clients[0].ref.terminate();
        await until("断线后恢复原座位", () => snapshot("A", r =>
          r.ready && r.account && r.self === a.self && r.round > a.round));
      }
      assert.deepEqual(await probe("A", "ledger"), expected);
      assert.deepEqual(await probe("B", "ledger"), other);
      for (const [client, instance] of children) {
        instance.expectedExit = true;
        command(client, "done");
      }
      await until("退出并释放空房", () => rows.slice(start).filter(r => r.event === "left").length === 2 &&
        !matchMaker.getLocalRoomById(rooms[0].roomId));
      await Promise.all([...children.values()].map(stopClient));
      children.clear();
    }
    console.info("SPEND PASS", webMode ? "web" : "pc", JSON.stringify(expected));
  } else {
    launch("A", port, http);
    const a = await accountReady("A");
    launch("B", port, http);
    const b = await accountReady("B");
    // 两端同时检查实际脚本读到的确认态。网页无参开机曾把雷神补为 99 份并改绑。
    const initial = { chain: ["tri", "sword", "ice"], granted: true, draws: 0,
      starter: { n: 1, cnt: 0, lv: 1, xp: 0, aw: 0 }, bound: "hualong", page_bound: "hualong",
      diamonds: 1000, stash_cap: 60, garage: [], week: [0, 0, 0], clock: true };
    const selected = zeusInput ? { has_zeus: true, zeus: earned, bound: "leishen_zeus", page_bound: "leishen_zeus" } :
      { has_zeus: false, zeus: {} };
    assert.deepEqual(a.profile_check, { ...initial, ...selected, ...(rideInput ? { starter: { ...initial.starter, lv: 10 } } : {}) });
    assert.deepEqual(b.profile_check, { ...initial, has_zeus: true, zeus: earned,
      diamonds: 1230, stash_cap: 80, garage: ["meteor", "kite"] });
    console.info("ACCOUNT VIEW PASS", JSON.stringify(b.profile_check.garage));
    assert.notEqual(a.self, b.self);
    assert.ok(!a.legacy && !b.legacy);
    await until("两端同房互见", () => snapshot("A", row => row.others === 1) && snapshot("B", row => row.others === 1));
    const rooms = await matchMaker.query({});
    assert.equal(rooms.length, 1);
    const room = matchMaker.getLocalRoomById(rooms[0].roomId);
    const seat = room.clients[0].sessionId;
    // 仅缩短等待降临的空场时钟，保留导演、伤害、唯一死亡原件、名册与实际落库。
    const event = (batch || aidView) && (await load("src/server/ai/event.ts")).CityBossEvent.current(room.session.world);
    // 隔离房只能推进共用活动时钟。给旧导演字段赋值会静默创建无效属性，探针随后永远等不到预告。
    if (batch || aidView) {
      assert.ok(event?.clock && Number.isSafeInteger(event.clock.deadline));
      event.clock.deadline = room.session.world.tick + 6000;
    }
    let restorePose, stand, firstRelic, restoredAt, restoredGeneration, otherRestored;
    let interruptedRound, seaItems, citySearch;
    let pickupCut, bankCut, bankStarts = 0;
    if (interruptLoot || zeusInput) {
      // 在隔离双席里比对出招时刻和正式回溯窗。只旁听，禁止为了通过而改渲染时钟或重复提交。
      const { combatRewindMs } = await load("src/server/combat/combat_history.ts");
      const { TICK_MS } = await load("src/shared/constants.ts");
      const stream = room.session.combat, input = stream.input;
      stream.input = function (s, tick, seq, intent) {
        const w = room.session.world;
        const timing = stream.handler.timing(s.seat);
        const windowMs = timing && combatRewindMs(timing.rttMs, timing.interpolationMs);
        const ok = input.call(this, s, tick, seq, intent);
        console.info("PF42 CAST TRACE", JSON.stringify({ tick, seq, id: s.seat.id, baseline: s.seat.baselineTick,
          kind: intent.kind, skill: intent.skill, render: intent.renderTick, age: (w.tick - intent.renderTick) * TICK_MS,
          windowMs, timing, ok }));
        return ok;
      };
    }
    function sever(label) {
      const at = rows.length, tick = room.session.world.tick;
      const actor = room.session.players.get(accounts.A.id);
      const peer = room.session.players.get(accounts.B.id);
      assert.ok(actor?.ready && actor.connected && peer?.ready && peer.connected);
      console.info("PF42 CUT", label, actor.recoveryId, tick);
      room.clients.find(c => c.sessionId === seat).ref.terminate();
      return { at, tick, round: actor.recoveryId, peer, peerRound: peer.recoveryId };
    }
    function verifyCut(cut) {
      const history = rows.slice(cut.at).filter(r => r.client === "A" && r.event === "snapshot");
      const blocked = history.findIndex(r => r.masked && r.saw_block && !r.saw_sync);
      const synced = history.findIndex((r, i) => i > blocked && r.saw_sync && r.masked);
      const open = history.findIndex((r, i) => i > synced && r.round > cut.round && r.ready && !r.masked && r.navigation);
      assert.ok(blocked >= 0 && synced > blocked && open > synced, "中断后未按顺序挡住输入、同步、恢复");
      assert.ok(!history.some(r => r.leaked_input || (r.navigation && r.masked)));
      assert.equal(history[open].self, a.self);
      assert.ok(cut.peer.connected && cut.peer.ready && cut.peer.recoveryId === cut.peerRound);
      assert.ok(room.session.world.tick > cut.tick && room.clients.some(c => c.sessionId === seat));
    }
    // 反复断开必须逐轮检查，不能拿第一次的挡板标记或上轮已就绪快照当成本轮恢复。
    async function reconnectAt(label, before, map, refs) {
      const start = rows.length;
      const tick = room.session.world.tick;
      const observer = room.session.players.get(accounts.B.id);
      const peerRound = observer.recoveryId;
      const peer = room.clients.find(c => c.sessionId !== seat);
      const cut = room.clients.find(c => c.sessionId === seat);
      assert.ok(cut && peer && observer.connected && observer.ready);
      cut.ref.terminate();
      const ready = await until(label, () => snapshot("A", r => r.round > before && r.self === a.self &&
        r.ready && r.account && r.map === map && r.refs === refs && !r.masked && r.navigation, start));
      const history = rows.slice(start).filter(r => r.client === "A" && r.event === "snapshot");
      const masked = history.findIndex(r => r.masked && r.saw_block && !r.saw_sync);
      assert.ok(masked >= 0 && ready.saw_block && ready.saw_sync && !ready.leaked_input, label + " 缺少本轮遮挡或重新同步");
      assert.ok(!history.some(r => r.masked && r.navigation), label + " 遮挡期间导航开放");
      assert.equal(ready.balance, a.balance);
      assert.deepEqual(ready.profile_check, a.profile_check);
      await until(label + " 确认恢复", () => room.session.players.get(accounts.A.id)?.ready, 3500);
      assert.ok(room.clients.includes(peer) && room.clients.some(c => c.sessionId === seat));
      assert.ok(observer.connected && observer.ready && observer.recoveryId === peerRound);
      assert.ok(room.session.world.tick > tick);
      console.info("PF42 INTERRUPT", label, JSON.stringify({ before, after: ready.round, peerRound,
        ticks: room.session.world.tick - tick, blocked: ready.saw_block, synced: ready.saw_sync }));
      return ready;
    }

    // 一次只发一条输入，使用真实房间通知，不依据本地按键判定施放成功。
    // 仅与本测试启动的甲页通信。网页退后台和画布左击共用匿名管道，不在电脑上抓取鼠标。
    function pageCommands() {
      const [, , , input, output] = children.get("A").engine.stdio;
      const replies = new Map();
      let rest = "", id = 0;
      output.setEncoding("utf8");
      output.on("data", chunk => {
        const frames = (rest + chunk).split("\0");
        rest = frames.pop();
        for (const f of frames) if (f) {
          const response = JSON.parse(f);
          if (response.id) replies.set(response.id, response);
        }
      });
      return async function tab(method, params, sessionId) {
        const n = ++id;
        input.write(JSON.stringify({ id: n, method, params, sessionId }) + "\0");
        const reply = await until("临时浏览器操作", () => replies.get(n), 5000);
        assert.ok(!reply.error, reply.error?.message);
        replies.delete(n);
        return reply.result;
      }
    }
    let leftClick;
    async function clickCombo() {
      if (!leftClick) {
        const tab = pageCommands();
        const { targetInfos } = await tab("Target.getTargets", {});
        const page = targetInfos.find(t => t.type === "page" &&
          t.url.startsWith("http://127.0.0.1:" + http + "/index.html?pf42a4-debug=1") && t.url.includes("client=A"));
        assert.ok(page);
        const { sessionId } = await tab("Target.attachToTarget", { targetId: page.targetId, flatten: true });
        const { cssVisualViewport: viewport } = await tab("Page.getLayoutMetrics", {}, sessionId);
        leftClick = async () => {
          for (const type of ["mousePressed", "mouseReleased"])
            await tab("Input.dispatchMouseEvent", { type, button: "left", buttons: type === "mousePressed" ? 1 : 0,
              x: viewport.clientWidth / 2, y: viewport.clientHeight / 2, clickCount: 1 }, sessionId);
        };
      }
      const offset = rows.length;
      command("A", "combo-mouse");
      const read = name => until(name, () => rows.slice(offset).find(r => r.client === "A" && r.event === name), 6000);
      if (!(await read("combo-focus")).locked) await leftClick();
      assert.ok((await read("combo-ready")).locked, "网页未锁定游戏画布");
      const first = performance.now();
      for (let i = 0; i < 4; i++) {
        await wait(Math.max(0, first + 365 * i - performance.now()));
        await leftClick();
      }
      const measured = await read("combo");
      console.info("PF59B6 画布", JSON.stringify(measured));
      assert.equal(measured.presses.length, 4);
      return measured;
    }
    async function act(client, name, event, expected) {
      const start = rows.length;
      command(client, name);
      const reply = await until(name, () => rows.slice(start).find(r => r.client === client && r.event === event), 12000);
      console.info("PF42C", name, JSON.stringify(reply));
      if (event === "cast") {
        // 触屏路线必须真的点到了该设备的按钮，不能只看同一招的成功回执。
        if (touchAwake) assert.equal(reply.touch, true);
        assert.equal(reply.receipt.ok, true);
        assert.equal(reply.receipt.skill, expected ?? { spell: 249, quake: 4, dragon: 81, volt: 241, heat: 1, breath: 3, qi: 9, jab: swordAwake || (fromGround && client === "A") ? 267 : 259, awaken: 275, finale: swordAwake ? 16 : 8 }[name]);
      } else if (event === "equipped") assert.ok(reply.ok);
      return reply;
    }
    // 东京、旧金山与涩谷搜撤分别验证实际亮门，先核实客户端收到本轮阵位，再用测试席站阵。
    // 沿用正式时钟、图版本、背包和离场条件，不能发伪造的完成包或从客户端提交结算。
    const lairExited = new Set();
    async function leaveByGate(client) {
      const owner = room.session.players.get(accounts[client].id);
      const { world: w, raid } = room.session;
      const status = () => owner.combat && raid?.status(owner.combat.seat);
      // 每席首次分别走牛魔与机卫开启的镇守阵。热进开启新行程，仍按普通免费阵读条。
      const bossExit = lairBattle && !dragonBattle && !lairExited.has(client);
      const kind = bossExit ? "boss" : "gate";
      const free = () => status()?.gates?.find(g => g.active && g.kind === kind &&
        (!bossExit || g.id === (client === "A" ? "lair.0" : "lair.1")));
      let gate = await until(target + " 本轮免费阵", free, 18000);
      await wait(700);
      const label = sf ? "sf-raid" : tokyo ? "tokyo-raid" : "city-raid";
      const view = await act(client, "inspect-" + label, label);
      assert.equal(view.round, owner.recoveryId);
      assert.ok(view.gates.includes("gate:" + gate.id), "客户端必须显示正在生效的本图撤离阵");
      const step = w.step, id = owner.entityId, round = owner.recoveryId, begin = w.tick;
      // 只隔离测试席站阵时的营地仇恨，进入实图、重连及运动验证均保留正式房工厂。
      const motion = owner.motion;
      assert.ok(motion && !Object.hasOwn(motion, "lastAppliedMode"));
      Object.defineProperty(motion, "lastAppliedMode", { configurable: true, get: () => 2 });
      try {
        w.step = function(tick) {
          step.call(w, tick);
          if (owner.recoveryId !== round || !owner.combat || status()?.result) return;
          if (!status()?.gates?.some(g => g.active && g.kind === kind && g.id === gate.id)) gate = free();
          if (gate) [w.x[id], w.y[id], w.z[id]] = gate.position;
        };
        await until(target + " 完成撤离并由客户端申请回厅", () => owner.recoveryId > round, 32000);
        assert.ok(w.tick - begin >= (bossExit ? 100 : 120), "撤离读条提前完成");
        if (bossExit) {
          lairExited.add(client);
          console.info("PF59C2 镇守阵离场", client, gate.id, w.tick - begin);
        }
        console.info(sf ? "PF42A4 SFGATE EXIT" : tokyo ? "PF42A4 TOKYO EXIT" : "PF42A4 CITY EXIT", client, round, w.tick - begin);
      } finally {
        w.step = step;
        delete motion.lastAppliedMode;
      }
    }
    async function lift() {
      command("A", "lift");
      const mode = () => room.session.players.get(accounts.A.id).motion.lastAppliedMode;
      await until("房间确认空战托举", () => [4, 5].includes(mode()), 4500);
      console.info("PF42C AIR", mode());
    }
    if (batch) await act("B", "equip-ice", "equipped");
    command("A", "unsupported");
    await until("未接其他图不能进入", () => rows.some(row => row.command === "unsupported" && !row.accepted));
    if (crossMap) {
      // 纽约已有正式入口。未知图仍须拒绝，不能切回旧单机图。
      const check = await act("A", "unsupported-map", "command");
      assert.equal(check.accepted, false);
    }
    corrupt = true;
    let after = rows.length;
    command("A", "enter");
    await until("失败进图持有下载引用", () => snapshot("A", row => !row.ready && row.refs === 1, after));
    await until("真包失败原座位恢复、引用回滚", () =>
      snapshot("A", row => row.ready && row.map === "lobby" && row.round === a.round && row.refs === 0, after));
    corrupt = false;
    if (interruptTour) {
      const downloading = rows.length;
      deferDownload = true;
      command("A", "enter");
      await until("下载中持有纽约内容引用", () => resumeDownload &&
        snapshot("A", row => !row.ready && row.refs === 1, downloading));
      assert.equal(room.session.players.get(accounts.A.id).recoveryId, a.round);
      const pending = reconnectAt("纽约地图下载中断", a.round, "lobby", 0);
      // 断线发生在下载期间，正常文件晚到也不能让旧请求越过新基线。
      await wait(350);
      resumeDownload();
      const restored = await pending;
      assert.equal(restored.ny_refs, 0);
      await wait(450);
      assert.equal(room.session.players.get(accounts.A.id).recoveryId, restored.round);
    }

    if (seaBattle && process.argv.includes("--sf-giant")) {
      // 双浏览器下载期间也会走活动钟，只延长本轮首次空闲，让巨卫击杀与活动抽签成为两个可区分的事件。
      const { YuantongRoom } = await load("src/server/ai/yuantong_boss.ts");
      const step = YuantongRoom.prototype.step;
      YuantongRoom.prototype.step = function() {
        if (this.w === room.session.world && this.clock.phase === "IDLE") {
          this.clock.deadline = Math.max(this.clock.deadline, this.w.tick + 12000);
          YuantongRoom.prototype.step = step;
        }
        return step.call(this);
      };
    }
    // 固定复现东京西侧真出生点，只替换甲号首次进图的抽签，出生高度、移动授权和塔楼碰撞仍用原实现。
    if (rideInput && tokyo && process.argv.includes("--edge-ride")) {
      const game = room.session.raid, open = game.tokyoRaid;
      game.tokyoRaid = function() {
        const source = open.call(this);
        this.tokyoRaid = open;
        return { ...source, spawn: () => {
          const point = source.spawn({ uint: () => 6 });
          assert.equal(point.x, -484);
          assert.equal(point.z, -180);
          console.info("PF59B12 东京硬边", JSON.stringify(point));
          return point;
        } };
      };
    }
    after = rows.length;
    command("A", "enter");
    const city = await until("真实门入口加载目标图并确认同房切图", () =>
      snapshot("A", row => row.ready && row.map === target && row.real_way && row.refs === 1 && row.others === 0, after));
    await until("B 仍在大厅视图", () => snapshot("B", row => row.ready && row.map === "lobby" && row.round === b.round && row.others === 0, after));
    assert.equal(city.self, a.self);
    // 非飞行路线原本不输出校正距离，复用现有探针，避开巨像自己的采样窗口。
    const measureDrift = process.argv.includes("--rtt150") && !giantBattle && !process.argv.includes("--air");
    if (measureDrift) await act("A", "drift-on", "drift-on");
    if (crossMap) {
      // 甲号留在东京，乙号先进入涩谷，再返厅进入东京。每次都从当前两端取证，不能复用历史快照。
      const inspect = async (client, expected, count, refs) => {
        const state = await act(client, "inspect-map", "inspection");
        assert.equal(state.self, client === "A" ? a.self : b.self);
        assert.equal(state.balance, accounts[client].balance);
        assert.equal(state.map, expected);
        assert.equal(state.others, count);
        assert.ok(state.ready && state.account && !state.legacy);
        assert.deepEqual(state.packs, refs);
        if (expected !== "lobby") assert.ok(state.real_way && state.motion);
        assert.equal(matchMaker.getLocalRoomById(rooms[0].roomId), room);
        assert.equal(room.clients.length, 2);
      };
      const start = rows.length;
      command("B", "enter-city");
      const split = await until("同房异图", () => snapshot("B", r =>
        r.ready && r.map === "city" && r.real_way && r.others === 0, start));
      await inspect("A", target, 0, [0, 1]);
      await inspect("B", "city", 0, [1, 0]);
      command("B", "return");
      const hub = await until("乙号卸载涩谷", () => snapshot("B", r =>
        r.ready && r.round > split.round && r.map === "lobby" && r.refs === 0));
      await inspect("B", "lobby", 0, [0, 0]);
      const meet = rows.length;
      command("B", "enter");
      const together = await until("两人汇合东京", () => snapshot("B", r =>
        r.ready && r.round > hub.round && r.map === target && r.others === 1, meet));
      await until("东京双方互见", () => snapshot("A", r => r.ready && r.map === target && r.others === 1, meet));
      await inspect("A", target, 1, [0, 1]);
      await inspect("B", target, 1, [0, 1]);
      const leave = rows.length;
      await leaveByGate("B");
      await until("乙号卸载东京", () => snapshot("B", r =>
        r.ready && r.round > together.round && r.map === "lobby" && r.refs === 0, leave));
      await until("甲号清掉离图玩家", () => snapshot("A", r =>
        r.ready && r.round === city.round && r.others === 0, leave));
      await inspect("B", "lobby", 0, [0, 0]);
      console.info("PF42A4 SPLIT PASS", split.round, together.round);
    // 纽约观光步行单查脚面与静态盒；指定飞行时用三图相同的真实输入与拒绝计数。
    } else if (nyc && !process.argv.includes("--air") && !process.argv.includes("--maneuver")) {
      assert.ok(city.motion && city.ny_refs === 1 && !city.legacy);
      const w = room.session.world;
      const { nycMap } = await load("src/server/maps/nyc_package.ts");
      const { createWorldSolids } = await load("src/server/maps/world_solids.ts");
      const view = createWorldSolids(nycMap());
      const owner = room.session.players.get(accounts.A.id);
      const id = owner.entityId;
      assert.ok(owner.motion && !owner.combat);
      const begin = rows.length;
      command("B", "enter");
      const here = r => r.ready && r.map === target && r.motion && r.real_way && r.others === 1 &&
        r.ny_refs === 1 && r.refs === 1 && !r.legacy;
      await until("纽约同房相互可见", () => snapshot("A", here, begin) && snapshot("B", here, begin));
      assert.equal(room.session.players.get(accounts.B.id).combat, undefined);
      const start = rows.length;
      const sample = await act("A", "nyc-walk", "nyc-walk");
      await until("纽约旁观席看到真实位移", () => snapshot("B", r => here(r) && r.displaced, start));
      const foot = view.floorAt(w.x[id], w.z[id], w.y[id]);
      const offset = Math.hypot(w.x[id] - sample.x, w.y[id] - sample.y, w.z[id] - sample.z);
      console.info("PF42A4 NYC", JSON.stringify({ sample, foot, offset, seat: id }));
      assert.ok(sample.grounded && sample.moved > 1 && Math.abs(sample.floor - sample.y) < 0.1);
      assert.ok(Math.abs(foot - w.y[id]) < 0.1 && offset < 0.25);
      assert.equal(room.clients.length, 2);
      if (interruptTour) {
        // 走过一段后再开始下一次真实按键，以房间坐标变化而非本机按键回执作为断开时点。
        const x = w.x[id], z = w.z[id];
        command("A", "nyc-walk");
        await until("房间已收到移动", () => Math.hypot(w.x[id] - x, w.z[id] - z) > 1, 3000);
        const moved = await reconnectAt("纽约步行中断", city.round, target, 1);
        interruptedRound = moved.round;
        assert.ok(moved.motion && moved.real_way && moved.ny_refs === 1);
      }
      const leave = rows.length;
      command("B", "return");
      await until("纽约乙号返厅、甲号原轮次隔离", () =>
        snapshot("B", r => r.ready && r.map === "lobby" && r.refs === 0 && r.others === 0, leave) &&
        snapshot("A", r => r.ready && r.map === target && r.round === (interruptedRound ?? city.round) && r.others === 0, leave));
    } else if (navigation) {
      assert.ok(city.motion, "缺少权威坐标或本轮移动能力");
      // 同一回合加入第二视角，直接读取远端标记的目标变化，避免把自身预测当成同步。
      // 修士仅在图内恰好一个真人时刷新，另一真实连接留在大厅，不能绕过正式人数判断强行生成。
      if (!windInput && !brawlInput) {
        command("B", "enter");
        await until(target + " 双端就绪", () => snapshot("B", row => row.map === target && row.ready && row.motion && row.others === 1));
      }
      // 纽约只有同房观光。飞行仍需两席分别过真坐标许可，不能接入其他地图的战斗或掉落。
      if (nyc) {
        assert.equal(city.ny_refs, 1);
        for (const client of ["A", "B"]) assert.equal(room.session.players.get(accounts[client].id).combat, undefined);
      }
      // 东京同样使用正式空战与权威蓝池，不能跳过起跳或只对照本地预测。
      if (process.argv.includes("--air")) {
        // 真实输入与 F 路线分开计数，低境界不得获得空战权，悬空角色必须经地形接触返回地面。
        const jumpStart = rows.length;
        const samples = ["A", "B"].map(client => {
          const motion = room.session.players.get(accounts[client].id).motion;
          const original = motion.apply;
          const state = { client, accepted: new Set(), rejected: 0, peak: 0 };
          let ground;
          motion.apply = function (world, id, birth, request) {
            ground ??= world.y[id];
            const ok = original.call(this, world, id, birth, request);
            if (ok) {
              state.accepted.add(request.mode);
              state.peak = Math.max(state.peak, world.y[id] - ground);
            } else if (++state.rejected <= 3) {
              console.info("PF37F REJECT", JSON.stringify({ client, tick: this.lastTick,
                mode: this.state, from: [world.x[id], world.y[id], world.z[id]], to: request, credit: this.budget?.credit }));
            }
            return ok;
          };
          command(client, "jump");
          return { state, motion, original };
        });
        await until("两档空格落地", () => rows.slice(jumpStart).filter(row => row.event === "jump").length === 2, 12000);
        const jumps = samples.map(({ state, motion, original }) => {
          motion.apply = original;
          const row = rows.slice(jumpStart).find(r => r.event === "jump" && r.client === state.client);
          const result = { ...row, ...state, accepted: [...state.accepted], last: motion.state?.mode };
          console.info("PF37F JUMP", JSON.stringify(result));
          return result;
        });
        for (const r of jumps) {
          const high = r.client === "A";
          // 测试账号均装备拳，低境界和高境界都应走英雄托举；旧非英雄普跳由独立的服务端轨迹验算。
          assert.equal(r.realm, high ? 8 : sf ? 2 : 0);
          assert.ok(r.hero && r.light && r.air, "真实英雄空格起跳形态错误");
          assert.ok(r.landed && r.last === 0 && r.accepted.includes(0), "未真实落地");
          assert.ok(r.peak > 3 && r.rise > 3, "客户端或服务端无真实起跳高度");
          assert.ok(r.accepted.includes(4), "服务端未授予托举");
          assert.equal(r.rejected, 0, "起跳被拒");
          assert.equal(r.maxCorrection, 0, "合法起跳回拉");
        }
      }
      if (impact) {
        const me = room.session.players.get(accounts.A.id);
        const { world: w } = room.session;
        const force = me.motion.skill.forced, id = me.entityId;
        await until("落地动作已处理", () => me.ready && me.motion.lastAppliedMode === 0 && !force.active, 5000);
        const offset = rows.length, start = w.tick, original = [w.x[id], w.y[id], w.z[id]];
        // 仅在本地测试房设置一次确定方向的受击，伤害来源另由 SDK 怪物攻击实测。位移和碰撞都由正式房逐步计算。
        const dir = { x: original[0] < 0 ? 1 : -1, y: 0, z: 0 };
        const end = force.hit(start, { dir, away: dir, heavy: false, kb: 3 });
        assert.ok(Number.isSafeInteger(end) && end > start);
        const own = r => r.event === "forced" && r.client === "A" && r.start === start && r.round === city.round;
        // 合成的一次推力不在真实伤害账本内，故不在导演的受击席集合中。仅驱动这一段的正式步进，
        // 后续若出现独立的真实怪物攻击，立即交还给导演，不覆盖实战时钟。
        const stream = room.session.combat, before = stream.beforeRecord;
        let done;
        try {
          stream.beforeRecord = function(tick) {
            if (tick <= end && force.status(w.x[id], w.y[id], w.z[id])?.start === start) force.step(tick);
            return before.call(this, tick);
          };
          done = await until("本人进入受击并收到结束点", () =>
            rows.slice(offset).find(r => own(r) && !r.active && r.step >= end), 8000);
        } finally {
          stream.beforeRecord = before;
        }
        const received = rows.slice(offset).filter(own);
        assert.ok(received.some(r => r.active && r.controlled && !r.air));
        assert.ok(!done.controlled && !done.air);
        const error = Math.hypot(...done.pos.map((n, i) => n - done.goal[i]));
        const moved = Math.hypot(done.pos[0] - original[0], done.pos[2] - original[2]);
        console.info("PF37 IMPACT", JSON.stringify({ start, end, received: received.length, moved, error }));
        assert.ok(moved > 0.35 && moved < 0.55 && error < 0.02);
        await wait(400);
        assert.ok(!rows.slice(offset).some(r => r.event === "forced" && r.client === "B" && r.start === start),
          "旁观席收到了别人的受击控制");
        assert.ok(Math.hypot(w.x[id] - done.goal[0], w.z[id] - done.goal[2]) < 0.05, "旧输入覆盖受击终点");
      }
      if (critView) {
        // 隔离房间在判伤之后的下行入口注入等额普通、暴击样本，实际气血与存档不变。
        // 使用两端的当前实体代次，经过正式二进制编解码、可见性过滤、Godot 通知与飘字池。
        const { CombatKind } = await load("src/shared/combat_event.ts");
        const { raid: game, world: w } = room.session;
        const orig = game.step;
        const counts = () => Promise.all(["A", "B"].map(c => act(c, "pops", "pops")));
        await until("甲号看到乙号", () => snapshot("A", r => r.map === target && r.ready && r.others === 1));
        const [first, observer] = await counts();
        try {
          for (const [n, crit] of [false, true].entries()) {
            let sent;
            game.step = function (tick, emit) {
              orig.call(game, tick, emit);
              if (sent === undefined) sent = emit({ kind: CombatKind.DAMAGE, tick, castSeq: n + 1,
                claimSeq: 0, hitIndex: 0, skill: 1, id: b.self, incarnation: w.incarnation[b.self],
                source: a.self, sourceIncarnation: w.incarnation[a.self], amount: 10, hpAfter: 90, crit });
            };
            await until("服务端发出样本", () => sent !== undefined, 3000);
            assert.equal(sent, true);
            let pop, remote;
            for (let i = 0; i < 8; i++) {
              await wait(240);
              [pop, remote] = await counts();
              if (pop.total > first.total + n) break;
            }
            assert.equal(pop.total - first.total, n + 1);
            assert.equal(pop.critical - first.critical, Number(crit));
            assert.deepEqual(remote, observer);
          }
          console.info("PF59B2 DISPLAY PASS", webMode ? "web" : "pc");
        } finally {
          game.step = orig;
        }
      }
      if (giantBattle) {
        await (await import("./city_battle.mjs")).verifyGiant({ room, load, act, accounts, wait, until });
      } else if (seaBattle || lairBattle) {
        const { joinOptions } = await load("src/shared/identity.ts");
        const { connectGame } = await load("src/client/network.ts");
        const { ByteWriter } = await load("src/shared/bytes.ts");
        const { BIN, Intent, writeUplinkInput } = await load("src/shared/protocol.ts");
        const battleMap = lairBattle ? (await load("src/shared/map_tokyo_tower.ts")).MAP_TOKYO_TOWER :
          (await load("src/shared/map_sfgate.ts")).MAP_SFGATE;
        const clients = [], peers = [], issues = [];
        async function helpers() {
          // 不替换当前地图的战斗来源。每个辅助席都从真实 SDK 大厅完成换图和基线确认。
          for (let n = 0; n < (lairBattle && !dragonBattle ? 6 : 18); ++n) {
            const id = (lairBattle ? "main-check-lair-" : "main-check-sea-") + n;
            const store = new KvStoreAdapter({ kv, userId: id }, { log() {} }, "seed");
            await store.writeAccount({ ...createAccount(id), lv: 90 }, null);
            let tick = 0, round = 0, seq = 0, entered = false;
            function ack() {
              c.sendBytes(writeUplinkInput(new ByteWriter(96), {
                ackTick: tick, recoveryId: round, inputSeq: ++seq, intent: Intent.NONE,
              }));
            }
            assert.equal(joining, undefined);
            joining = id;
            const c = await connectGame({ endpoint: "http://127.0.0.1:" + port, join: joinOptions(), combat: true,
              onBaseline(view, ctx) {
                round = ctx.recoveryId; tick = view.baselineTick; seq = Math.max(seq, view.lastReceivedInputSeq);
              },
              onApplied: ack,
              onMessage(type, packet) {
                if (type === BIN) { tick = Math.max(tick, packet.tick); ack(); }
                if (type === "game:raid-state" && packet.recoveryId === round && (lairBattle ? round > 1 : packet.sf)) entered = true;
                if (typeof type === "string" && type.includes("scene"))
                  console.info(lairBattle ? "PF59C2 切图" : "PF59D3 切图", n, type, packet?.ok, packet?.reason, round);
              },
              onError(e) { issues.push(e.message); },
            });
            clients.push(c);
            await c.ready;
            assert.equal(c.roomId, room.roomId, "辅助席另开了房间");
            // SDK ready 早于账号和首次确认在服务器装好，过早切图会被正确拒绝。
            const joined = room.session.players.get(id);
            await until("协助者账号和大厅确认 " + n, () => joined?.ready && !joined.requiredAck &&
              room.session.saves.movementLevel(joined.sessionId, joined.userId) === 90, 10000);
            assert.ok(c.switchScene(target, battleMap.mapVersion));
            await until("辅助席进入同图 " + n, () => entered || issues.length, 10000);
            assert.deepEqual(issues, []);
            const p = room.session.players.get(id);
            assert.ok(p?.combat && p.ready && !p.requiredAck);
            peers.push(p);
          }
          console.info(lairBattle ? "PF59C2 同房辅助席" : "PF59D3 同房辅助席", peers.length);
          return peers;
        }
        async function recover() {
          const kept = await reconnectAt(lairBattle ? "东京镇守战中原席重连" : "渊瞳活动中原席重连", interruptedRound ?? city.round, target, 1);
          interruptedRound = kept.round;
          return kept;
        }
        try {
          const ctx = { room, load, until, act, accounts, wait, recover, helpers };
          if (dragonBattle) await (await import("./tokyo_battle.mjs")).verifyDragon(ctx);
          else if (lairBattle) await (await import("./tokyo_battle.mjs")).verifyLairs(ctx);
          else seaItems = await (await import("./sf_battle.mjs")).verifySeaBattle(ctx);
          assert.deepEqual(issues, []);
        } finally {
          await Promise.allSettled(clients.map(c => c.leave()));
        }
      } else if (fromGround) {
        const mode = client => room.session.players.get(accounts[client].id).motion.lastAppliedMode;
        const ready = client => [4, 5].includes(mode(client));
        const state = () => room.session.raid.status(room.session.players.get(accounts.A.id).combat.seat);
        await wait(650);
        for (const client of ["A", "B"]) {
          const base = await act(client, "ground-state", "ground-state");
          assert.equal(base.ground, true);
          assert.equal(base.realm, client === "A" ? 8 : 0);
          // 甲号满级，另验地面直接按技能键也会腾空放出。
          await act(client, client === "A" ? "skill-z" : "jab", "cast", client === "A" ? 10 : undefined);
          await until("地面攻击进入正式空战", () => ready(client), 3500);
          const next = await act(client, "ground-state", "ground-state");
          assert.ok(next.air && !next.ground);
          console.info("PF59B11 GROUND PASS", client, next.realm, mode(client));
        }
      } else if (windInput) {
        await lift();
        await (await import("./rival_battle.mjs")).verifyWind({ room, accounts, act, until, wait });
      } else if (meleeCase) {
        // 仅在独立拳剑路线监听本轮收发，常规对拼与觉醒验收仍用原先的入口。
        await lift();
        await wait(650);
        await (await import("./melee_battle.mjs")).verifyMelee({ room, accounts, load, act, until, wait, rows, command,
          meleeCase, swordAwake, counterInput: meleeCase === "counter" });
      } else if (brawlInput) {
        await lift();
        await (await import("./rival_battle.mjs")).verifyBrawl({ room, accounts, load, act, until, wait, counterInput });
      } else if (ramInput) {
        const actor = room.session.players.get(accounts.A.id).motion;
        const apply = actor.apply;
        let accepted = 0, rejected = 0;
        actor.apply = function(...args) {
          const ok = apply.apply(this, args);
          if (ok) accepted++;
          else {
            rejected++;
            if (rejected <= 3) console.info("PV05 REJECT", this.lastTick, args[3]);
          }
          return ok;
        };
        try {
          const sample = await act("A", "ram-flight", "ram-flight");
          console.info("PV05", JSON.stringify({accepted, rejected, ...sample}));
          assert.ok(accepted > 10 && sample.peak > 100 && sample.holes > 0 && sample.applied > 0,
            "未命中可破坏实楼或未收到战损增量");
          assert.equal(rejected, 0, "穿楼时移动被拒");
          assert.equal(sample.frames, 0, "穿楼出现非预期校正");
          assert.equal(sample.rollbacks, 0, "预测开洞被撤销并退回");
        } finally {
          actor.apply = apply;
        }
      } else if (awakeInput) {
        // 连段失败时区分移动授权、起手入队和真正的服务端回执，只观察本地临时房。
        if (rideInput && process.argv.includes("--ride-log")) {
          // 只在隔离进程透传原调用，记录首次撤销骑乘的调用链，区分导航、演出与技能主动下座。
          for (const [path, name, method] of [["ride", "DragonRide", "stop"], ["pose", "DragonPose", "abort"], ["runtime", "DragonRuntime", "interrupt"]]) {
            const proto = (await load("src/server/combat/dragon_" + path + ".ts"))[name].prototype;
            const previous = proto[method];
            assert.equal(typeof previous, "function");
            let count = 0;
            proto[method] = function(...args) {
              if (++count < 35) console.info("PF59B12 STOP", method, room.session.world.tick,
                new Error().stack.split("\n").slice(2, 10).map(r => r.trim().replace(/\(.*[\\/]/, "(")).join("/"));
              return previous.apply(this, args);
            };
          }
        }
        if (rideInput || cycleTest || comboTest) {
          const { combat, players, world } = room.session;
          const actor = players.get(accounts.A.id);
          const send = combat.emit, input = combat.input;
          combat.input = function(stream, tick, seq, cmd) {
            const ok = input.call(this, stream, tick, seq, cmd);
            // 仅在临时实房核对松手引用的起手号和显示步。
            if (stream === actor.combat && cmd.kind === "release") console.info("PF59B5 松手", JSON.stringify({ tick, seq, cmd, ok }));
            if (stream === actor.combat && cmd.kind === "cast") console.info("PF59B5 起手",
              JSON.stringify({ tick, seq, cmd, ok, mode: actor.motion.lastAppliedMode, lag: world.tick - cmd.renderTick }));
            return ok;
          };
          combat.emit = function(event) {
            if (event.kind === 4 && event.id === actor.entityId) console.info("PF59B5 回执", JSON.stringify(event));
            return send(event);
          };
        }
        await lift();
        await wait(500);
        const state = id => room.session.raid.status(room.session.players.get(id).combat.seat);
        const self = () => state(accounts.A.id);
        const peer = () => state(accounts.B.id);
        async function combo(awake) {
          const start = (swordAwake ? 267 : 259) + (awake ? 4 : 0);
          const input = comboMouse ? await clickCombo() : await act("A", "combo-j", "combo");
          if (comboMouse) assert(input.captured);
          assert.equal(input.active, awake);
          assert.equal(input.weapon, swordAwake ? "sword" : "fist");
          assert(input.strikes.every(r => r.ok));
          assert.deepEqual(input.strikes.map(r => r.skill), [start, start + 1, start + 2, start + 3]);
          assert.equal(new Set(input.strikes.map(r => r.castSeq)).size, 4);
          console.info("PF59B6 四段", input.weapon, awake, input.presses);
        }
        if (comboTest) await combo(false);
        else await act("A", "jab", "cast");
        async function transform() {
          await wait(1100);
          assert.equal((await act("A", "transform", "form")).active, "hualong");
        }
        if (rideInput && !reverseRide) await transform();
        if (cycleTest) {
          // 以真实时间等每段收招，不改冷却。先验证普通四槽，再进入原有觉醒与重连路线。
          await wait(1100);
          const opening = await act("A", swordCycle ? "qi" : "heat", "cast", swordCycle ? 9 : 1);
          await wait(2550);
          await act("A", "skill-z", "cast", swordCycle ? 10 : 2);
          // 苍鸿剑气在 120 步后自动收尾，另有 6 步命中窗。按起手回执等房间结清，绝不重发已拒的 Q。
          if (swordCycle) await until("剑气自动收尾", () => room.session.world.tick >= opening.receipt.tick + 128, 6000);
          else await wait(2100);
          await act("A", swordCycle ? "blade-q" : "breath", "cast", swordCycle ? 11 : 3);
          await wait(2600);
          await act("A", swordCycle ? "blade-r" : "quake", "cast", swordCycle ? 12 : 4);
          await wait(6000);
        }
        if (focusInput) {
          // 按 V 从空槽蓄满，整段不用补槽。
          await wait(1100);
          await until("本人能力同步", () => self()?.focus === "idle", 5000);
          const before = self()?.awaken;
          await act("A", "gather-down", "focus-key");
          await until("主动聚气", () => self()?.focus === "gather", 3000);
          await until("真实攒满并自动觉醒", () => self()?.awake > 0, 20000);
          const released = await act("A", "gather-up", "focus-key");
          assert.ok(!peer()?.awake && !peer()?.awaken);
          console.info("PF59B11 FOCUS PASS", before, self()?.awake, released.focus);
        } else {
          // 只在测试服给已验证普攻的满级甲号补足槽。正常攒满由 production 用真实命中验证，
          // 这里隔离随机刷怪，专测按键、回执、同席恢复和大招收尾。恢复前就撤掉测试钩子。
          const { Awaken } = await load("src/server/combat/awaken.ts");
          const step = Awaken.prototype.step;
          try {
            Awaken.prototype.step = function(tick, level) {
              step.call(this, tick, level);
              if (level === 90 && !this.active(tick)) this.hit(tick, 100);
            };
            await until("甲号攒满觉醒", () => self()?.awaken === 100, 3000);
          } finally {
            Awaken.prototype.step = step;
          }
          await wait(950);
          const start = await act("A", "awaken", "cast");
          assert.equal(start.weapon, swordAwake ? "sword" : "fist");
        }
        await until("房间进入觉醒", () => self()?.awake > 0);
        assert.ok(!peer()?.awake);
        if (rideInput) {
          // 两种顺序都从真实键位进入骑乘，重连后不得重开觉醒或把邻座切成骑手。
          if (reverseRide) {
            await wait(800);
            await transform();
          }
          await until("驭龙上座", () => self()?.ride?.phase === "ready", 6500);
          assert.equal(self().inherit, "hualong");
          assert.ok(!peer()?.ride);
          await wait(500);
          const actor = room.session.players.get(accounts.A.id).entityId;
          const { world } = room.session;
          const pos = () => [world.x[actor], world.y[actor], world.z[actor]];
          const from = pos();
          const moving = await act("A", "ride-move", "ride");
          const delta = pos().map((v, i) => v - from[i]);
          console.info("PF59B12 飞行", JSON.stringify(delta));
          assert.ok(moving.forced && moving.allowed && moving.local && moving.distance > 2 && moving.rise > 0);
          assert.ok(delta[1] > 0 && Math.hypot(delta[0], delta[2]) > 2);
          const inspect = client => act(client, "ride-state", "ride");
          const observer = await inspect("B");
          assert.ok(!observer.local && observer.others === 1);
          if (meters) {
            checkMeter(moving, "hualong");
            checkMeter(observer, "");
          }
          const before = self().awake;
          const kept = await reconnectAt("驭龙中断线恢复", city.round, target, 1);
          interruptedRound = kept.round;
          assert.ok(kept.awake_visible && self().awake > 0 && self().awake < before);
          await wait(350);
          // 同时记录原席与对端，看清是否房间已下座，避免把重连后的空状态归因于显示延时。
          console.info("PF59B12 恢复", JSON.stringify([before, self()?.awake, self()?.inherit, self()?.ride, world.tick]));
          await inspect("B");
          const seen = await inspect("A");
          assert.ok(seen.phase === "ready" && seen.local && seen.forced && seen.allowed);
          if (meters) {
            checkMeter(seen, "hualong");
            // 觉醒期只扣觉醒计时，本命暂停。核对同一私有时钟，不能把正常暂停判成重连复制。
            assert.equal(seen.meter.time, moving.meter.time);
            assert.ok(Math.abs(seen.meter.time * 20 - self().inheritInfo.time[0]) < 0.001);
            assert.ok(self().awake > 0 && self().awake < before);
          }
          for (const [key, skill] of reverseRide ? [["blade-q", 83], ["blade-r", 84]] : [["volt", 81], ["skill-z", 82]]) {
            console.info("PF59B12 出招前", JSON.stringify([key, world.tick, self()?.awake, self()?.inherit, self()?.ride, self()?.hp, pos()]));
            await inspect("A");
            await act("A", key, "cast", skill);
            await wait(2000);
          }
          await until("驭龙结束", () => !self()?.awake && !self()?.ride, 25000);
          await wait(700);
          const back = await inspect("A");
          assert.ok(!back.forced && !back.local && !back.phase && back.allowed);
          assert.equal((await inspect("B")).others, 0);
          console.info("PF59B12 RIDE PASS", reverseRide, kept.round);
        } else {
          await wait(2200);
          const initial = self().awake;
          const kept = await reconnectAt("觉醒中断线恢复", city.round, target, 1);
          interruptedRound = kept.round;
          // 只认本人刚解挡的快照，随后补到的状态不能通过这一断言。
          console.info("PF59B6 REJOIN", initial, self()?.awake, kept.round, kept.awake_visible);
          assert.equal(kept.awake_visible, true, "重连已开放输入但觉醒未恢复");
          const restored = await act("A", "awake-state", "awake-state");
          assert.ok(restored.active && restored.left > 0 && restored.left < initial && self().awake > 0);
          assert.ok(!(await act("B", "awake-state", "awake-state")).active);
          await lift();
          await wait(450);
          if (comboTest) await combo(true);
          if (cycleTest) {
            // 同席恢复后再次用原来的键位，四个槽都必须切到觉醒编号。
            await act("A", swordCycle ? "qi" : "heat", "cast", swordCycle ? 13 : 5);
            await wait(2400);
            await act("A", "skill-z", "cast", swordCycle ? 14 : 6);
            await wait(1700);
            await act("A", swordCycle ? "blade-q" : "breath", "cast", swordCycle ? 15 : 7);
            await wait(2200);
          }
          await act("A", "finale", "cast");
          await until("大招结束退觉醒", () => !self()?.awake, 10000);
          await wait(600);
          assert.ok(!(await act("A", "awake-state", "awake-state")).active);
          console.info("PF59B6 AWAKEN PASS", initial, restored.left, kept.round);
        }
      } else if (zeusInput) {
        await lift();
        const current = () => room.session.raid.status(room.session.players.get(accounts.A.id).combat.seat);
        await until("本人获得本命请求能力", () => current()?.inherit === "", 4000);
        const mode = await act("A", "transform", "form");
        assert.equal(mode.before, "");
        assert.equal(mode.bound, "leishen_zeus");
        assert.equal(mode.active, current().inherit);
        assert.equal(mode.active, "leishen_zeus");
        const peer = await act("B", "inspect-form", "form");
        assert.equal(peer.active, "");
        if (meters) {
          checkMeter(mode, "leishen_zeus");
          checkMeter(peer, "");
        }
        await wait(400);
        const receipt = await act("A", "volt", "cast");
        assert.equal(receipt.result, "cast-confirmed");
        if (meters) {
          await wait(340);
          const next = await act("A", "inspect-form", "form");
          checkMeter(next, "leishen_zeus");
          assert.ok(next.meter.time < mode.meter.time && next.meter.slots[0] > 0);
        }
        console.info("PF59B12 FORM PASS", receipt.receipt.skill);
      } else if (swordHold) {
        await lift();
        await wait(350);
        // 连续按住时由房间自动出剑。松手再按应沿用原剑气窗口，不能每次重开一套时钟。
        const { CanghongBlade } = await load("src/server/combat/canghong_hits.ts");
        const { release } = CanghongBlade.prototype, stops = [];
        CanghongBlade.prototype.release = function () {
          const held = this.qi?.held;
          release.call(this);
          if (held && !this.qi.held) stops.push({ first: this.qi.seq, waves: this.qi.n });
        };
        try {
          let previous;
          for (let n = 1; n <= 2; n++) {
            const reply = await act("A", "qi", "cast");
            assert.equal(reply.weapon, "sword");
            assert.equal(reply.result, "release-sent");
            await until("剑气松手 " + n, () => stops.length >= n, 2500);
            assert.equal(stops.length, n);
            const stop = stops[n - 1];
            assert.equal(stop.first, stops[0].first);
            if (!previous) assert.equal(stop.first, reply.receipt.castSeq);
            else assert.ok(reply.receipt.castSeq > previous.receipt.castSeq);
            assert.ok(stop.waves > (stops[n - 2]?.waves ?? 1) && reply.waves > (previous?.waves ?? 0));
            previous = reply;
          }
          console.info("PF59B5 QI PASS", JSON.stringify(stops));
        } finally {
          CanghongBlade.prototype.release = release;
        }
      } else if (holds) {
        // 日曜只接纳空战起手。用实际跳跃进入空战，等房间确认后再按技能，不能改姿态标记。
        await lift();
        // 进空战时角色和界面会切换，先等新姿态传回，再在当前显示步发起按键。
        await wait(350);
        // 只在隔离测试进程旁听正式房间动作。起手回执、更新瞄准、松手都要落在同一个动作上。
        const { RiyaoAction } = await load("src/server/combat/riyao_hits.ts");
        const { look, release } = RiyaoAction.prototype;
        // 区分发送完成与房间实际接纳，保留原始显示步，不改回溯窗口、不补发。
        const stream = room.session.combat, input = stream.input;
        stream.input = function (seat, tick, seq, intent) {
          const age = room.session.world.tick - intent.renderTick;
          const ok = input.call(this, seat, tick, seq, intent);
          console.info("PF59B4 INPUT", intent.kind, seq, age, ok);
          return ok;
        };
        const aims = new Map(), ended = [];
        RiyaoAction.prototype.look = function (dir) {
          const ok = look.call(this, dir);
          if (ok) aims.set(this, (aims.get(this) ?? 0) + 1);
          return ok;
        };
        RiyaoAction.prototype.release = function () {
          release.call(this);
          if (this.busy && this.released) ended.push(this);
        };
        try {
          if (interruptHold) {
            // 在房间已接纳瞄准、物理键尚未抬起时断开，确保中断的是进行中的招式。
            const start = rows.length;
            command("A", "heat");
            const action = await until("热视线已起手并跟踪瞄准", () => [...aims.keys()].find(
              v => v.move === "zy_heat" && v.busy && !v.released), 4500);
            assert.ok(!rows.slice(start).some(r => r.client === "A" && r.event === "key-state" && !r.down));
            const kept = await reconnectAt("热视线按住中断", city.round, target, 1);
            assert.ok(kept.motion && kept.real_way && !action.busy);
            interruptedRound = kept.round;
            await until("按键收回", () => rows.slice(start).some(r => r.client === "A" && r.event === "key-state" && !r.down), 4500);
            await wait(500);
            assert.equal(aims.size, 1, "旧按住动作在新轮次被再次接纳");
            assert.equal(ended.length, 0, "旧轮松手不应触发收尾");
          } else for (const [name, move] of [["heat", "zy_heat"], ["breath", "zy_brth"]]) {
            const n = ended.length;
            const result = await act("A", name, "cast");
            assert.equal(result.result, "release-sent");
            await until("房间收到松手 " + name, () => ended.length > n, 2500);
            const action = ended[n];
            assert.equal(action.move, move);
            assert.ok(aims.get(action) > 0, "起手后房间未收到瞄准更新");
            await until("房间结束持续技 " + name, () => !action.busy, 3500);
            assert.equal(ended.length, n + 1);
            console.info("PF59B4 HOLD PASS", name, "aims", aims.get(action), "release", ended.length - n);
          }
        } finally {
          stream.input = input;
          RiyaoAction.prototype.look = look;
          RiyaoAction.prototype.release = release;
        }
      } else if (aidView) {
        const { verifyBossView } = await import("./boss_view.mjs");
        await verifyBossView({ room, event, accounts, a, b, load, act, until, webMode });
      } else if (raid) {
        if (batch) {
          // 初次进图先等真实飞行、模型和着色器加载完成，不将加载黑幕当作已渲染战斗帧。
          await wait(webMode ? 3200 : 600);
          await act("B", "spell", "cast");
        }
        const afterWalk = rows.length;
        command("A", "search");
        await until("同房见到真人走动", () => snapshot("B", row => row.displaced, afterWalk), 20000);
        const result = await until("正式搜点与私人拾取", () => rows.slice(afterWalk).find(r => r.event === "searched"), 30000);
        console.info("PF36B SEARCH", JSON.stringify(result));
        assert.ok(result.items > 0 && result.siteDone && result.dropped && result.actors > 0 && result.gear?.length,
          "需要私人实物、搜点冷却、掉落与同图木偶");
        // 换图后旧点已不存在。按当前房间同源点表核实编号及位置，防止把路边其他物品当成这次搜点的结果。
        const { shibuyaSearchSites } = await load("src/server/raid/shibuya_search.ts");
        const site = shibuyaSearchSites().find(s => "site:" + s.pointId === result.site);
        assert.ok(site && ["jar", "urn"].includes(site.kind) && new Set(result.gear).size === result.gear.length);
        assert.deepEqual(result.point, [site.position[0], site.position[2]]);
        citySearch = { site, gear: result.gear };
        if (batch) {
          const { world: w, raid: game } = room.session;
          const id = a.self, step = w.step;
          let blast = true;
          // 站位和首击楼坐标取自实图回归。只有本探针覆盖站位，不提供生产消息或服务端调试开关。
          w.step = function(tick) {
            step.call(w, tick);
            if (blast) {
              game.damage.boss(tick, { x: 116, y: 0, z: 97 }, 13, 3, { x: 0, y: 0, z: 0 }, false, false, true);
              blast = false;
            }
            if (stand && w.scene[id] === 1) [w.x[id], w.y[id], w.z[id]] = stand();
          };
          restorePose = () => { w.step = step; };
          // 只缩短隔离房等待时间，仍由正式导演产生预告、登场和补位。
          event.clock.random = () => 0.1;
          event.clock.deadline = w.tick + 1;
          await until("降临预告", () => event.clock.phase === "WARN", 3000);
          event.clock.deadline = w.tick + 2;
          await until("巨像起身", () => event.director === "FIGHT", 12000);
          // 起身结束相对实际开场步核对，轮询间隔和浏览器帧率不应影响结果。
          assert.equal(event.since - event.active.ticket.tick, 144, "开战前演出时长错误");
          const giant = event.active;
          const boss = giant.target.id;
          await lift();
          stand = () => [w.x[boss], w.y[boss] + 14, w.z[boss]];
          // 将本次测试的初始血量压至末击，伤害和结算仍须由玩家输入经正式战斗链产生。
          // 末阶段才允许血量低于三成；首阶段直接设成一点会违反锁血契约。
          const { CrystalBoss } = await load("src/server/ai/boss.ts");
          const active = CrystalBoss.open(w, { mapVersion: giant.ticket.mapVersion }).active();
          assert.equal(active.current, giant.current);
          active.stage = 2;
          giant.current.hp = 1;
          await wait(400);
          const visible = await act("A", "observe", "observe");
          assert.ok(visible.giant && visible.seq > 0, "未收到同图巨像与破坏增量");
          assert.ok((await act("B", "observe", "observe")).seq > 0);
          await act("A", "quake", "cast");
          await until("玩家最后一击", () => giant.death, 3500);
          assert.equal(giant.death.userId, accounts.A.id);
          stand = () => [w.x[boss], w.y[boss], w.z[boss]];
          // 胜利先冻结名册，复原后才产生遗藏。单凭没有未决事务会把旧搜点物当成这次奖励。
          const bySeat = key => {
            const p = room.session.players.get(accounts[key].id);
            return game.visibleDrops(p.sessionId, p.recoveryId);
          };
          const both = () => [...bySeat("A"), ...bySeat("B")];
          const victory = await until("碎裂签发胜利", () => giant.win, 7500);
          const generation = game.damage.generation;
          const oldIds = new Set(both().map(d => d.id));
          let prior, restored, early;
          // 世界步末的战斗姿态还是上一帧，必须在战斗步结束后查询，否则合法席也会被拒绝。
          const stream = room.session.combat, probe = stream.step;
          let observationError;
          stream.step = function(tick) {
            probe.call(this, tick);
            const elapsed = w.tick - victory.tick;
            if (game.damage.generation !== generation) restored ??= elapsed;
            if (elapsed < 166) {
              prior = elapsed;
              try {
                if (both().some(d => !oldIds.has(d.id))) early ??= elapsed;
              } catch (error) { observationError ??= error; }
            }
          };
          const fresh = key => bySeat(key).filter(d => !oldIds.has(d.id));
          try {
            await until("复原后分席入账", () => w.tick >= victory.tick + 166 && !game.pending &&
              fresh("A").length && fresh("B").length, 15000);
          } finally {
            stream.step = probe;
          }
          if (observationError) throw observationError;
          const mine = fresh("A"), other = fresh("B");
          console.info("PF59C4 LAND", { generation, restored, prior, early, elapsed: w.tick - victory.tick, mine: mine.length, other: other.length });
          assert.equal(restored, 120);
          restoredAt = victory.tick + restored;
          restoredGeneration = generation + 1;
          assert.equal(visible.generation, generation);
          // 旁观席随后按原路线提前退厅，须在退出地图前读到该席的战损发布结果。
          otherRestored = await act("B", "observe", "observe");
          assert.equal(otherRestored.seq, game.damage.scene.lastSeq);
          assert.equal(prior, 165);
          assert.equal(early, undefined);
          assert.ok(mine.length && other.length && !mine.some(x => other.some(y => y.id === x.id)));
          // 随机散落中也有不占行囊的材料。选择真实装备，并以同一件的唯一号核对撤离入仓。
          firstRelic = mine.find(d => d.items[0]?.kind === "gear");
          assert.ok(firstRelic);
          if (interruptLoot) {
            // 在真实服务端成功拾取之后、掉落变更下发之前断开。不代替客户端发拾取，也不补发请求。
            const pick = game.pick;
            game.pick = function (sessionId, round, what) {
              const taken = pick.call(this, sessionId, round, what);
              if (sessionId === seat && what.dropId === firstRelic.id && taken.count > 0) {
                assert.ok(!pickupCut, "重连后同一遗藏重复拾取");
                pickupCut = sever("遗藏拾取后");
              }
              return taken;
            };
          }
          stand = () => firstRelic.position;
          console.info("PF42C GIANT", JSON.stringify({ mine: mine.length, other: other.length, seq: visible.seq }));
          await wait(300);
        }
      } else if (!critView) {
      const start = rows.length;
      // 在测试房间观测真实判定，不向生产循环添加逐包日志。
      const actor = room.session.players.get(accounts.A.id).motion;
      const apply = actor.apply.bind(actor);
      const accepted = new Set();
      let rejected = 0, seams = 0;
      const diveSteps = [];
      // Web 物理帧和发包步可能错开。只留瞬身前后的短记录，核对疾遁余程、瞬身尾段及下个飞行样本的实际扣减。
      const flightTail = [];
      let blinkTick;
      // 只包住本次操作采样，单独统计房间整步与真实校验耗时，监控不能修改判定或补坐标。
      const times = [], ticks = [], originalTick = room.session.tick;
      room.session.tick = function (tick) {
        const start = performance.now();
        originalTick.call(this, tick);
        if (mana !== undefined) lowest = Math.min(lowest, balance() ?? lowest);
        ticks.push(performance.now() - start);
      };
      const stats = values => {
        values.sort((a, b) => a - b);
        const percentile = p => Number(values[Math.floor(values.length * p)]?.toFixed(4));
        return { n: values.length, p50: percentile(0.5), p95: percentile(0.95), p99: percentile(0.99) };
      };
      actor.apply = (world, id, birth, m) => {
        const x = world.x[id], z = world.z[id], start = performance.now();
        const ok = apply(world, id, birth, m);
        times.push(performance.now() - start);
        if (blinkTick === undefined || actor.lastTick - blinkTick < 8) {
          if (m.mode === 9 && blinkTick === undefined) blinkTick = actor.lastTick;
          if (blinkTick === undefined && flightTail.length >= 5) flightTail.shift();
          flightTail.push([actor.lastTick, m.mode, ok, x, m.x, z, m.z, actor.budget?.credit, actor.blinkLeft]);
        }
        // 首段下坠必须先见到已授权的蓄势。保留短轨迹以区分首段尾程、连续下坠和接地回拉。
        if ((m.mode === 8 || m.mode === 3 || (diveSteps.length && m.mode === 0)) && diveSteps.length < 48)
          diveSteps.push([actor.lastTick, m.mode, ok, world.x[id], world.y[id], world.z[id]]);
        if (ok) {
          accepted.add(m.mode);
          if (shibuya && (Math.abs(world.x[id] - x) > 960 || Math.abs(world.z[id] - z) > 960)) seams++;
        } else rejected++;
        if (!ok) console.info("PF37_REJECT", JSON.stringify({ from: [world.x[id],world.y[id],world.z[id]],
          to: m, mode: actor.state, credit: actor.budget?.credit, tick: actor.lastTick,
          reason: actor.state?.mode !== m.mode ? "未获当前动作授权" : "位移预算或路径不合法" }));
        return ok;
      };
      // 单独保留直线基准，扩展路线还需同时通过客户端和房间的落地确认。
      // 只比较飞行前后的同席余额，旧的断线座位或本机预测都不能充当权威扣蓝。
      const me = room.session.players.get(accounts.A.id);
      const balance = () => me.combat ? room.session.raid.status(me.combat.seat)?.mp : undefined;
      const mana = balance();
      // 读条、落地和采样回执可能跨过回蓝时刻，同时记录飞行中的余额和起点。
      console.info("PF37 START", JSON.stringify({ x: room.session.world.x[me.entityId], z: room.session.world.z[me.entityId],
        pool: actor.energy?.pool?.mp, mana }));
      let lowest = mana;
      const maneuver = process.argv.includes("--maneuver");
      const peerTiming = process.argv.includes("--peer-timing");
      if (peerTiming) {
        const tracking = await act("B", "track-peer", "tracking");
        assert.ok(tracking.actor && tracking.peer === me.entityId);
      }
      command("A", maneuver ? "maneuver" : "walk");
      await until("旁观端收到持续步行", () => snapshot("B", row => row.displaced, start), 12000);
      const sample = await until("本人步行和飞行采样", () => rows.slice(start).find(row => row.event === "motion"), 20000);
      {
        room.session.tick = originalTick;
        actor.apply = apply;
        if (peerTiming) {
          const peer = await act("B", "stop-peer", "peer-sample");
          assert.ok(peer.peer === me.entityId && peer.frames.n > 0 && peer.changes > 2 && peer.follow.n > 0);
        }
        console.info("PF37E SAMPLE", JSON.stringify({ ...sample, serverMana: [mana, balance()], lowest, accepted: [...accepted], rejected, seams,
          tickMs: stats(ticks), motionMs: stats(times) }));
        assert.ok(sample.highest > 170, "未完成升空");
        if (shibuya) assert.ok(sample.wraps > 0 && seams > 0, "真实客户端与服务器均需完成跨缝");
        if (gateMap) assert.ok(mana !== undefined, "搜撤图缺少权威蓝池");
        if (maneuver) {
          console.info("PF37E BLINK", JSON.stringify(flightTail));
          console.info("PF37E DIVE", JSON.stringify(diveSteps));
          assert.equal(diveSteps[0]?.[1], 8, "俯冲首样跳过蓄势");
          assert.ok(diveSteps[0]?.[2] && diveSteps.some(step => step[1] === 3 && step[2]), "服务端未按序接受蓄势与下坠");
        }
        // 不能仅凭速度判定时钟正常，落地专属慢动作曲线仍须真实触发。
        assert.equal(sample.minTimeScale, 1, "联机移动或落地改变全局时标");
        if (maneuver) assert.ok(sample.slamFx > 0, "未观察到落地表现");
        // 只在有战斗蓝池的真实角色上验扣蓝，不能把客户端预测值当作房间结算。
        if (mana !== undefined) assert.ok(lowest < mana && lowest >= 0 && balance() >= 0, "飞行没有扣除权威蓝量");
        assert.equal(sample.correctedFrames, 0, "合法移动被校正");
        assert.equal(rejected, 0, "合法移动被拒绝");
      }
      assert.ok(sample.blink && sample.peak >= 374 && sample.cruise >= 249 && sample.maxCorrection < 6);
      assert.ok([0, 7, 1, 2, 9].every(mode => accepted.has(mode)), "服务端没有确认全部采样动作");
      if (maneuver) {
        assert.ok(sample.turned && sample.landed, "未完成急转或落地");
        assert.ok(accepted.has(3) && actor.state?.mode === 0, "服务端未接受俯冲落地");
        assert.equal(rejected, 0, "操作采样期间发生位置拒绝");
      }
      assert.equal(sample.realm, 8);
      assert.ok(sample.ack > 0 && sample.meters > 1);
      if (process.argv.includes("--exhaust")) {
        assert.ok(shibuya && maneuver && me.combat);
        // 只在第二次升空后缩短等蓝耗尽的时间。耗蓝、下行、脱力和落地仍全部由正式链路决定。
        const offset = rows.length;
        actor.apply = (world, id, birth, m) => {
          const ok = apply(world, id, birth, m);
          if (!ok) {
            rejected++;
            console.info("PF59B1 DROP REJECT", actor.lastTick, m, actor.state);
          }
          return ok;
        };
        try {
          command("A", "exhaust");
          await until("第二次起飞进入悬停", () => actor.lastAppliedMode === 1, 5000);
          assert.ok(actor.energy.pool.mp > 1);
          actor.energy.pool.mp = 0.16;
          await until("服务器实际耗尽蓝量", () => balance() === 0, 3500);
          const drop = await until("自然脱力落地", () => rows.slice(offset).find(row => row.event === "exhaust"), 11000);
          await wait(450);
          console.info("PF59B1 DROP", JSON.stringify({ ...drop, rejected, mode: actor.lastAppliedMode }));
          assert.ok(drop.rise > 1 && drop.landed && !drop.diving && drop.low === 0 && drop.stalls === 1);
          assert.equal(drop.correctedFrames, 0);
          assert.equal(rejected, 0);
          assert.equal(actor.lastAppliedMode, 0);
        } finally {
          actor.apply = apply;
        }
      }
      }
      if (gateMap) await leaveByGate("B");
      else if (!windInput && !brawlInput) command("B", "return");
      if (!windInput && !brawlInput) await until("旁观端单独返厅", () => snapshot("B", row => row.ready && row.map === "lobby" && row.round > b.round && !row.refs));
    }
    // 切图会经历同步，但只有真断线才允许出现恢复挡板。
    // 在主动断网之前读回，避免把重连时的累计量重置计入回拉。
    if (measureDrift) await act("A", "drift-off", "drift");
    assert.equal(city.masked, false);
    // 探针记录的是历史上是否显示过挡板，下载故障路线必须单独检查普通进图这一段。
    if (interruptTour) {
      assert.ok(city.saw_block && !rows.slice(after, rows.indexOf(city) + 1).some(r => r.client === "A" && r.masked));
    } else assert.equal(city.saw_block, false);
    // 测试房只固定了服务端站位。先沿用基准路线的恢复，将本人同步到遗藏处，随后由客户端实际拾取触发第二次断开。
    if (interruptLoot) {
      if (!pickupCut) room.clients.find(client => client.sessionId === seat).ref.terminate();
      await until("遗藏实际拾取后断开", () => pickupCut, 15000);
      interruptedRound = pickupCut.round;
    }
    const interruptedAt = pickupCut?.at ?? rows.length;
    if (!pickupCut) room.clients.find(client => client.sessionId === seat).ref.terminate();
    const recovered = await until("真实断网后恢复原座位、地图和账号", () =>
      snapshot("A", row => row.ready && row.real_way && row.round > (interruptedRound ?? city.round) && row.self === a.self && row.refs === 1 &&
        row.account && row.balance === a.balance && row.navigation && !row.masked, interruptedAt));
    assert.ok(recovered.saw_block && recovered.saw_sync, "断线和重新同步都须显示对应挡板");
    assert.equal(recovered.leaked_input, false, "挡板期间不得开放导航");
    assert.ok(!rows.slice(interruptedAt).some(row => row.client === "A" && row.masked && row.navigation));
    // 恢复要用同一档确认态，避免切图后再次初始化见面礼或混用另一人的库存。
    assert.deepEqual(recovered.profile_check, a.profile_check);
    assert.equal(recovered.map, target);
    if (navigation) assert.ok(recovered.motion, "原图重连丢失移动授权");
    if (zeusInput) {
      // 重连不假定变身一定保留，核对新流与服务端对同一席位的真实状态。
      const owner = room.session.players.get(accounts.A.id);
      await until("本人战斗流恢复", () => owner.combat && room.session.raid.status(owner.combat.seat), 5000);
      const current = await act("A", "inspect-form", "form");
      assert.equal(current.active, room.session.raid.status(owner.combat.seat).inherit);
      assert.equal(current.bound, "leishen_zeus");
    }
    assert.ok(room.clients.some(client => client.sessionId === seat));
    if (batch) {
      const { world: w, raid: game } = room.session;
      // 场景门就绪可早于房间消费恢复确认。必须等原席第一份有效姿态，不能把轮次未生效误判成拾取成功。
      const owner = room.session.players.get(accounts.A.id);
      await until("本人重连后拾取遗藏", () => owner.combat && game.status(owner.combat.seat)?.hp > 0 &&
        !game.visibleDrops(seat, recovered.round).some(d => d.id === firstRelic.id), 10000);
      await wait(500);
      const observed = await act("A", "observe", "observe");
      // 新一代空场序号从零开始，两席均须提交过新基线，不能拿上一代非零序号作凭证。
      for (const client of [observed, otherRestored]) {
        assert.ok(client.installed && client.applied >= restoredAt);
        assert.equal(client.generation, restoredGeneration);
        assert.equal(client.generation, game.damage.generation);
      }
      assert.equal(observed.seq, game.damage.scene.lastSeq);
      assert.ok(observed.bag > 1);
      await act("B", "equip-sword", "equipped");
      if (interruptLoot) {
        verifyCut(pickupCut);
        // 正式读条完成后，在入库事务开始、客户端尚未收到结局时断开，仍由原始事务写账。
        const { RaidProgress } = await load("src/server/account/progression.ts");
        const finish = RaidProgress.prototype.finish;
        RaidProgress.prototype.finish = function (outcome, change) {
          const result = finish.call(this, outcome, change);
          if (this.owner.userId === accounts.A.id && outcome.kind === "out") {
            bankStarts++;
            if (!bankCut) bankCut = sever("撤离结算中");
          }
          return result;
        };
      }
      // 只替换长途赶路的站位。仍由在线权威确认亮门、有效步数与带出入仓。
      const gate = () => game.status(owner.combat.seat)?.gates.find(g => g.active && g.kind === "gate");
      room.gateProbe = accounts.A.id;
      let targetGate = gate();
      assert.ok(targetGate);
      // 固定完整读条的真实阵位，换相时按新的亮门重新计时。记录打断，区分回执与结算是否缺失。
      stand = () => {
        // 结算重连时原战斗流已关闭，脚本不能误读新席，也不能替房间重新开读条。
        if (!owner.combat) return targetGate.position;
        const state = game.status(owner.combat.seat);
        if (w.tick % 40 === 0) console.info("PF42C EXIT", w.tick, state?.gate, state?.result, state?.hp, targetGate.id);
        if (state && !state.gates.some(g => g.active && g.kind === "gate" && g.id === targetGate.id)) targetGate = gate();
        return targetGate.position;
      };
      console.info("PF42C EXIT", w.tick, targetGate.id);
    } else if (gateMap || citySearch) await leaveByGate("A");
    else command("A", "return");
    const returned = await until("首次返回大厅并释放唯一引用", () =>
      snapshot("A", row => row.ready && row.map === "lobby" && row.round > recovered.round && row.refs === 0));
    if (batch) {
      room.gateProbe = undefined;
      restorePose();
      const saved = await new KvStoreAdapter({ kv, userId: accounts.A.id }, { log() {} }, "check").readAccount();
      assert.equal(saved.value.stats.out, 1);
      assert.equal(saved.value.raidCarry, null);
      // 对照唯一号和结算次数，不能只看仓库非空。
      assert.equal(saved.value.stash.filter(item => item.uid === firstRelic.items[0].uid).length, 1);
      if (interruptLoot) {
        assert.equal(bankStarts, 1);
        verifyCut(bankCut);
        console.info("PF42 CUT LOOT PASS", pickupCut.round, bankCut.round, returned.round, saved.value.stats.out);
      }
      console.info("PF42C BANK", saved.value.stash.length);
    } else if (citySearch) {
      // 只走搜点的路线也要经过真实撤离，核对原席重连、搜点冷却、结算次数和个人装备号，不能用回厅代替。
      const { site, gear } = citySearch;
      for (const client of ["A", "B"]) {
        const { value } = await new KvStoreAdapter({ kv, userId: accounts[client].id }, { log() {} }, "search-end").readAccount();
        if (client === "A") {
          assert.equal(value.stats.out, 1);
          assert.equal(value.raidCarry, null);
          assert.ok(value.searchCooldowns.some(s => s.mapId === site.scene.mapId && s.pointId === site.pointId && s.readyAt > Date.now()));
        }
        for (const uid of gear) assert.equal(value.stash.filter(item => item.uid === uid).length, Number(client === "A"));
      }
      console.info("PF36B BANK PASS", site.pointId, gear.length);
    }
    command("A", "flight");
    const warm = await until("热缓存飞行入口进入目标图", () =>
      snapshot("A", row => row.ready && row.map === target && row.real_way && row.round > returned.round && row.refs === 1));
    if (batch) {
      const start = rows.length;
      command("B", "enter");
      await until("乙号再入", () => snapshot("B", r => r.ready && r.map === target && r.motion, start));
      await wait(webMode ? 2400 : 900);
      await act("B", "spell", "cast");
      await lift();
      await act("A", "dragon", "cast");
      const leaveStart = rows.length;
      command("B", "return");
      await until("乙号再退", () => snapshot("B", r => r.ready && r.map === "lobby", leaveStart));
    }
    if (sf) {
      // 热进后使用新轮的真实托举和 H，检查空战、技能回执与离场都没有保留旧轮。
      assert.equal(warm.sf_refs, 1);
      await lift();
      await act("A", "dragon", "cast");
    }
    // 热进后立刻返厅时，区分房间尚未受理、基线未送达与客户端未应用，不能把断开当作卸载成功。
    async function backToLobby(round) {
      const returning = rows.length;
      if (gateMap) await leaveByGate("A");
      else command("A", "return");
      let lastTransition = "";
      return until("再退城归还引用", () => {
        const p = room.session.players.get(accounts.A.id);
        const state = JSON.stringify(p && { round: p.recoveryId, ready: p.ready, requiredAck: p.requiredAck,
          sending: p.sendingBaseline, deadline: !!p.sceneDeadline, queued: room.session.waiting.has(p), online: p.connected });
        if (state !== lastTransition) console.info("PF42A4 RETURN", state);
        lastTransition = state;
        assert.ok(!snapshot("A", row => row.state === "closed", returning), "热进返厅期间连接被关闭");
        return snapshot("A", row => row.ready && row.map === "lobby" && row.round > round && row.refs === 0, returning);
      });
    }
    let lobby = await backToLobby(warm.round);
    if (background) {
      // 在回到大厅后遮住甲页，真实经过两秒积压，再恢复前台并验证下一轮断线重连仍可用。
      const tab = pageCommands();
      const offset = rows.length;
      const visibility = state => rows.slice(offset).some(r => r.client === "A" && r.event === "visibility" && r.state === state);
      const { targetId } = await tab("Target.createTarget", { url: "about:blank" });
      await until("甲页进入后台", () => visibility("hidden"), 5000);
      const t = room.session.world.tick;
      await wait(2300);
      await tab("Target.closeTarget", { targetId });
      await until("甲页回到前台", () => visibility("visible"), 5000);
      assert.ok(room.session.world.tick - t >= 30 && room.session.players.get(accounts.A.id).connected);
      console.info("PF42 BACKGROUND", room.session.world.tick - t, "ticks", lobby.round);
      await wait(900);
      lobby = await reconnectAt("前台恢复后原席重连", lobby.round, "lobby", 0);
    }
    if (interruptHold) {
      // 先让旁观席回到大厅并确认房间记录，再让原席连续断开，核对每次恢复都是新轮次。
      for (let n = 1; n <= 2; n++) lobby = await reconnectAt("大厅连续断开 " + n, lobby.round, "lobby", 0);
    }
    if (process.argv.includes("--warm-loop")) {
      // 同一座位不重连、不重建测试房，连续复查热进时的换轮、释放和档案，不能接受旧轮快照。
      assert.ok(holds);
      for (let i = 0; i < 3; ++i) {
        const start = rows.length;
        command("A", "flight");
        const next = await until("重复热进", () => snapshot("A", row => row.ready && row.map === target &&
          row.round > lobby.round && row.real_way && row.refs === 1 && row.motion, start));
        assert.deepEqual(next.profile_check, a.profile_check);
        lobby = await backToLobby(next.round);
        console.info("PF42A4 LOOP PASS", next.round, lobby.round);
      }
    }
    if (crossMap || nyc || sf) {
      // 断线和热进后的所有稳定快照都必须只持本图引用，返厅不能留下任一张图。
      for (const s of rows.filter(r => r.event === "snapshot" && r.ready)) {
        assert.deepEqual(s.packs, [Number(s.map === "city"), Number(s.map === "tokyo_tower")]);
        assert.equal(s.ny_refs, Number(s.map === "nyc"));
        assert.equal(s.sf_refs, Number(s.map === "sfgate"));
        assert.ok(!s.legacy);
      }
    }
    if (!navigation) assert.ok(rows.filter(row => row.client === "B" && row.event === "snapshot")
      .every(row => row.map === "lobby" && (row.round === 0 || row.round === b.round) && row.refs === 0 && !row.legacy));
    // 普通进退必须整档相同；带出后允许已结算的熟练、星钻与本周份数发生变化，逐字段与文件 KV 核对。
    if (seaBattle) {
      // 实战会带出宝物与材料。热进逐字段比对正式档，每人的遗藏只能在本人仓库中出现一次。
      assert.ok(seaItems?.A && seaItems.B && seaItems.A !== seaItems.B);
      for (const client of ["A", "B"]) {
        const { value } = await new KvStoreAdapter({ kv, userId: accounts[client].id }, { log() {} }, "sea-end").readAccount();
        assert.equal(value.raidCarry, null);
        assert.equal(value.stash.filter(x => x.uid === seaItems[client]).length, 1);
        assert.equal(value.stash.some(x => x.uid === seaItems[client === "A" ? "B" : "A"]), false);
        console.info("PF59D3 BANK", client, value.stash.length, value.lingshi);
      }
    }
    if (batch || citySearch || seaBattle || dragonBattle) {
      const { value } = await new KvStoreAdapter({ kv, userId: accounts.A.id }, { log() {} }, "warm").readAccount();
      assert.deepEqual(warm.profile_check, { ...a.profile_check, starter: value.inherit.owned.hualong, diamonds: value.diamonds,
        week: warm.profile_check.week });
    } else assert.deepEqual(warm.profile_check, a.profile_check);
    if (navigation) assert.ok(warm.motion, "热缓存再进入丢失移动授权");
    console.info("JC069 PASS", JSON.stringify({ fresh: a.profile_check.has_zeus,
      saved: b.profile_check.zeus.cnt, bound: b.profile_check.page_bound, restored: true }));
    if (traceQueue) console.info("PF42 QUEUE TOTAL", JSON.stringify(room.inputCounts()));
    for (const route of requiredRoutes) assert.ok(assets.has(route), route);
    const quitOutage = process.argv.includes("--quit-outage");
    const seatEnded = process.argv.includes("--seat-ended");
    if (quitOutage || seatEnded || process.argv.includes("--long-outage")) {
      // 只对临时回环房间的新连接断网。乙保留在线，同步与保席沿用产品真实计时。
      const { RECONNECT_SECONDS } = await load("src/shared/constants.ts");
      const start = rows.length;
      const clock = performance.now();
      const observer = room.session.players.get(accounts.B.id);
      const before = observer.recoveryId;
      let calls = 0;
      function offline(socket) { ++calls; socket.destroy(); }
      const listener = game.transport.server;
      if (!seatEnded) listener.prependListener("connection", offline);
      try {
        // 仅在本机临时房重放存档已失效的正式退场通知，不修改存档或连接权限。
        const source = room.clients.find(c => c.sessionId === seat);
        if (seatEnded) source.leave(4409, "LEASE_LOST");
        else source.ref.terminate();
        const lost = await until("掉线挡板和失败按钮", () => snapshot("A", r => r.state === "closed" &&
          r.choices && r.masked && !r.navigation && r.saw_block, start), 65000);
        assert.ok(lost.failure && !lost.leaked_input);
        await until("原席和存档锁释放", () => !room.session.players.has(accounts.A.id), 40000);
        if (seatEnded) {
          const notice = await until("原席失效文案", () => snapshot("A", r => r.choices && r.masked &&
            !r.navigation && /(?:已失效|已过期|已结束|已在其他设备)/.test(r.failure), start), 3500);
          assert.ok(!/LEASE|4409|room ended/.test(notice.failure));
          console.info("PF42 SEAT NOTICE", notice.failure);
        } else assert.ok(calls > 0 && performance.now() - clock >= RECONNECT_SECONDS * 1000 - 100);
        assert.ok(!rows.slice(start).some(r => r.client === "A" && r.event === "snapshot" && r.navigation));
        console.info("PF42 EXPIRED", Math.round(performance.now() - clock), calls, lost.failure);
      } finally {
        if (!seatEnded) listener.removeListener("connection", offline);
      }
      if (quitOutage) {
        // 失败后只允许退出按钮收尾，不能再给甲发送常规 done，以免掩盖信号未接或连接未释放。
        const instance = children.get("A");
        instance.expectedExit = true;
        command("A", "quit-button");
        const quit = await until("退出按钮释放场景门和连接", () =>
          rows.slice(start).find(r => r.client === "A" && r.event === "left"));
        assert.ok(quit.state === "leaving" && quit.released && !quit.navigation && quit.exit_count === 1);
        if (!webMode) await until("桌面进程正常退出", () => instance.engine.exitCode === 0);
        assert.ok(observer.connected && observer.ready && observer.recoveryId === before);
        assert.equal(room.clients.length, 1);
        assert.equal(room.session.players.size, 1);
        console.info("PF42 QUIT PASS", quit.exit_count, observer.recoveryId);
      } else {
        const retryAt = rows.length;
        // 和 launch 一样仅为本次本机重入分配一次测试档，不能复用过期的原席。
        assert.equal(joining, undefined);
        joining = accounts.A.id;
        command("A", seatEnded ? "double-rejoin" : "rejoin-button");
        const joined = await until("按钮重入同房并重新授权", () => snapshot("A", r => r.ready && r.account &&
          !r.masked && r.navigation && !r.legacy && r.map === "lobby" && r.others === 1 && r.refs === 0, retryAt), 45000);
        assert.equal(joined.balance, lobby.balance);
        assert.deepEqual(joined.profile_check, lobby.profile_check);
        assert.ok(!joined.leaked_input && observer.connected && observer.ready && observer.recoveryId === before);
        assert.equal(room.clients.length, 2);
        assert.ok(!room.clients.some(c => c.sessionId === seat));
        assert.equal(room.session.players.size, 2);
        console.info("PF42 REJOIN PASS", joined.round, observer.recoveryId);
      }
    }

    for (const [client, instance] of children) {
      if (client === "A" && quitOutage) continue;
      instance.expectedExit = true;
      command(client, "done");
    }
    await until("两名玩家离开并释放空房", () => rows.filter(row => row.event === "left").length === 2 &&
      !matchMaker.getLocalRoomById(rooms[0].roomId));
    // 结束时保留双端整段采样，避免只看首个搜点前的插值预算。
    if (webMode) for (const r of rows) if (r.event === "left" && r.netMs)
      console.info("PF42C TIMING", r.client, JSON.stringify(r.netMs));
    console.info("PF42A4 PASS", JSON.stringify({ mode: webMode ? "web" : "pc", room: rooms[0].roomId,
      cityRound: city.round, recoveryRound: recovered.round, warmRound: warm.round, files: [...assets], balances: [a.balance, b.balance] }));
  }
} catch (error) {
  console.error("PF42A4 FAIL", error);
  process.exitCode = 1;
} finally {
  await Promise.all([...children.values()].map(stopClient));
  if (web.listening) web.close();
  if (game) await game.gracefullyShutdown(false);
  await fixture?.close();
}
