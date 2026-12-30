// 新增入口若能绕过房间门，就要在交付前暴露出来。只扫运行时代码，保留擂台和旧自检的明确名单。
import { strict as assert } from "node:assert";
import { readFileSync, readdirSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("../../../scripts/", import.meta.url));
const scripts = new Map();
function collect(dir, prefix = "") {
  for (const item of readdirSync(dir, { withFileTypes: true })) {
    const file = join(dir, item.name);
    if (item.isDirectory()) collect(file, prefix + item.name + "/");
    else if (/\.(gd|tscn)$/.test(item.name)) {
      // GDScript 字符串内也可含井号，保留字符串中的路径、信号与动态调用名。
      const source = readFileSync(file, "utf8").replace(/\r\n/g, "\n")
        .replace(/"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|#[^\n]*/g, s => s.startsWith("#") ? "" : s)
        .replace(/[ \t]+$/gm, "");
      scripts.set(prefix + item.name, source);
    }
  }
}
collect(root);

function body(file, method) {
  const source = scripts.get(file);
  const at = source.search(new RegExp("^(?:static )?func " + method + "\\(", "m"));
  assert.ok(at >= 0, file + " 缺少 " + method);
  return source.slice(at).split(/\n(?=\S)/, 1)[0].replace(/\n+/g, "\n");
}
function located(label, pattern, allowed) {
  // 新增源文件、直接调用、动态调用都必须有归属，不用整条目录豁免。
  const paths = [...scripts].filter(([, text]) => pattern.test(text)).map(([file]) => file).sort();
  assert.deepEqual(paths, allowed.sort(), label + " 的调用范围有变");
  console.log(label, paths.join(", "));
}
const main = "main.gd", net = "net.gd", presence = "lan_presence.gd", hall = "academy/ac_hall.gd";
const boss = "boss_kit/bk_net.gd", arena = "arena_net.gd", city = "net_v2/city_view.gd";
located("旧网络脚本引用", /res:\/\/scripts\/(?:net|arena_net|arena_duel|lan_presence|boss_kit\/bk_net)\.gd\b/,
  [main, arena, "arena_duel.gd", "hub_hall.gd", presence, boss, "boss_kit/bk_director.gd", "boss_kit/bk_room.gd", "net_v2/room_net.gd", "inherit/fozhang/fz_walk.gd"]);
located("旧实例", /\b(?:Net|ANet|ArenaDuel|LanPresence|BkNet)\.new\(/,
  [main, hall, "arena_duel.gd", "boss_kit/bk_director.gd"]);
// 房间节点只占一个空位，不建服也不拨号
located("ENet", /\b(?:ENetMultiplayerPeer|ENetConnection)\.new\(/, [net, arena, "net_v2/room_net.gd"]);
located("UDP", /\b(?:PacketPeerUDP|UDPServer)\.new\(/, [net, arena, presence, "hero_selftest.gd"]);
located("发现和建连", /\b(?:_?net)\.(?:(?:start_discovery|join|host)\(|call(?:v|_deferred)?\(["'](?:start_discovery|join|host)["'])/,
  [main, "boss_aid/ba_test.gd"]);
located("换主和并房", /\b(?:_try_merge|_join_map|_host_retry|_on_server_gone)\b/, [net, "net_v2/account_actions.gd"]);   // 后者的 _join_map 是拼地图进度分片
located("旧房散场结算", /\b(?:room_collapsed|room_lost)\b/, [main, "raid_manager.gd", "net_v2/room_raid.gd"]);
located("通用透传", /\b(?:send_ext|ext_msg)\b|\b_ext(?:_u)?\.rpc/,
  [net, boss, "boss_kit/bk_room.gd", "net_v2/room_net.gd", "boss_aid/ba_squad.gd", "boss_aid/ba_test.gd", "boss_kit/bk_loot_lan.gd", "city_boss/cb_lan_test.gd"]);

// 新房间与旧开发入口互斥。登录和进图失败必须留在场景门内等待重试。
// 同一共享文件里的新调用点也要报错，不能只按文件名判断。
function callers(file, pattern, expected) {
  const names = [...scripts.get(file).matchAll(/^(?:static )?func (\w+)\(/gm)].map(match => match[1]);
  assert.deepEqual(names.filter(name => pattern.test(body(file, name))).sort(), expected.sort(), file + " 入口变化");
}
callers(main, /\bNet\.new\(|room_closed\.connect|combat_event\.connect\(_on_combat_event\)/, ["_ready"]);
callers(main, /\bnet\.(?:start_discovery|host|join)\(/, ["_join_world"]);
callers(main, /\b(?:room_collapsed|room_lost)\b/, ["_on_room_closed"]);
callers(hall, /\b(?:LanPresence|ArenaDuel)\.new\(/, ["_ready"]);
callers(net, /PacketPeerUDP\.new\(/, ["start_discovery", "_tick_discovery"]);
callers(net, /ENetMultiplayerPeer\.new\(/, ["host", "join"]);
callers(net, /_ext(?:_u)?\.rpc/, ["send_ext"]);
callers(net, /ext_msg\.emit\(/, ["_ext", "_ext_u"]);
const ready = body(main, "_ready");
assert.match(body("net_v2/desktop.gd", "start"), /not OS\.has_feature\("editor"\)[\s\S]*?not args\.has\("--xiuxian-desktop"\)[^\n]*:\n\t\treturn false/);
assert.match(body("net_v2/auth.gd", "server_room"), /OS\.has_feature\("web"\) or OS\.get_cmdline_user_args\(\)\.has\("--xiuxian-desktop"\)/);
assert.match(body("net_v2/auth.gd", "legacy_development"), /return not server_room\(\) and/);
assert.match(body(net, "legacy_allowed"), /return OS\.has_feature\("editor"\) and RoomAuth\.legacy_development\(\) and not NetProfile\.is_remote\(\)/);
assert.match(ready, /_server_room = RoomAuth\.server_room\(\) and \(OS\.has_feature\("web"\) or OS\.has_feature\("editor"\)\)/);
assert.match(ready, /if _server_room or not Net\.legacy_allowed\(\):[\s\S]*?if not _server_room:[\s\S]*?\n\t\t\treturn\n\t\t_room_transport = /);
assert.match(ready, /if not _server_room and Net\.legacy_allowed\(\):\n\t\tnet = Net\.new\(\)/);
assert.match(ready, /if _server_room:\n\t\t\thub\.set_meta\("server_room", true\)\n[\s\S]*?\n\t\tadd_child\(hub\)/);
assert.match(ready, /if not room_sim\(\):\n\t\tplayer\.melee\.combat_event\.connect\(_on_combat_event\)/);
// 房间预热包在 _open_room 内，必须从探针挂接后直接返回，不能落入下面的旧演示分支。
assert.match(ready, /_open_room\.call_deferred\(\)\n\t\t_mount_route_probe\(\)\n\t\treturn\n\tif _boss_test:/);
assert.match(body(main, "_open_room"), /\n\t_start_room\(\)\s*$/);
assert.match(body(hall, "_ready"), /if not has_meta\("server_room"\):\n\t\tduel = ArenaDuel\.new\(\)(?:\n\t\t[^\n]*)*\n\t\tpresence = LanPresence\.new\(\)/);
assert.match(body(main, "_join_world"), /if _server_room or net == null or not Net\.legacy_allowed\(\):\n\t\treturn/);
assert.match(body(main, "_on_room_closed"), /if _server_room or net == null:\n\t\treturn/);
for (const method of ["_enter_level", "enter_from_gate", "_return_to_hall"]) {
  const source = body(main, method);
  const room = source.split(/\n\tif _server_room\b[^\n]*:(?=\n)/).slice(1).map(s => s.split(/\n\t(?!\t)/)[0]).find(s => s.includes("_request_room_scene(")) ?? "";
  assert.match(room, /_request_room_scene\(/, method);
  assert.match(room, /\breturn\b/, method);
}
for (const method of ["_open_room", "_mount_route_probe", "_start_room", "_retry_room", "_request_room_scene", "_build_room_view", "_room_transition_failed", "_room_packet"]) {
  assert.doesNotMatch(body(main, method), /\b(?:_join_world|_enter_level|_on_room_closed|room_collapsed|room_lost|Net\.new)\b|\bnet\.(?:host|join|start_discovery)\b/, method);
}
assert.match(body(main, "_build_room_view"), /load\(ROOM_CITY\)/);
assert.match(scripts.get(main), /const ROOM_CITY := "res:\/\/scripts\/net_v2\/city_view\.gd"/);
assert.doesNotMatch(body(city, "_ready"), /super\(/);
// 只查直接引用会漏掉经结算页或背包带回的本地战斗脚本，首帧仍会整串编译。
const raidView = "net_v2/raid_view.gd";
const dependencies = new Set([raidView]);
for (const file of dependencies) {
  assert.doesNotMatch(file, /(?:^|\/)(?:raid_manager|cb_director)\.gd$/);
  for (const ref of scripts.get(file).matchAll(/(?:\bpreload\s*\(\s*|\bextends\s+)["']res:\/\/scripts\/([^"']+\.gd)["']/g)) {
    dependencies.add(ref[1]);
  }
}
// 搜点仍借用原展示入口，物品与状态只用本视图的文案。
assert.deepEqual(scripts.get(raidView).match(/\b(?:Raid|Search|Director)\.\w+/g), ["Search.room_site"]);
assert.deepEqual(body(raidView, "receive").match(/\b(?:Search\.room_site|room_loot|room_summary)\b/g),
  ["Search.room_site", "room_loot", "room_summary"]);
for (const name of ["room_loot", "room_summary"]) assert.match(body(raidView, name), /^static func /);
for (const [file, text] of scripts) {
  if (file.startsWith("net_v2/")) {
    // 注释里提到旧脚本名不算引用。
    const source = text.replace(/(^|\s)#.*$/gm, "$1");
    // NET-01：野外图各人本机打怪，这几份就是给单机搜打撤和首领接房间用的，不再禁止提到它们。
    if (/^net_v2\/(?:room_|loot_claims)/.test(file)) continue;
    // 战斗流内部的 _finish 仅清理施法阶段。
    assert.doesNotMatch(source, /\b(?:raid_manager|cb_director)\b/, file);
    if (file !== raidView) assert.doesNotMatch(source, /\braid_search\b/, file);
    assert.doesNotMatch(source, /\b(?:city_raid|bk_director|_join_world|_run_net_demo|start_discovery|_try_merge|_migrate|room_collapsed|room_lost)\b|[."']_finish\b/, file);
    // 传输片收尾和远处人群拼网格收尾是各自的本地方法，与旧战斗无关。
    if (!["net_v2/sync.gd", "net_v2/crowd_far.gd"].includes(file)) assert.doesNotMatch(source, /\b_finish\b/, file);
  }
}

// 即使旧组件被误挂，也应在首个副作用之前停下。休战标签仍由原链处理。
assert.match(body(net, "_ready"), /_lan_open = legacy_allowed\(\)\n\tif not _lan_open:\n\t\tset_process\(false\)\n\t\treturn/);
for (const method of ["start_discovery", "_tick_discovery", "host", "join", "_on_server_gone", "_migrate",
  "_try_merge", "_join_map", "send_ext", "_ext", "_ext_u"]) {
  assert.match(body(net, method), /^[^\n]+\n\tif not _lan_open[^\n]*:\n\t\treturn\b/, method);
}
assert.match(body(net, "_ext"), /if tag == "ba_tr":[\s\S]*Truce\.peer_set/);
assert.match(body(presence, "_ready"), /if not LegacyNet\.legacy_allowed\(\)[^\n]*:\n\t\tset_process\(false\)\n\t\tenabled = false\n\t\treturn/);
assert.match(body(boss, "_ready"), /_legacy = LegacyNet\.legacy_allowed\(\)\n\tif not _legacy:\n\t\tset_process\(false\)\n\t\treturn/);
for (const method of ["_hook", "wire", "_on_msg"]) {
  assert.match(body(boss, method), /^[^\n]+\n\tif not _legacy[^\n]*:\n\t\treturn\b/, method);
}
assert.match(body(boss, "is_auth"), /return _legacy and auth_id\(\) == my_id\(\)/);
console.log("PF42C LEGACY PASS", scripts.size, "份脚本及场景。擂台仍用独立局域网，未签收。");
