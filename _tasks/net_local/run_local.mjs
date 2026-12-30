// 从修仙项目定位游戏目录，避免依赖启动者的当前目录。调试页仍由仓库的统一工具管理。
import { spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const game = fileURLToPath(new URL("../../", import.meta.url));
const server = resolve(game, "../服务端/xiuxian-server");
const repo = resolve(game, "../..");
const action = process.argv[2];

function run(exe, args, cwd, options = {}) {
  const result = spawnSync(exe, args, { cwd, windowsHide: true, stdio: "inherit", ...options });
  // 离线校验失败时也要保留差异键，避免只剩退出码而无法定位出错的表。
  if (result.stdout) process.stdout.write(result.stdout);
  if (result.stderr) process.stderr.write(result.stderr);
  if (result.error) throw result.error;
  if (result.status !== 0) throw new Error(args[0] + " 执行失败，退出码 " + result.status);
  return result;
}

function godot(script) {
  const exe = process.env.GODOT_BIN || [
    "E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe",
    "D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe",
  ].find(existsSync) || "godot";
  // 运行时异常有时不会反映到退出码，还要核对脚本结果，防止用空表继续起服。
  const args = ["--headless", "--path", game, "--log-file", join(tmpdir(), "xiuxian-pf44.log"),
    "--script", "res://_tasks/net_shared/" + script + ".gd"];
  const { stdout, stderr } = run(exe, args, game, { stdio: "pipe", encoding: "utf8", timeout: 120000 });
  if (stdout.includes("SCRIPT ERROR:") || stderr.includes("SCRIPT ERROR:")) throw new Error("Godot 脚本执行异常");
  const marker = script === "export_shared_data" ? "PF44 EXPORT data_version=" : "PF44 RESULT pass=true ";
  if (!stdout.includes(marker)) throw new Error("缺少成功标志 " + marker);
}

async function prepare() {
  const { checkShared, StaleSourceError } = await import("../../../服务端/xiuxian-server/scripts/check-shared.ts");
  let data;
  try {
    data = checkShared();
  } catch (error) {
    if (!(error instanceof StaleSourceError)) throw error;
    console.info(error.message);
    godot("export_shared_data");
    // 重导不自动改写服务端登记，若规则版本变化必须先确认新版本再启动。
    data = checkShared();
  }
  console.info("PF44 OK", data);
  // 起服不能把过期城市包当成全局规则过期，也不能自动修改烘焙产物。
  // 本机服也从当前数据验证四图，避免共享的过期版本在开发时被当成正确结果。
  const { checkMapSync } = await import("../../../服务端/xiuxian-server/scripts/check-map.ts");
  console.info("PF56 OK mapVersion=" + checkMapSync());
}

async function main() {
  // 即使导出或编译出了问题，也要允许查看和停止已运行的实例。
  if (["check", "start", "test"].includes(action)) {
    try { await prepare(); }
    catch (error) {
      console.error("起服前检查失败。请按 _tasks/net_shared/README.md 重导并同步版本，必要时设置 GODOT_BIN。");
      throw error;
    }
  }
  if (action === "check") return;
  if (action === "test") {
    godot("shared_data_selftest");
    // 除双端联测外也要逐段验证量化与跨片回放，避免只测小房时漏掉分片错误。
    // 真房间、跨图授权和内容校验一起复测，防止只在下载完整时才发现清单失效。
    run(process.execPath, ["--import", "tsx", "--test", "tests/shared.test.ts", "tests/sync_frame.test.ts", "tests/interest.test.ts",
      "tests/debug_content.test.ts", "tests/room.test.ts"], server);
    return;
  }
  if (!["start", "status", "stop"].includes(action)) throw new Error("需要 check、test、start、status 或 stop");
  const args = [".agents/skills/colyseus-local-debug/scripts/debug.mjs", action, "--game", relative(repo, server)];
  // 调试服使用独立的 npm 缓存，新机器首次启动需要补齐缺包，已有缓存优先复用。
  if (action === "start") {
    process.env.npm_config_prefer_offline = "true";
    // 账号存进固定目录的文件里，停服重启进度都在。要每次从新号开始就带 --no-save。
    if (!process.argv.includes("--no-save")) args.push("--game-kv=file");
  }
  run(process.execPath, args, repo);
}

main().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
