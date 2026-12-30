"""R-47 仅限本机 Edge 模拟页。用原 route_probe 计时，追加视口、首次同步与实际绘制，不改包或重复查询 GL。"""
import importlib.util
import json
from pathlib import Path
import sys

# 放在原钩子闭包里以复用已取得的源码，避免多调用 getProgramParameter 影响等待时长。
# PK 在首次 createShader 时才接管实例，原型这里看到的是它确实下发的绑定和绘制。
OBS = r"""
  const r47 = {links:[], views:[], draws:[]};
  const mats = new WeakSet(), targets = new WeakMap();
  let stage = '', view = [0,0], current = null, xyz = null, viewCalls = 0, eventId = 0;
  const wrap47 = (k, f) => {const old=P[k]; P[k]=f(old);};
  const watching = () => stage==='hub' || stage==='city.enter1' || stage==='city.near';
  wrap47('viewport', old => function(x,y,w,h) {
    viewCalls++;
    if (watching() && (w!==view[0] || h!==view[1]) && w===h && w>=128 && r47.views.length<50)
      r47.views.push([Math.round(performance.now()),w,h]);
    view=[w,h];
    return old.apply(this,arguments);
  });
  const record47 = (p, q, elapsed) => {
    if (q!==0x8B82 || !watching() || !p || targets.has(p)) return;
    const f=src.get(frag.get(p))||'', v=p.__v;
    const scene=f.indexOf('uniform SceneDataBlock')>=0;
    const match=f.length===90443 && f.indexOf('m_albedo')>=0;
    if (stage==='hub' && !match && !(v && !v.ready && v.st===2)) return;
    if (r47.links.length>=24) return;
    const rec={stage,id:++eventId,ms:Math.round(performance.now()),wait_ms:elapsed,view,scene,len:f.length,
      pending:v ? !v.ready : null,depth:v ? v.depth : null,match};
    if (match || (v && !v.ready && v.st===2)) {
      rec.defs=(f.slice(0,4500).match(/^#define .+$/gm)||[]).slice(0,36).map(s=>s.slice(0,100));
      rec.fields=(f.match(/^[^\n]*\bm_(?:albedo|roughness|metallic|emission|uv1|alpha)\w*[^\n]*$/gm)||[]).slice(-16).map(s=>s.trim().slice(0,180));
      // 顶点色乘进反照率是房间怪物材质的一条线索，不凭长度或字段前缀断定模型身份。
      rec.albedo_lines=(f.match(/^[^\n]*albedo_tex[^\n]*$/gm)||[]).slice(-8).map(s=>s.trim().slice(0,160));
      rec.group=v && v.g ? v.g.n : null;
    }
    r47.links.push(rec);
    if (match || (v && !v.ready && v.st===2)) targets.set(p,rec);
  };
  wrap47('getUniformLocation',old=>function(p,key){
    const l=old.apply(this,arguments);
    if (l && key==='world_transform') mats.add(l);
    return l;
  });
  wrap47('useProgram',old=>function(p){
    current=p && targets.get(p);
    xyz=null;
    return old.apply(this,arguments);
  });
  wrap47('uniformMatrix4fv',old=>function(l,t,data,offset){
    if (current && mats.has(l) && data) {
      const i=(offset||0)+12;
      xyz=[data[i],data[i+1],data[i+2]];
    }
    return old.apply(this,arguments);
  });
  // 每个同步程序仅采最早的若干次真实绘制，保留全局坐标、顶点或索引数及实例数以和场景样本交叉核对。
  for(const k of ['drawArrays','drawElements','drawArraysInstanced','drawElementsInstanced','drawRangeElements']){
    wrap47(k,old=>function(){
      if (current && watching() && (current.calls||0)<24 && r47.draws.length<96) {
        current.calls=(current.calls||0)+1;
        const a=arguments;
        const count=k==='drawRangeElements'?a[3]:(k.startsWith('drawArrays')?a[2]:a[1]);
        const instances=k==='drawElementsInstanced'?a[4]:(k==='drawArraysInstanced'?a[3]:1);
        r47.draws.push({link_id:current.id,link_ms:current.ms,stage,ms:Math.round(performance.now()),view,k,count,instances,xyz});
      }
      return old.apply(this,arguments);
    });
  }
  const before47=window.__pfRoutePost;
  window.__pfRoutePost=r=>{
    stage=r.seg;
    r.r47={viewport_calls:viewCalls,links:r47.links.splice(0),views:r47.views.splice(0),draws:r47.draws.splice(0)};
    viewCalls=0;
    before47(r);
  };
"""


def install():
    spec = importlib.util.spec_from_file_location("pf116_route", Path(__file__).with_name("route_probe.py"))
    route = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(route)
    # 在原计时完成后取样，保障原时间字段的口径。接口改变即退出，避免悄悄空采。
    key = "M.seen.add(p);"
    end = "})();</script>"
    if route.HOOK.count(key) != 1 or route.HOOK.count(end) != 1:
        raise SystemExit("原采集钩子已变，需要重新核对")
    route.HOOK = route.HOOK.replace(key, key + " record47(p,q,d);").replace(end, OBS + end)
    original = route.build_page

    def build(site, args, maps):
        if (args.target != "edge" or maps != "city" or args.maps != "city" or args.rounds != 1
                or args.gltime or args.secs < 3 or args.drop_at or args.stop_at or args.no_e01
                or args.args.strip() not in ("", "--pf14h-baseline") or args.query != "r=1"):
            raise SystemExit("仅限本机 Edge，--maps city --rounds 1 --secs 4，保持默认 E-01")
        return original(site, args, maps)

    route.build_page = build
    return route


def read(path):
    data = json.loads(path.read_text(encoding="utf-8"))
    rows = {r["seg"]:r for r in data["segs"]}
    if (data["status"] != "ok" or data["events"] or not rows["done"]["ok"] or not rows["boot"]["room"]
            or "city.near" not in rows or not rows["city.enter1"]["ok"]
            or any(s["page"]["lost"] or s["page"]["vis"] != "visible" for s in data["segs"])
            or not any(s["r47"].get("viewport_calls") or s["r47"]["views"] for s in data["segs"])):
        raise SystemExit("运行未完整，请复核原始日志")
    for seg in ("city.enter1", "city.near", "city.mid"):
        print(seg, rows[seg]["page_ms"], rows[seg]["page"]["pk"])
        print(json.dumps(rows[seg]["r47"], ensure_ascii=False))


if __name__ == "__main__":
    if sys.argv[1:2] == ["--read"]:
        read(Path(sys.argv[2]))
    else:
        raise SystemExit(install().main())
