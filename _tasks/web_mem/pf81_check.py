"""PF-81 隔离自检。只用临时小包、现有模板和 Node 内存沙盒，不启动引擎、浏览器或服务器。"""
import json
from pathlib import Path
import re
import runpy
import struct
import subprocess
import tempfile
import unittest
from zipfile import ZipFile

HERE = Path(__file__).resolve().parent
TOOL = runpy.run_path(str(HERE / "pf81_pages.py"))
PF80 = TOOL["PF80"]
install = TOOL["install"]


def fake_pck(register=True, script=True):
    # 复现 Godot 的字符串设置和相对偏移表，特意让普通站也有同款网页和两个采集脚本。
    u32 = lambda n: struct.pack("<I", n)
    field = lambda data: u32(len(data)) + data
    key = b"autoload/PF80Memory" if register else b"autoload/NotPF80"
    value = u32(4) + field(("*res://" + TOOL["HUD"]).encode())
    files = {"project.binary": b"ECFG" + u32(1) + field(key) + field(value), TOOL["READ"]: b"extends RefCounted\r\n",
             TOOL["HUD"] + ".remap": ('[remap]\r\npath="res://' + TOOL["HUD"] + 'c"\r\n').encode()}
    if script:
        files[TOOL["HUD"] + "c"] = b"GDSC"
    body = bytearray()
    table = bytearray(u32(len(files)))
    for path, data in files.items():
        table += field(path.encode()) + struct.pack("<QQ16xI", len(body), len(data), 0)
        body += data
    return struct.pack("<4s5I2Q64x", b"GDPC", 4, 4, 7, 2, 2, 104, 104 + len(body)) + body + table


def fixture(site, **kw):
    # 仅取未导出的模板 HTML，模拟游戏入口和 PF-80 生成顺序，不访问真实站点。
    template = next((HERE.parents[2] / "网页出包" / "模板").glob("*release.zip"))
    with ZipFile(template) as z:
        page = z.read("godot.html").decode()
    pck = fake_pck(**kw)
    cfg = dict(canvasResizePolicy=2, executable="index", args=["--e01-on", "--", "--max-lv"],
               fileSizes={"index.pck": len(pck), "index.wasm": 4})
    page = page.replace("$GODOT_CONFIG", json.dumps(cfg)).replace("$GODOT_URL", "index.js")
    page = page.replace("$GODOT_HEAD_INCLUDE", PF80["SIM_MARKER"])
    for name, value in {"hub_e01on.html": page, TOOL["HUB"]: PF80["make_variant"](page, "--mem-hud=feed", "", True),
                        "index.js": "// 隔离样本", "content_manifest.json": "{}", "sim_content_hud.js": "// 隔离样本",
                        **{name: (HERE / name).read_text(encoding="utf-8") for name in PF80["ASSETS"]}}.items():
        (site / name).write_bytes(value.replace("\r\n", "\n").replace("\n", "\r\n").encode())
    (site / "index.pck").write_bytes(pck)
    (site / "index.wasm").write_bytes(b"\0asm")


# 以同一份模拟存储运行各档真实钩子，检查首画尺寸、旋转去重、前后台采样、冲突网址和独立索引。
NODE = r"""
const fs = require('node:fs'), vm = require('node:vm'), assert = require('node:assert/strict');
const input = JSON.parse(fs.readFileSync(0,'utf8')), store = new Map();
const localStorage = {getItem:k=>store.get(k), setItem:(k,v)=>store.set(k,v), removeItem:k=>store.delete(k)};
for (const [tag, hook, log, start] of input) {
  new vm.Script(log);
  const q=[], events={}, canvas={style:{},addEventListener(){}};
  const env={URLSearchParams, performance, localStorage, screen:{}, navigator:{}, innerWidth:393, innerHeight:852,
    addEventListener:(k,f)=>events[k]=f, requestAnimationFrame:f=>q.push(f), setInterval(){},
    location:{pathname:'/play-mem-'+tag+'.html',search:'?lowmem=1'},document:{body:{},readyState:'loading',
      currentScript:{dataset:{hud:'0'}}, getElementById:()=>canvas, addEventListener:(k,f)=>(events[k]??=[]).push(f)}};
  env.window=env;
  vm.runInNewContext(hook,env);
  assert.equal(env.__xxmem,undefined);
  assert.throws(()=>vm.runInNewContext(start,env),/PF-81/);
  env.location.search='';
  vm.runInNewContext(hook,env);
  vm.runInNewContext(start,env);
  const h=env.__xxmem;
  if (tag.endsWith('-css')) {
    assert.equal(canvas.width,393);
    env.innerWidth=852;env.innerHeight=393;
    events.resize();events.orientationchange();
    assert.equal(q.length,2);
    q.pop()();
    assert.equal(canvas.width,852);assert.equal(canvas.height,393);
  } else assert.equal(canvas.width,undefined);
  for(const t of [1,21,181]){h.frames++;q.shift()(t);}
  assert.equal(JSON.stringify(h.sample().slice(-4)), '[2,180,160,1]');
  env.document.hidden=true;
  for (const cb of events.visibilitychange) cb();
  assert.equal(h.sample().at(-1),null);
  assert.equal(JSON.parse(store.get('xxpf81.'+tag+'.index')).sessions[0].pf81.tier,tag);
}
assert.equal([...store.keys()].filter(k=>k.endsWith('.index')).length,input.length);
"""


class TestPages(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="pf81-test-")
        self.addCleanup(tmp.cleanup)
        self.site = Path(tmp.name)

    def test_groups(self):
        fixture(self.site)
        old = {p: p.read_bytes() for p in self.site.iterdir()}
        with self.assertRaises(ValueError):
            install(self.site, check=True)
        self.assertEqual(len(old), len(list(self.site.iterdir())))
        self.assertEqual(len(TOOL["variants"](self.site)), 13)
        self.assertEqual(install(self.site, True), 19)
        self.assertEqual(install(self.site, True, True), 19)
        self.assertEqual(install(self.site, True), 19)
        self.assertTrue(all(p.read_bytes() == raw for p, raw in old.items()))
        samples = []
        for path in self.site.glob("play-mem-*.html"):
            self.assertNotRegex(path.read_bytes(), rb"(?<!\r)\n|\r(?!\n)")
            tag = path.stem.removeprefix("play-mem-")
            page = path.read_text(encoding="utf-8")
            config = json.JSONDecoder().raw_decode(page.split(TOOL["CONFIG"])[1])[0]
            self.assertEqual(config["canvasResizePolicy"], 0 if tag.endswith("-css") else 2)
            self.assertEqual(config["args"][:4], ["--e01-on", "--", "--max-lv", "--mem-hud=feed"])
            self.assertEqual(config["args"][4], "--low-mem" if tag.startswith("low") else "--no-low-mem")
            self.assertEqual("--pf11d-nobg" in config["args"], tag.startswith("front"))
            hook = (self.site / f"pf81-{tag}.js").read_text(encoding="utf-8")
            log = (self.site / f"pf81-{tag}.html").read_text(encoding="utf-8")
            self.assertIn(f"xxpf81.{tag}.", log)
            self.assertIn(f'href="pf81-{tag}.html"', hook)
            self.assertLess(page.index(f'src="pf81-{tag}.js"'), page.index('src="index.js"'))
            start = page.split(TOOL["CONFIG"])[0].rsplit("<script>", 1)[1]
            samples.append([tag, hook, re.search(r"<script>(.*?)</script>", log, re.S)[1], start])
        self.assertEqual(len(samples), 6)
        subprocess.run(["node", "-e", NODE], input=json.dumps(samples).encode(), check=True)

    def test_reject_ordinary(self):
        fixture(self.site, register=False)
        with self.assertRaisesRegex(ValueError, "自动加载"):
            install(self.site)
        fixture(self.site, script=False)
        with self.assertRaisesRegex(ValueError, "重映射"):
            install(self.site)
        self.assertFalse(list(self.site.glob("pf81*")))

    def test_reject_conflict(self):
        fixture(self.site)
        target = self.site / "pf81.html"
        target.write_bytes(b"other")
        with self.assertRaisesRegex(ValueError, "未覆盖"):
            install(self.site)
        self.assertEqual(target.read_bytes(), b"other")
        self.assertFalse(list(self.site.glob("play-mem*")))


if __name__ == "__main__":
    unittest.main()
