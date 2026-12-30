extends Node
## PF-86：低内存档 / 低画质档的统一判定、辉光关守卫和 WebGL 上下文丢失兜底（2026-12-10）。故意不写 class_name。
##
## 统一判定：main._ready 最早阶段调 decide()，结果同时写回 warmup.gd 的 Warm.low_mem（PF-82 / PF-84 各处原本就读它，
## hub_portal.pf84_static、main._apply_mobile_tier 的阴影图集、warmup 的后台补建），之后各处只读这一个值，不再各自看 --low-mem。
## 优先级（高到低）：
##   1. --pf86-baseline：回到 PF-86 之前的样子（只认命令行 --low-mem / --no-low-mem；不读网址、不自动判定、不挂丢失兜底、
##      DPR 照旧封顶 2、辉光不关）
##   2. 网址 ?lowmem=1 / 0（也认 on/off、true/false）：强制开 / 关；?lowmem=0 同时清掉「上次丢失」标记
##   3. 命令行 --no-low-mem / --low-mem（网页上就是 GODOT_CONFIG.args 里 "--" 之后的参数）
##   4. localStorage 里有「上次上下文丢失」标记（LS_LOST）→ 开
##   5. 自动判定（只网页、只手机 UA；桌面浏览器一律不自动降档）：见 classify()
## 低内存档组合（MO-Q2，用户 2026-12-10 确认）：透视门静态门面（hub_portal，PF-84）、阴影图集 1024（main，PF-84）、
## DPR 封顶 1.5（main，本卡）、辉光关（本文件的守卫 + city_level_env.gd，本卡）、主城停手后台补建关（warmup，PF-82）。
## 单项对照开关：--pf86-no-auto（不自动判定）· --pf86-no-lost（不挂丢失兜底、不认丢失标记）· --pf86-glow-on（低内存档也留辉光）
##   · --dpr-cap=N（PF-84 原有，覆盖 DPR 封顶）· --pf84-shadow=N（PF-84 原有，覆盖阴影图集）

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const LS_LOST := "xx.lowmem.lost"

static var _args := OS.get_cmdline_user_args()
# 总开关与单项对照需共用PF-86 的取值。
static var baseline := PerfFlags.baseline("PF-86", _args)
## 统一的低内存档判定结果（decide() 之前先按命令行给个值，和 warmup.gd 原来的初值一样）
static var low_mem := _args.has("--low-mem") and not _args.has("--no-low-mem")
## 判定来源：baseline / url / cmdline / lost / auto / default
static var source := "default"
## 判定依据（打日志、探针读）
static var reasons := PackedStringArray()
## 网页上读到的设备信息（navigator / screen / WebGL 渲染器 / 网址参数 / 丢失标记）；非网页为空
static var info: Dictionary = {}
static var decided := false
static var lost_hook := false
static var glow_guard := false
## 守卫一共关了几次辉光（探针读）
static var glow_offs := 0


## 统一判定。只在开机最早调一次（main._ready）；再调直接返回上次结果
static func decide() -> bool:
	if decided:
		return low_mem
	decided = true
	reasons = PackedStringArray()
	var cmd_on := _args.has("--low-mem")
	var cmd_off := _args.has("--no-low-mem")
	if baseline:
		low_mem = cmd_on and not cmd_off
		source = "baseline"
		reasons.append("--pf86-baseline：只认命令行")
		_log()
		return low_mem
	var web := OS.has_feature("web")
	if web:
		info = _read_web()
	var url := str(info.get("url", "")).to_lower()
	var lost := str(info.get("lost", ""))
	if url in ["1", "on", "true", "yes"]:
		low_mem = true
		source = "url"
		reasons.append("网址 ?lowmem=" + url)
	elif url in ["0", "off", "false", "no"]:
		low_mem = false
		source = "url"
		reasons.append("网址 ?lowmem=" + url + "（已清丢失标记）")
	elif cmd_off:
		low_mem = false
		source = "cmdline"
		reasons.append("--no-low-mem")
	elif cmd_on:
		low_mem = true
		source = "cmdline"
		reasons.append("--low-mem")
	elif lost != "" and not _args.has("--pf86-no-lost"):
		low_mem = true
		source = "lost"
		reasons.append("上次 WebGL 上下文丢失（localStorage %s=%s）" % [LS_LOST, lost.left(80)])
	elif web and not _args.has("--pf86-no-auto"):
		var c := classify(info)
		low_mem = bool(c["low"])
		source = "auto"
		reasons.append_array(c["why"] as PackedStringArray)
	else:
		low_mem = false
		source = "default"
		reasons.append("非网页且无命令行开关")
	_log()
	return low_mem


# PF-153：桌面 UA 的 iPad 和部分宿主缺少引擎手机标记。画质与内存共用同一份设备观测，
# 不从触摸能力或显卡厂牌单独推断手机，也不把“移动端”直接等同于“低内存”。
static func mobile_family(o: Dictionary) -> String:
	var ua := str(o.get("ua", ""))
	if (ua.contains("iPhone") or ua.contains("iPod") or ua.contains("iPad")
			or (str(o.get("platform", "")) == "MacIntel" and int(o.get("touch", 0)) > 1)):
		return "ios"
	if ua.contains("Android") or ua.contains("HarmonyOS") or ua.contains("OpenHarmony"):
		return "android"
	return "mobile" if ua.contains("Mobile") else ""


## 自动判定规则（保守：只认手机；桌面浏览器 / 原生桌面一律 false）。info 字段同 _read_web()。探针拿样本表直接测这一个函数
## 判低端（任一条成立）：
##   · navigator.deviceMemory ≤ 4（Chromium 把内存按 2 的幂取整、上限 8，6 GB 的机器多半报 4）
##   · 安卓且 navigator.hardwareConcurrency ≤ 4（iOS 不看核数）
##   · iPhone 且屏幕短边不是 402 / 420 / ≥440（这几种是 8 GB 机型：16 Pro / 17 / 17 Pro、Air、16 Pro Max / 17 Pro Max；
##     其余按「6 GB 及以下」算，15 Pro / 16 / 16 Plus 会被算进来，宁可多降）
##   · GPU 渲染器是中低端：Adreno 6xx 的 600–629、7xx 的 700–719、6 以下的一切；Mali-4xx / Mali-T / Mali-G31～G76 / Mali-G310～G5xx；
##     PowerVR / IMG；软件渲染（SwiftShader / llvmpipe）
static func classify(o: Dictionary) -> Dictionary:
	var ua := str(o.get("ua", ""))
	# 识别为移动端只决定能否应用后续规则，低内存门槛沿用 PF-86。
	var family := mobile_family(o)
	var ios := family == "ios"
	var android := family == "android"
	var mobile := not family.is_empty()
	var why := PackedStringArray()
	var low := false
	var gpu := str(o.get("gpu", ""))
	var mem := float(o.get("mem", -1))
	var cores := int(o.get("cores", -1))
	var short_side := mini(int(o.get("sw", 0)), int(o.get("sh", 0)))
	var long_side := maxi(int(o.get("sw", 0)), int(o.get("sh", 0)))
	why.append("手机=%s iOS=%s 安卓=%s gpu=\"%s\" mem=%s cores=%d screen=%dx%d" % [str(mobile), str(ios), str(android), gpu, str(mem), cores, short_side, long_side])
	if not mobile:
		why.append("非手机 UA：桌面浏览器不自动降档")
		return {"low": false, "mobile": false, "why": why}
	if mem > 0.0 and mem <= 4.0:
		low = true
		why.append("deviceMemory=%s ≤ 4" % str(mem))
	if android and not ios and cores > 0 and cores <= 4:
		low = true
		why.append("安卓 hardwareConcurrency=%d ≤ 4" % cores)
	if ua.contains("iPhone") and short_side > 0 and not (short_side == 402 or short_side == 420 or short_side >= 440):
		low = true
		why.append("iPhone 屏幕短边 %d 属 6 GB 及以下机型" % short_side)
	var g := gpu_low(gpu)
	if g != "":
		low = true
		why.append("GPU 中低端：" + g)
	if not low:
		why.append("未命中低端规则")
	return {"low": low, "mobile": true, "why": why}


## GPU 渲染器字符串是不是中低端；是返回理由，不是返回 ""
static func gpu_low(gpu: String) -> String:
	var g := gpu.to_lower()
	if g == "":
		return ""
	if g.contains("swiftshader") or g.contains("llvmpipe") or g.contains("software"):
		return "软件渲染"
	if g.contains("powervr") or g.contains("img bxm") or g.contains("img dxt") or g.contains("img axm"):
		return "PowerVR / IMG"
	var re := RegEx.new()
	re.compile("adreno[^0-9]*([0-9]{3})")
	var m := re.search(g)
	if m != null:
		var n := int(m.get_string(1))
		if n < 600 or (n >= 600 and n < 630) or (n >= 700 and n < 720):
			return "Adreno %d" % n
		return ""
	re.compile("mali[- ]*([gt]?)([0-9]+)")
	m = re.search(g)
	if m != null:
		var kind := m.get_string(1)
		var n2 := int(m.get_string(2))
		if kind == "" or kind == "t":
			return "Mali-%s%d" % [kind.to_upper(), n2]
		if (n2 < 100 and n2 <= 76) or (n2 >= 100 and n2 < 600):
			return "Mali-G%d" % n2
	return ""


## 因为显卡弱才进低内存档的手机（多数安卓中低端）。iPhone 读不到型号，只按内存判低的不算。
## 辉光和 DPR 封顶在这类手机上放开了：K20 实测辉光一帧 1.4 毫秒、画布 2 倍多占约 10 MB，稳 30 帧里放得下（PF-182，用户 2026-12-23 定）
static func weak_gpu() -> bool:
	return low_mem and not baseline and not PerfFlags.baseline("PF-182", _args) and gpu_low(str(info.get("gpu", ""))) != "" \
			and not mobile_family(info).is_empty()


## 辉光关：低内存档且没被 --pf86-glow-on / --pf86-baseline 豁免。city_level_env.gd 建环境时读；主城 / 其余关卡靠守卫节点
static func glow_off() -> bool:
	return low_mem and not baseline and not weak_gpu() and not _args.has("--pf86-glow-on")


## 网页设备像素比封顶的缺省值：低内存档 1.5（MO-Q2），弱显卡手机和其余 2。--dpr-cap=N 仍在 main 里覆盖
static func dpr_cap_default() -> float:
	return 1.5 if low_mem and not baseline and not weak_gpu() else 2.0


## 开机挂上：辉光守卫（低内存档时）和网页上下文丢失兜底（网页一律挂）。main._ready 在 decide() 之后调
static func install(host: Node) -> void:
	if baseline:
		return
	if glow_off():
		var s := load("res://scripts/mem_tier.gd") as GDScript
		var guard := s.new() as Node
		guard.name = "PF86GlowGuard"
		host.add_child(guard)
		glow_guard = true
	if OS.has_feature("web") and not _args.has("--pf86-no-lost"):
		JavaScriptBridge.eval(LOST_JS, true)
		lost_hook = true
		print("[PF86] 已挂 WebGL 上下文丢失兜底（丢失时写 localStorage %s、中文提示、自动刷新进低内存档）" % LS_LOST)


static func _log() -> void:
	print("[PF86] 低内存档=%s 来源=%s 依据=%s" % ["是" if low_mem else "否", source, " | ".join(reasons)])
	if low_mem:
		print("[PF86] 低内存档组合：透视门静态门面、阴影图集 1024、DPR 封顶 %.1f、辉光%s、主城后台补建关" % [dpr_cap_default(), "关" if glow_off() else "开（--pf86-glow-on）"])


static func _read_web() -> Dictionary:
	var s: Variant = JavaScriptBridge.eval(READ_JS, true)
	if typeof(s) != TYPE_STRING:
		return {"err": "eval 返回 %s" % type_string(typeof(s))}
	var d: Variant = JSON.parse_string(str(s))
	return d if d is Dictionary else {"err": "JSON 解析失败"}


# ---------- 守卫节点（只在低内存档、辉光关时挂一个） ----------
# 主城（学院昼夜 ac_daynight.gd 开着辉光）、涩谷（city_level_env，那边自己也判）、斗法场 / 大世界等各关卡的环境都由各自脚本建，
# 不逐个改，统一在这里每帧看一眼当前世界和镜头的环境：开着就关掉（只是读两个属性，开销可忽略）。调参面板再打开也会被关回去

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000      # 排在各关卡建环境之后，当帧就关


func _process(_dt: float) -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var w := vp.find_world_3d()
	if w != null and w.environment != null and w.environment.glow_enabled:
		w.environment.glow_enabled = false
		glow_offs += 1
	var c := vp.get_camera_3d()
	if c != null and c.environment != null and c.environment.glow_enabled:
		c.environment.glow_enabled = false
		glow_offs += 1


# ---------- 网页脚本 ----------

## 读网址参数、丢失标记、navigator / screen、WebGL 渲染器（用引擎自己的画布上下文：getContext('webgl2') 对已有上下文的画布
## 只是取回同一个，不新建；WEBGL_debug_renderer_info 拿不到时退回 RENDERER）。?lowmem=0 顺手清掉丢失标记
const READ_JS := """(function(){var o={};try{
var K='xx.lowmem.lost';var v=null;try{v=new URLSearchParams(location.search||'').get('lowmem');}catch(e){}
o.url=(v===null||v===undefined)?'':String(v);var lv=o.url.toLowerCase();
if(lv==='0'||lv==='off'||lv==='false'||lv==='no'){try{localStorage.removeItem(K);}catch(e){}o.lost_cleared=1;}
try{o.lost=localStorage.getItem(K)||'';}catch(e){o.lost='';}
var n=navigator;o.ua=String(n.userAgent||'');o.platform=String(n.platform||'');o.touch=Number(n.maxTouchPoints||0);
o.mem=(typeof n.deviceMemory==='number')?n.deviceMemory:-1;o.cores=(typeof n.hardwareConcurrency==='number')?n.hardwareConcurrency:-1;
var sc=window.screen||{};o.sw=Number(sc.width||0);o.sh=Number(sc.height||0);o.dpr=Number(window.devicePixelRatio||1);
o.gpu='';o.gpu_vendor='';var cv=document.getElementById('canvas')||document.querySelector('canvas');var gl=null;
if(cv){try{gl=cv.getContext('webgl2');}catch(e){}}
if(gl){var x=null;try{x=gl.getExtension('WEBGL_debug_renderer_info');}catch(e){}
try{o.gpu=String((x?gl.getParameter(x.UNMASKED_RENDERER_WEBGL):gl.getParameter(gl.RENDERER))||'');}catch(e){}
try{o.gpu_vendor=String((x?gl.getParameter(x.UNMASKED_VENDOR_WEBGL):gl.getParameter(gl.VENDOR))||'');}catch(e){}}
}catch(e){o.err=String(e);}return JSON.stringify(o);})()"""

## 上下文丢失兜底：挂在 window 的捕获阶段（webglcontextlost 不冒泡，但捕获阶段照样先经过 window），所以比引擎挂在画布上的
## 英文 alert 先跑：先写 localStorage 标记（下次打开自动进低内存档），再弹中文提示、3 秒后自动刷新。
## 普通页面（演示页）拦下事件，不弹引擎的英文 alert；带 PF-80 内存钩子的 *_mem 页面（window.__xxmem）不拦，让钩子照常记读数，
## 也不自动刷新（留着看读数），钩子自己的框里有「用低画质重新进入」按钮
const LOST_JS := """(function(){try{if(window.__xxLowMemHook)return;window.__xxLowMemHook=1;var K='xx.lowmem.lost';
window.addEventListener('webglcontextlost',function(ev){
try{localStorage.setItem(K,JSON.stringify({at:Date.now(),page:location.pathname}));}catch(e){}
try{console.warn('[PF86] WebGL 上下文丢失：已写 '+K+'，下次打开自动用低内存档');}catch(e){}
var again=function(){try{sessionStorage.setItem('xiuxian:room-intro:'+location.pathname,String(Date.now()+30000));}catch(e){}location.reload();};
var hud=!!window.__xxmem;if(!hud){try{ev.preventDefault();ev.stopImmediatePropagation();}catch(e){}}
var show=function(){if(!document.body||document.getElementById('xx-lowmem-lost'))return;
var d=document.createElement('div');d.id='xx-lowmem-lost';
d.style.cssText='position:fixed;left:50%;top:50%;transform:translate(-50%,-50%);z-index:2147483647;max-width:86vw;padding:18px 22px;border-radius:14px;background:#fff;color:#161a26;font:16px/1.5 sans-serif;box-shadow:0 6px 28px rgba(0,0,0,.35);text-align:center';
d.innerHTML='<b style="font-size:18px">画面资源不足，正在用低画质重新进入</b><p style="margin:8px 0 12px">手机内存不够，浏览器收回了画面。以后打开也会自动用低画质（省内存）档；网址加 ?lowmem=0 可切回。</p><button type="button" style="font:16px sans-serif;padding:6px 18px;border-radius:8px;border:0;background:#ff7a3d;color:#fff">立即重新进入</button>';
d.querySelector('button').addEventListener('click',again);document.body.appendChild(d);};
if(!hud){setTimeout(show,0);setTimeout(again,3000);}
},true);}catch(e){}})()"""
