"""仅在内存给本机路线探针补 PF-83 日志与指定尺寸的上传、删除计数。参数及手机共享锁沿用 route_probe。"""

import importlib.util
from pathlib import Path

# 只给指定的十个尺寸记零级图。弱键避免测量持有纹理，影子绑定表不向驱动同步查询。
HOOK = r"""<script>(() => {
  const dimensions = new Set(['3600x720','1568x1600','1456x1472','1080x816','1000x784','544x504','544x320',
    '2080x3840','1536x1024','1024x1024']);
  const gl = WebGL2RenderingContext.prototype, contexts = new WeakMap(), known = new WeakMap();
  const stats = {made:{},live:{},miss:0};
  function state(c) {
    let s = contexts.get(c);
    if (!s) {s={slot:33984,bound:{}};contexts.set(c,s);}
    return s;
  }
  function forget(t) {
    const key = known.get(t);
    if (key) {stats.live[key]--;known.delete(t);}
  }
  // 只读绑定，不改传入的目标、参数或资源。删除以实际纹理为准，避免将不同尺寸的同名图合并。
  const active = gl.activeTexture, bind = gl.bindTexture, del = gl.deleteTexture;
  gl.activeTexture = function(unit) {state(this).slot=unit;return active.apply(this,arguments);};
  gl.bindTexture = function(target,t) {
    if (target===3553) {const s=state(this);s.bound[s.slot]=t;}
    return bind.apply(this,arguments);
  };
  gl.deleteTexture = function(t) {
    forget(t);
    const s=state(this);
    for (const slot in s.bound) if (s.bound[slot]===t) delete s.bound[slot];
    return del.apply(this,arguments);
  };
  for (const method of ['texImage2D','compressedTexImage2D','texStorage2D']) {
    const orig = gl[method];
    gl[method] = function(target,level,fmt,w,h) {
      const result = orig.apply(this,arguments);
      if (target!==3553 || (method!=='texStorage2D' && level!==0)) return result;
      const s=state(this), t=s.bound[s.slot];
      forget(t);
      const size=w+'x'+h;
      if (!dimensions.has(size)) return result;
      if (!t) {stats.miss++;return result;}
      const key=method+'/'+size+'/0x'+fmt.toString(16);
      stats.made[key]=(stats.made[key]||0)+1;
      stats.live[key]=(stats.live[key]||0)+1;
      known.set(t,key);
      return result;
    };
  }
  // 仅在原路线快照上附加读数，避免额外网络请求和新持久化。
  const snap=window.__mem_snap;
  window.__mem_snap=()=>JSON.stringify({...JSON.parse(snap()),pf126:stats});
})();</script>"""


def instrument():
    path = Path(__file__).resolve().parents[1] / "web_probe" / "route_probe.py"
    spec = importlib.util.spec_from_file_location("pf126_base", path)
    route = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(route)
    if route.HOOK.count("|pf10e)") != 1 or "window.__mem_snap =" not in route.HOOK:
        raise ValueError("原路线注入点变化，请先校验")
    # 复用原自建试玩服、座位隔离、锁及清理逻辑，不改已冻结的模拟包或原入口。
    route.HOOK = route.HOOK.replace("|pf10e)", "|pf10e|pf83)") + HOOK
    return route


if __name__ == "__main__":
    raise SystemExit(instrument().main())
