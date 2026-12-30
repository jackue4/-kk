import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { createHash, randomBytes } from "node:crypto";
import { createReadStream, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { createInterface } from "node:readline";
import { setTimeout as wait } from "node:timers/promises";
import { fileURLToPath } from "node:url";
import { serverRoot } from "../sidecar/dependencies.mjs";

const load = p => import(new URL(p, serverRoot));
const { createGameServer } = await load("src/server/server.ts");
const { GameRoom } = await load("src/server/GameRoom.ts");
const { createGameKV } = await load("src/server/game-kv/index.ts");
const { KvStoreAdapter } = await load("src/server/account/store.ts");
const { createAccount } = await load("src/server/account/schema.ts");
const { openFileKV } = await load("tests/file-kv.mjs");
const { createRaidEncounter } = await load("src/server/raid/raid_encounter.ts");
const { createCitySolids } = await load("src/server/maps/city_solids.ts");
const { decodeGeometry } = await load("src/server/maps/decode_geometry.ts");
const { EntityKind } = await load("src/server/world.ts");
const { CombatFlag } = await load("src/server/combat/combat_history.ts");
const { damageGear } = await load("src/server/combat/damage_rules.ts");
const { STANDALONE_SESSION } = await load("src/server/session.ts");
const { SceneId } = await load("src/shared/scene.ts");
const { MAP_SHIBUYA } = await load("src/shared/map_shibuya.ts");
const { EventKind: E } = await load("src/shared/sync_frame.ts");
const { GAME_ID, joinOptions } = await load("src/shared/identity.ts");
const { GodotTransport } = await load("src/client/godot_transport.ts");

const preflight = process.argv.includes("--preflight");
const baseline = process.argv.includes("--baseline");
// 固定站位仍是复核时钟的对照，实走分支必须走游戏账号和默认导航，两者不能混用。
const moving = process.argv.includes("--moving");
// 持续输入使用独立路线，不让测试传承进入原场景战斗配置。
const held = process.argv.includes("--held");
// 三个新增按键都走既有受控站位。命中全由房间给，客户端只上行按键和松手。
const attack = new Map([["--breath", [3, "Q"]], ["--clap", [4, "R"]], ["--blitz", [2, "Z"]]]).get(process.argv[2]);
const [skill, button] = attack ?? [1, "E"];
// 按住才放的两招各有一次松手，另两招按一下走完。
const releases = skill === 1 || skill === 3;
assert.ok(process.argv.length === 2 || (process.argv.length === 3 && (preflight || baseline || moving || held || attack)), "仅支持 --breath、--clap、--blitz、--held、--moving、--preflight、--baseline 或无参数完整联验");
const project = fileURLToPath(new URL("../../../", import.meta.url));
const root = resolve(project, "..");
const content = resolve(process.env.PF64_CONTENT_SITE || join(root, "artifacts/PF-64-content/site"));
const geo = resolve(process.env.PF56C_GEOMETRY_DIR || join(root, "artifacts/PF-56c-geometry"));
const routes = new Map(), downloads = new Set();
const parse = path => JSON.parse(readFileSync(path, "utf8"));
const manifest = join(content, "content_manifest.json");
const site = parse(manifest);
const pack = site.packs.map_shibuya;
assert.equal(site.root, "content/");
assert.equal(pack.id, MAP_SHIBUYA.packageId);
assert.equal(pack.map_version, MAP_SHIBUYA.mapVersion);
assert.match(pack.version, /^[0-9a-f]{16}$/);
// 地图新增静态点表后，单看固定数量既会误拒新包，也查不出同数量的漏项替换。
const descriptor = parse(join(project, "content", pack.id, "pack.json"));
assert.equal(descriptor.map_version, MAP_SHIBUYA.mapVersion);
assert.deepEqual(pack.files.map(f => f.path).sort(), [...descriptor.required, pack.id + ".pck"].sort());
routes.set("/content_manifest.json", manifest);
// 本轮只读清单列出的产物，逐一核对字节数与摘要，防止混入另一次烘焙的同名文件。
for (const f of pack.files) {
  assert.match(f.path, /^(map_shibuya\.pck|data\/[a-z0-9_][a-z0-9_.-]+)$/);
  const route = "/content/map_shibuya/" + pack.version + "/" + f.path;
  const file = join(content, route.slice(1)), data = readFileSync(file);
  assert.equal(data.length, f.bytes, route);
  assert.equal(createHash("sha256").update(data).digest("hex"), f.sha256, route);
  routes.set(route, file);
}
const entry = parse(join(geo, "geometry_manifest.json")).maps.find(m => m.mapId === "city");
assert.equal(entry.mapVersion, pack.map_version);
// 逐版同源核对战损几何，旧常量无法覆盖后续地图重烘焙。
assert.equal(entry.geometryVersion, MAP_SHIBUYA.geometryVersion);
const geometry = decodeGeometry(entry, readFileSync(join(geo, "city.geo.gz")));
const floor = createCitySolids(geometry);
// 营地须避开出生保护，并给真实移动留出无遮挡的接近路径，不能靠传送触发战斗。
const home = moving ? { x: -28, y: floor.groundAt(-28, 26), z: 26 } : { x: 850, y: floor.groundAt(850, -732), z: -732 };
const city = SceneId.CITY, id = "encounter-local", ticket = randomBytes(12).toString("hex");
const errors = [], inputs = [], events = [], reports = [], rounds = [], population = [];
let encounter, kv, fixture, server, engine, transport, engineDone, exitCode;
const web = createServer((req, res) => {
  const file = routes.get(req.url);
  if (req.method !== "GET" || !file) return res.writeHead(404).end();
  downloads.add(req.url);
  res.setHeader("Content-Type", file === manifest ? "application/json" : "application/octet-stream");
  createReadStream(file).on("error", error => { errors.push(error); res.destroy(); }).pipe(res);
});

function mount(w, sources) {
  assert.ok(!encounter, "仅允许一个本机隔离房");
  let entered, body;
  const velocity = { x: 0, y: 0, z: 0 };
  // 单营地便于复核同一目标。固定对照模拟空战，实走只认原席位已通过校验的人形空战模式。
  encounter = createRaidEncounter(w, sources, {
    scope: "local-static-city", geometry, geometryVersion: entry.geometryVersion, mapVersion: entry.mapVersion,
    table: { scene: city, mapId: "city", mapVersion: entry.mapVersion, mapHash: 17,
      camps: [{ id: "test", pos: home, kinds: ["city_crystal"], n: 1, elite: false, r: 3 }] },
    admitted: s => s.userId === id && s.scene === city, intact: () => true, interpolationMs: 150,
    hash3i: () => 0, random: () => 0.5, rewardRandom: () => ({ unit: () => 0, uint: () => 6 }),
    body: () => "blocks", boltEffect: 1, gate: () => undefined, error: e => errors.push(e),
    defense: () => ({ gear: damageGear(35, []), defense: "none", bulwarkActive: false, extracting: false }),
    player(s, tick) {
      body ??= { id: s.id, incarnation: s.incarnation, userId: id, scene: city, kind: "player", hp: 100, mp: 40, regenReadyTick: 0 };
      const mode = moving ? sources.motionMode(s) : 4;
      const air = mode === 4 || mode === 5;
      return { observer: { current: body, height: 1.05, velocity, entered, grounded: mode === 0 || mode === 6, dun: mode === 2 },
        actor: { current: body, shocked: false, frozen: false, reaction: "standard",
          pose: { tick, flags: CombatFlag.ALIVE | (air ? CombatFlag.AIRBORNE : 0), aimHeight: 1.05, bodyRadius: 0, facing: Math.PI / 2, velocity },
          control: { ready: true, stowed: false, suppressed: false, stringHits: 0, chantActive: false, rig: {} } } };
    },
  });
  assert.ok(encounter, "受控涩谷玩法未通过同版校验");
  const { open, beforeRecord, input, step } = encounter;
  // 命中都在时钟步结算，不经过申报。只抄送真正写入房间队列的原件。出招朝向只给旁人，这间房没有旁人，不记。
  const keep = (e, emit) => {
    const sent = emit(e);
    if (sent && !(e.kind === E.HIT && e.id === e.source)) events.push(structuredClone(e));
    return sent;
  };
  encounter.step = (tick, emit) => step(tick, e => keep(e, emit));
  encounter.open = (seat, tick) => {
    const baseline = open(seat, tick);
    if (!baseline) return;
    // 仅固定对照摆两次站位。先在五十米外等待自然首刷，再靠近仍存活的那只怪当前所在位置。
    // 怪在观察期间会自主游走，不能把固定刷点当成它的最终站位。客户端仍只能使用本轮可见引用。
    entered ??= tick;
    const original = population[0]?.mob;
    if (!moving && (!rounds.length || (rounds.length === 1 && original && w.matches(original.id, original.incarnation)))) {
      const x = !rounds.length ? 800 : w.x[original.id] - 2, z = !rounds.length ? home.z : w.z[original.id];
      w.x[seat.id] = x;
      w.z[seat.id] = z;
      w.y[seat.id] = floor.floorAt(x, z) + 0.1;
    }
    rounds.push({ round: seat.recoveryId, tick, x: w.x[seat.id], z: w.z[seat.id] });
    return baseline;
  };
  encounter.beforeRecord = tick => {
    beforeRecord(tick);
    // 用逐步计数和原生代次交叉核对，重同步期间不允许卸载再建，死亡回收后也不能立即重生。
    if (encounter.monsters !== (population.at(-1)?.count ?? 0)) {
      const first = w.kind.indexOf(EntityKind.MONSTER);
      const sample = { tick, count: encounter.monsters };
      if (first >= 0) sample.mob = { id: first, incarnation: w.incarnation[first] };
      population.push(sample);
    }
  };
  // 只旁听已经通过席位检查的输入和真实发送成功的原件。没有额外消息、回执生成器或测试结算入口。
  encounter.input = (seat, tick, seq, intent, emit) => {
    inputs.push({ seq, round: seat.recoveryId, tick, intent: structuredClone(intent),
      ...(moving ? { mode: sources.motionMode(seat), x: w.x[seat.id], y: w.y[seat.id], z: w.z[seat.id] } : {}) });
    return input(seat, tick, seq, intent, e => keep(e, emit));
  };
  return encounter;
}

// 只装在隔离测试房的大厅。场地与空战姿态受控，账号、同席恢复、输入窗口、变身时长与龙息燃料走真实服务端。
const { InheritForm } = await load("src/server/combat/inherit_form.ts");
const { CastDispatch } = await load("src/server/combat/cast_dispatch.ts");
const fuel = [], openings = [];
function heldRoom(w, sources) {
  let seat, form, frame, active, last = -1;
  const resources = { hp: 100, mp: 100, regenReadyTick: 0 };
  const kit = { id: "hualong", flags: { introPose: false, riding: false } };
  function update(tick) {
    if (last >= tick || !seat) return;
    const account = sources.account(seat);
    if (!frame && !account) return;
    if (!frame) {
      assert.equal(account.inherit.bound, "hualong");
      form = new InheritForm(seat);
      frame = { gear: damageGear(account.lv, account.gear), dead: false, downed: false, awake: false,
        ultimate: false, motion: 4, dashing: false, dun: false, awakeCine: false, canEnterAir: false,
        action: "idle", hitDone: false, awakeWas: false, finPending: false, pendingInheritHit: false };
      const initial = form.begin(tick, account, frame);
      assert.ok(initial, "当前本命或品阶不满足变身起手条件");
      kit.activation = initial.activation;
      last = tick;
    }
    // 重同步期间也要推进同一实体的形态，不能重新开始或清空此前的龙息燃料。
    while (last < tick) form.step(++last, frame);
  }
  const game = new CastDispatch(w, {
    open(s, tick) {
      if (s.scene !== SceneId.LOBBY || s.userId !== id || (seat && seat.incarnation !== s.incarnation)) return;
      seat = s;
      rounds.push({ tick, round: s.recoveryId, life: s.incarnation });
      return [];
    },
    timing: s => sources.timing(s, 150), visible: () => true, account: sources.account,
    inheritForm: () => form, accepts: (s, key) => s === seat && key.kind === "inherit" &&
      key.id === kit.id && key.slot === 0 && key.form === "base",
    battle() {
      if (form?.active) return { ...frame, ...form.current(), airborne: true, stowed: false, fruitLocked: false, resources, kit };
    },
    commit(c) {
      assert.equal(c.kind, "inherit");
      assert.ok(!active && c.start.token && c.start.phase === "inhale");
      active = { start: c.tick, token: c.start.token, activation: c.activation };
      openings.push(c.start.action.move);
    },
  });
  const input = game.input.bind(game), advance = game.step.bind(game);
  game.input = (s, tick, seq, intent, emit) => {
    update(tick);
    inputs.push({ tick, seq, kind: intent.kind, original: intent.castSeq });
    input(s, tick, seq, intent, e => { events.push({ ...e }); return emit(e); });
  };
  game.step = (tick, emit) => {
    // 明确指出受控输入前置未就绪，避免房间捕获异常后仅看到传输断开。
    try { update(tick); } catch (e) { errors.push(e); return; }
    advance(tick, emit);
    if (!active || tick <= active.start) return;
    const next = game.stepSpecial(seat, tick, { activation: active.activation, slot: 0, token: active.token, signal: "tick" });
    assert.ok(next.ok, next.reason);
    if (next.token) active.token = next.token;
    else {
      fuel.push({ end: tick, left: next.fuelTicks });
      active = undefined;
    }
  };
  return game;
}

function verifyHeld() {
  assert.equal(exitCode, 0);
  assert.equal(reports.at(-1)?.stage, "held-done");
  assert.equal(rounds.length, 2);
  assert.equal(rounds[0].life, rounds[1].life);
  assert.ok(rounds[1].round > rounds[0].round);
  assert.deepEqual(openings, ["dr_e", "dr_e2"]);
  assert.deepEqual(inputs.map(i => i.kind), ["cast", "release", "cast", "release"]);
  assert.deepEqual(events.map(e => [e.kind, e.ok]), [[E.CAST, true], [E.CAST, true]]);
  for (const i of [0, 2]) {
    assert.equal(events[i / 2].castSeq, inputs[i].seq);
    assert.equal(inputs[i + 1].original, inputs[i].seq);
  }
  assert.equal(fuel.length, 2);
  assert.equal(fuel[0].left, 54);
  // 第二次起手只需两步前摇，续燃消耗量与实际送达步逐项对照，不能用客户端按键时长算消耗。
  assert.equal(fuel[1].end, inputs[3].tick);
  assert.equal(fuel[1].left, 54 - (fuel[1].end - inputs[2].tick - 2));
  assert.ok(fuel[1].left > 0 && fuel[1].left < 48);
  console.info("PF42C2B PASS", JSON.stringify({ rounds, inputs, openings, fuel }));
}

class EncounterRoom extends GameRoom {
  onAuth(client, options) {
    const result = super.onAuth(client, options);
    return result && options.debugPlayer === ticket ? { ...result, userId: id } : false;
  }
  localAccount(client) { return { kv, userId: client.auth.userId }; }
  // 正式服默认已启用战斗，空对象会意外继承正式处理器。无授权对照必须显式拒绝开流并隔离导航。
  // 只有自检服支持静态场景，移动组继续使用真实导航，不能从生产入口关闭校验。
  sessionOptions() { return { ...STANDALONE_SESSION, log(event, detail) { if (held && /error|fail|close|reject/i.test(event)) console.info("回环状态", event, detail?.reason); }, ...(held ? { combat: heldRoom } : baseline ? { combat: () => ({ open: () => undefined }), staticCityFixture: true } : { combat: mount, staticCityFixture: moving ? undefined : true }) }; }
}

async function until(label, condition, timeout = 15000) {
  const end = Date.now() + timeout;
  for (;;) {
    if (errors.length) throw errors[0];
    if (condition()) return;
    if (Date.now() > end) throw new Error("超时 " + label);
    await wait(25);
  }
}

async function inspectBridge(endpoint) {
  // 无引擎预检只验证真实基线、导演首刷与恢复。这里没有战斗输入，不能据此宣称键位或击杀通过。
  let ready = false, round = 0, tick = 0, seen = 0;
  transport = new GodotTransport({ endpoint, join: { ...joinOptions(), debugPlayer: ticket } });
  transport.start((kind, json) => {
    const h = JSON.parse(json);
    if (kind === "error") errors.push(new Error(h.message));
    if (kind === "state") ready = h.state === "ready";
    if (kind === "baseline") {
      round = h.recoveryId;
      assert.equal(!!h.combat, h.scene.mapId === "city");
      transport.applied(round);
    }
    if (kind === "frame") tick = h.tick;
    if (h.actors?.some(a => a.id >= 40)) seen = round;
  });
  await until("大厅", () => ready && round > 0);
  assert.ok(transport.switchScene("city", pack.map_version));
  await until("营地初次可见和保护期结束", () => ready && seen === round && tick >= rounds[0]?.tick + 125);
  const old = round;
  assert.ok(transport.resync());
  await until("同图重新取得引用", () => ready && round > old && seen === round);
  assert.equal(rounds.length, 2);
  assert.equal(encounter.monsters, 1);
  assert.deepEqual(population.map(p => p.count), [1], "同图恢复不能先清怪再刷一只");
  assert.equal(inputs.length, 0);
  console.info("PF42C2B PREFLIGHT", JSON.stringify({ rounds, map: entry.mapVersion, geometry: entry.geometryVersion }));
}

// 只在探针已经确认返厅、进入引擎清场后匹配明确见过的类型。保留原文和实际数量，两次运行分别出表，供主控核对。
const diagnostics = {};
const ridTypes = new Map([
  ["N13RendererDummy15MaterialStorage13DummyMaterialE", "material"],
  ["N13RendererDummy15MaterialStorage11DummyShaderE", "shader"],
  ["N13RendererDummy9DummyMeshE", "mesh"],
  ["PN13RendererDummy14TextureStorage12DummyTextureE", "texture"],
  ["PN18TextServerAdvanced22ShapedTextDataAdvancedE", "shapedText"],
  ["PN18TextServerAdvanced12FontAdvancedE", "font"],
]);
function exitDiagnostic(line) {
  if (reports.at(-1)?.stage !== "done") return false;
  const rid = /^ERROR: (\d+) RID allocations of type '([^']+)' were leaked at exit\.$/.exec(line);
  const resources = /^ERROR: (\d+) resources still in use at exit \(run with --verbose for details\)\.$/.exec(line);
  const pool = /^ERROR: Pages in use exist at exit in PagedAllocator: N12VariantPools(?:12(BucketMedium)|11(BucketSmall))E$/.exec(line);
  const key = rid ? ridTypes.get(rid[2]) : resources ? "resources" : pool?.[1] ?? pool?.[2];
  if (!key || Object.hasOwn(diagnostics, key)) return false;
  diagnostics[key] = pool ? true : Number((rid ?? resources)[1]);
  return true;
}

function launch(endpoint, url, temp) {
  const exe = process.env.GODOT_BIN || process.env.GODOT || "E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe";
  const env = { ...process.env, APPDATA: temp, LOCALAPPDATA: temp, XDG_DATA_HOME: temp, XDG_CONFIG_HOME: temp,
    TEMP: temp, TMP: temp, TMPDIR: temp, XIUXIAN_SIDECAR_NODE: process.execPath };
  engine = spawn(exe, ["--headless", "--path", project, "--rendering-method", "gl_compatibility", "--max-fps", "60",
    "--log-file", join(temp, "godot.log"), "--script",
    held ? "res://_tasks/net_local/interpolation/held_probe.gd" : "res://_tasks/net_local/interpolation/encounter_probe.gd",
    "--", "--xiuxian-desktop", ...(baseline ? ["--encounter-baseline"] : moving ? ["--encounter-moving"] : attack ? [process.argv[2]] : []), "--server=" + endpoint, "--debug-player=" + ticket, "--content-manifest=" + url],
    { cwd: project, env, windowsHide: true, stdio: ["ignore", "pipe", "pipe"] });
  engineDone = new Promise(resolve => engine.once("close", code => { exitCode = code; resolve(); }));
  engine.once("error", error => errors.push(error));
  for (const stream of [engine.stdout, engine.stderr]) {
    createInterface({ input: stream }).on("line", line => {
      if (line.startsWith("PF42C2B ")) {
        console.info(line);
        try { reports.push(JSON.parse(line.slice("PF42C2B ".length))); }
        catch (e) { errors.push(e); }
      } else if (line.trim() === "ERROR: Failed to read the root certificate store.") {
        // 当前沙箱的 Windows 根证书提示与纯回环 HTTP 无关，保留原文，其他引擎错误仍失败。
        console.warn(line);
      } else if (/^WARNING:/.test(line) || exitDiagnostic(line)) {
        console.warn(line);
      } else if (/SCRIPT ERROR|Parse Error|Compile Error|Failed to load script|^ERROR:/.test(line)) {
        const diagnostic = line.replaceAll(ticket, "…");
        console.error(diagnostic);
        errors.push(new Error(diagnostic));
      }
    });
  }
}

function verify() {
  const finish = reports.find(r => r.stage === "done"), strike = reports.find(r => r.stage === "key");
  assert.ok(finish, "缺少返厅完成记录");
  assert.equal(reports.find(r => r.stage === "enter")?.baseline, baseline);
  assert.equal(finish.clears, 4);
  assert.equal(exitCode, 0);
  assert.deepEqual([...downloads].sort(), [...routes.keys()].sort(), "当前进程必须读取本轮完整静态包");
  if (baseline) {
    assert.ok(!strike && !encounter);
    assert.deepEqual(reports.map(r => r.stage), ["boot", "enter", "observe", "recover", "near", "recover_again", "quiet", "return", "done"]);
    assert.deepEqual([inputs.length, events.length, finish.sent.length, finish.receipts.length], [0, 0, 0, 0]);
    console.info("PF42C2B BASELINE PASS", JSON.stringify({ files: downloads.size, round: finish.round, clears: finish.clears }));
    return;
  }
  assert.ok(strike, "缺少视口按键原件");
  assert.equal(rounds.length, 3);
  assert.ok(rounds[1].tick >= rounds[0].tick + 120 && rounds[1].round === strike.round);
  assert.ok(rounds[2].round > strike.round && finish.round > rounds[2].round);
  assert.equal(strike.key, button);
  // 一下打不死就再按，只能有按键和松手两种上行，永远没有命中申报。
  assert.ok(inputs.length && inputs.every(i => i.round === strike.round && (i.intent.kind === "cast" || releases && i.intent.kind === "release")));
  const casts = inputs.filter(i => i.intent.kind === "cast"), [cast] = casts;
  assert.ok(inputs.filter(i => i.intent.kind === "release").every(i => casts.some(c => c.seq === i.intent.castSeq && c.seq < i.seq)));
  if (moving) {
    // 确认没有在恢复时暗移玩家，伤害必须来自恢复后靠近同代目标的真实移动上行。
    assert.deepEqual(rounds.slice(0, 2).map(r => [r.x, r.z]), [[22, 26], [22, 26]]);
    // 起手和命中都应在同轮已接受的空战阶段。不能仅靠坐标接近来通过。
    assert.ok(inputs.every(p => p.mode === 4 || p.mode === 5), "未按实际空战模式起手或命中");
    assert.ok(Math.hypot(cast.x - 22, cast.z - 26) > 8, "未完成实走接近");
    assert.ok(Math.hypot(rounds[2].x - cast.x, rounds[2].z - cast.z) < 3, "击杀后恢复丢失落点");
  }
  const hits = events.filter(e => e.kind === E.DAMAGE), damage = hits.at(-1), death = events.at(-1);
  const start = events.find(e => e.kind === E.CAST && e.ok);
  assert.ok(start && damage.amount > 0 && damage.hpAfter === 0 && death.kind === E.DEATH);
  assert.equal(events.filter(e => e.kind === E.DEATH).length, 1);
  // 每一下都落在自己那次起手之后，血一路往下掉，没有一条带申报号。
  for (const e of events) if (e.kind !== E.CAST) {
    assert.equal(e.claimSeq, 0);
    const from = events.find(c => c.kind === E.CAST && c.ok && c.castSeq === e.castSeq);
    assert.ok(from && e.tick > from.tick, "没有对应起手的结果");
  }
  hits.forEach((e, i) => assert.ok(!i || e.hpAfter < hits[i - 1].hpAfter));
  assert.equal(cast.intent.renderTick, strike.render);
  assert.equal(cast.intent.skill, skill);
  assert.equal(start.skill, skill);
  assert.ok(casts.every(c => !c.intent.target));
  const first = reports.find(r => r.stage === "observe");
  assert.deepEqual(population.map(p => p.count), [1, 0], "恢复只驻留首怪，真正击杀后才回收");
  assert.deepEqual(first?.target, population[0].mob);
  assert.deepEqual(strike.target, first.target, "新轮从下行重新取得同一活怪的引用");
  // beforeRecord 先统计营地，随后游戏步才结算命中，死亡在下一次统计可见。
  assert.equal(population[1].tick, death.tick + 1);
  const record = encounter.deathOf(strike.target);
  assert.equal(record?.victim.kind, "mob");
  assert.equal(record.userId, id);
  assert.deepEqual(record.target, strike.target);
  assert.deepEqual([record.castSeq, record.claimSeq], [death.castSeq, 0]);
  assert.deepEqual(finish.sent, inputs.map(i => i.seq));
  // 伤害数值按线上单精度核对，其余标量与每一条回执逐项相同。恢复和返厅不得再收到一份。
  assert.deepEqual(finish.receipts, events.map(e => e.kind === E.DAMAGE
    ? { ...e, amount: Math.fround(e.amount), hpAfter: Math.fround(e.hpAfter) } : e));
  assert.equal(encounter.awards, 1);
  assert.equal(encounter.monsters, 0);
  assert.equal(encounter.members, 0);
  console.info("PF42C2B PASS", JSON.stringify({ rounds, population, inputs, events, award: encounter.awards, files: downloads.size }));
}

const scratch = mkdtempSync(join(tmpdir(), "xiuxian-encounter-"));
const onStop = () => errors.push(new Error("本次联验收到退出请求"));
process.once("SIGINT", onStop);
process.once("SIGTERM", onStop);
try {
  fixture = await openFileKV(join(scratch, "kv"));
  const { baseUrl, fetch } = fixture.sdkOptions;
  assert.equal(baseUrl, "http://game-kv.invalid");
  assert.notEqual(fetch, globalThis.fetch);
  kv = createGameKV({ baseUrl, fetch, env: "local", gameId: GAME_ID });
  const store = new KvStoreAdapter({ kv, userId: id }, { log() {} }, "seed");
  // 化龙品阶从 41 级开放，按最低合法等级测试，保留原固定对照的 35 级。
  await store.writeAccount({ ...createAccount(id), lv: held ? 41 : 35 }, null);
  server = createGameServer(EncounterRoom);
  await server.listen(0, "127.0.0.1");
  const endpoint = "http://127.0.0.1:" + server.transport.server.address().port;
  if (preflight) await inspectBridge(endpoint);
  else {
    await new Promise((resolve, reject) => web.once("error", reject).listen(0, "127.0.0.1", resolve));
    launch(endpoint, "http://127.0.0.1:" + web.address().port + "/content_manifest.json", scratch);
    await until("主场景退出", () => exitCode !== undefined, 125000);
    await until("击杀后返厅和清理", () => !encounter?.pending && !encounter?.members, 5000);
    if (held) verifyHeld();
    else verify();
  }
} catch (e) {
  console.error("PF42C2B FAIL", e, JSON.stringify({ rounds, population, inputs, events, last: reports.at(-1) }));
  process.exitCode = 1;
} finally {
  // 只结束本轮启动的实例。侧车随父进程或套接字退出，等待它释放端口文件再移除本次独占目录。
  try {
    if (engine && exitCode === undefined) engine.kill();
    if (engineDone) await engineDone;
    transport?.leave();
    if (web.listening) {
      web.closeAllConnections();
      await new Promise(resolve => web.close(resolve));
    }
    await server?.gracefullyShutdown(false);
  } finally {
    await fixture?.close();
    if (engine) await wait(500);
    if (engine) {
      console.info("PF42C2B ENGINE EXIT", JSON.stringify({ baseline, exitCode, diagnostics }));
    }
    assert.equal(dirname(scratch), resolve(tmpdir()));
    rmSync(scratch, { recursive: true, force: true, maxRetries: 6, retryDelay: 150 });
    if (engine && !errors.length && !process.exitCode) {
      const pid = reports.find(r => r.stage === "enter")?.sidecar;
      assert.ok(Number.isSafeInteger(pid) && pid > 0);
      // 仅核查探针记录的本次侧车已经退出，不终止其他 PID。
      await until("侧车退出", () => {
        try { process.kill(pid, 0); return false; }
        catch (e) { if (e.code === "ESRCH") return true; throw e; }
      }, 3500);
      console.info("PF42C2B CLEANUP PASS", JSON.stringify({ baseline, engine: true, sidecar: true, temporary: true }));
    }
  }
}
