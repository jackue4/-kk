"""把一份网页导出发布到 8181 的固定地址 /latest/（2026-12-11 用户要求：手机测试只记一个地址）。

用法（在 xiuxian-RPG 目录下）：
    python -I 游戏源码/_tasks/web_mem/publish_latest.py artifacts/web-pf58/site_demo4 [--note 说明]
    python -I 游戏源码/_tasks/web_mem/publish_latest.py <模拟测试导出目录> --sim [--note 说明]

做法：
- 8181 是 Python SimpleHTTP，不发 Cache-Control，Safari 会按 Last-Modified 自己缓存。
  所以每次发布都放进新的带时间戳目录 site_r6/b<月日-时分>/，文件路径不同，手机一定拿到新包。
- site_r6/latest/ 下是几张固定的跳转页：每次打开都用 fetch(..., {cache: 'no-store'}) 读 version.json，
  再 location.replace 到当前版本目录的对应页面（查询参数原样带上，例如 ?lowmem=1）。
- 旧版本目录只留最近 KEEP 个（不动 demo2 / demo4 等手动命名的目录）。
- 模拟测试使用 latest/sim/version.json 和独立的 s<时间戳> 版本目录，便于保留真机对照样本。
"""
import argparse, datetime, json, os, shutil, subprocess, sys
from pathlib import Path
from tempfile import TemporaryDirectory

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
SITE = os.path.join(ROOT, "artifacts", "web-pf58", "site_r6")
LATEST = os.path.join(SITE, "latest")
KEEP = 3

# 固定地址 → 版本目录里的页面
PAGES = {
    "hub.html": "hub_e01on.html",            # 大厅（改后引擎 + E-01 开）
    "play.html": "play_e01on.html",          # 直接进涩谷
    "mem.html": "hub_e01on_mem.html",        # 大厅 + 顶部内存读数条
    "memhud.html": "hub_e01on_memhud.html",  # 大厅 + 游戏内内存曲线
    "report.html": "mem_report.html",        # 内存读数页
}

SIM_PAGES = {
    "index.html": "hub_e01on_mem.html",
    "hub.html": "hub_e01on_mem.html",
    "play.html": "play_e01on_mem.html",
    "report.html": "mem_report.html",
}
PHONE = "https://10.0.4.78:8181/latest/"

REDIRECT = """<!DOCTYPE html>
<html lang="zh"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Cache-Control" content="no-store">
<title>超能学院 · 最新测试版</title>
<style>body{{background:#141829;color:#dfe6ff;font:16px sans-serif;display:flex;align-items:center;justify-content:center;height:100vh;margin:0}}</style>
</head><body><div id="m">正在打开最新测试版…</div>
<script>
fetch('version.json?t=' + Date.now(), {{cache: 'no-store'}})
  .then(r => r.json())
  .then(v => {{
    document.getElementById('m').textContent = '最新测试版 ' + v.dir + '（' + v.time + '）';
    location.replace('{prefix}' + v.dir + '/{target}' + location.search + location.hash);
  }})
  .catch(e => {{ document.getElementById('m').textContent = '读取版本失败：' + e; }});
</script></body></html>
"""

INDEX = """<!DOCTYPE html>
<html lang="zh"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Cache-Control" content="no-store">
<title>超能学院 · 测试入口</title>
<style>body{{background:#141829;color:#dfe6ff;font:18px sans-serif;padding:24px}}a{{color:#ffd76a;display:block;margin:14px 0;font-size:22px}}</style>
</head><body>
<h2>超能学院 · 最新测试版</h2>
<h3>演示包</h3>
<div id="v">读取版本中…</div>
<a href="hub.html">进大厅</a>
<a href="play.html">直接进涩谷</a>
<a href="mem.html">进大厅（带内存读数）</a>
<a href="report.html">内存读数页</a>
<h3>模拟测试包</h3>
<div id="sim-v">读取版本中…</div>
<div id="sim-links" hidden>
<a href="sim/hub.html">进大厅（内容包按需下载）</a>
<a href="sim/play.html">直接进涩谷（含下载读数）</a>
<a href="sim/report.html">内存读数页</a>
</div>
<script>
function showVersion(url, id, links) {{
  const label = document.getElementById(id);
  fetch(url + '?t=' + Date.now(), {{cache: 'no-store'}})
    .then(r => {{ if (!r.ok) throw new Error(r.status); return r.json(); }})
    .then(v => {{
      label.textContent = '版本 ' + v.dir + ' · ' + v.time + (v.note ? ' · ' + v.note : '');
      if (links) document.getElementById(links).hidden = false;
    }})
    .catch(() => {{ label.textContent = '暂无可读取版本'; }});
}}
showVersion('version.json', 'v');
showVersion('sim/version.json', 'sim-v', 'sim-links');
</script></body></html>
"""


def write_atomic(path, value):
    # 8181 会在发布期间继续读文件，先写完整的临时文件再替换版本指针或入口。
    path = Path(path)
    with TemporaryDirectory(prefix=".publishing-", dir=path.parent) as stage:
        temporary = Path(stage) / path.name
        temporary.write_text(value, encoding="utf-8", newline="\n")
        temporary.replace(path)
    _reset_acl(path)


def _reset_acl(path):
    # Python 3.12 在 Windows 上的临时目录带「仅本进程用户」的受保护权限，文件替换过去会带着它，
    # 8181 服务读不了就回 404（2026-12-11 实际发生）。发布后把权限重置成跟随所在目录。
    if os.name == "nt":
        subprocess.run(["icacls", str(path), "/reset", "/T", "/Q"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def publish_sim(src, note, now, dry_run):
    manifest = src / "content_manifest.json"
    required = {"index.html", "index.js", "index.wasm", "index.pck", "sim_content_hud.js",
                "mem_hud.js", manifest.name, *SIM_PAGES.values()}
    missing = sorted(name for name in required if not (src / name).is_file())
    if missing:
        sys.exit("模拟测试目录缺少：" + "、".join(missing))
    for target in {SIM_PAGES["hub.html"], SIM_PAGES["play.html"]}:
        page = (src / target).read_text(encoding="utf-8")
        if '<meta name="xiuxian-export-feature" content="pf69_sim">' not in page or 'src="sim_content_hud.js"' not in page:
            sys.exit("模拟测试入口缺少导出标记或内容面板：" + target)
    if not (src / "content").is_dir():
        sys.exit("模拟测试目录缺少 content/")

    # 用新目录复制完整内容，版本指针最后写；同一分钟二次发布也不会复用缓存地址。
    name = now.strftime("s%Y%m%d-%H%M%S-%f")
    dst = Path(SITE) / name
    channel = Path(LATEST) / "sim"
    if dst.resolve().is_relative_to(src.resolve()):
        sys.exit("版本目录不能位于待发布目录内")
    command = ["robocopy", str(src), str(dst), "/E", "/XJ", "/NFL", "/NDL", "/NJH", "/NJS", "/NP", "/R:1", "/W:1"]
    if dry_run:
        print("[dry-run]", subprocess.list2cmdline(command))
        print("[dry-run] 更新", channel / "version.json", "及共享入口", Path(LATEST) / "index.html")
        print("[dry-run]", PHONE + "sim/")
        return
    dst.mkdir(parents=True)
    rc = subprocess.run(command).returncode
    if rc >= 8:
        sys.exit(f"robocopy 失败：{rc}，版本指针仍指向上次发布")
    channel.mkdir(parents=True, exist_ok=True)
    for page, target in SIM_PAGES.items():
        write_atomic(channel / page, REDIRECT.format(prefix="../../", target=target))
    write_atomic(Path(LATEST) / "index.html", INDEX.format())
    source = src.relative_to(ROOT) if src.is_relative_to(ROOT) else src.name
    info = {"dir": name, "time": now.strftime("%Y-%m-%d %H:%M:%S"), "note": note, "source": str(source)}
    write_atomic(channel / "version.json", json.dumps(info, ensure_ascii=False))
    _reset_acl(dst)
    _reset_acl(LATEST)
    print("已发布模拟测试包", name, "→", PHONE + "sim/")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("export_dir")
    ap.add_argument("--note", default="")
    ap.add_argument("--sim", action="store_true", help="发布到独立的模拟测试入口")
    ap.add_argument("--dry-run", action="store_true", help="仅打印模拟测试发布计划（需同时指定 --sim）")
    a = ap.parse_args()
    src = os.path.abspath(a.export_dir)
    now = datetime.datetime.now()
    if a.sim:
        publish_sim(Path(src), a.note, now, a.dry_run)
        return
    if a.dry_run:
        ap.error("--dry-run 需同时指定 --sim")
    if not os.path.isfile(os.path.join(src, "index.pck")):
        sys.exit("导出目录里没有 index.pck：" + src)
    name = "b" + now.strftime("%m%d-%H%M")
    dst = os.path.join(SITE, name)
    # robocopy 比 shutil 快很多；返回值 < 8 都算成功
    rc = subprocess.run(["robocopy", src, dst, "/MIR", "/NFL", "/NDL", "/NJH", "/NJS", "/NP"]).returncode
    if rc >= 8:
        sys.exit("robocopy 失败：%d" % rc)
    os.makedirs(LATEST, exist_ok=True)
    for page, target in PAGES.items():
        if not os.path.isfile(os.path.join(dst, target)):
            print("警告：版本目录里没有", target)
        with open(os.path.join(LATEST, page), "w", encoding="utf-8", newline="\n") as f:
            f.write(REDIRECT.format(prefix="../", target=target))
    # 演示包发布共用入口模板，发布后仍能找到之前发布的模拟测试包。
    write_atomic(Path(LATEST) / "index.html", INDEX.format())
    info = {"dir": name, "time": now.strftime("%Y-%m-%d %H:%M"), "note": a.note, "source": os.path.relpath(src, ROOT)}
    with open(os.path.join(LATEST, "version.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(info, f, ensure_ascii=False)
    # 只清理本脚本建的 b<月日-时分> 目录，留最近 KEEP 个
    builds = sorted(d for d in os.listdir(SITE) if d.startswith("b") and len(d) == 10 and d[5] == "-")
    for old in builds[:-KEEP]:
        shutil.rmtree(os.path.join(SITE, old), ignore_errors=True)
        print("删掉旧版本", old)
    _reset_acl(dst)
    _reset_acl(LATEST)
    print("已发布", name, "→ https://10.0.4.78:8181/latest/")


if __name__ == "__main__":
    main()
