"""PF-182 诊断：给打过 patch_gl_keep.py 的测试站点加一个「作废账目」入口，供 gl_ab.js 在同一次运行里来回开关。只用于测试站点，不进正式包。
用法：python -I -X utf8 _tasks/web_probe/gl_ab_site.py <站点目录>
"""
import sys
from pathlib import Path

OLD = 'console.log("[perf] 显卡状态去重已开")};'
NEW = ('gl.__reset=(v,a,u,unit,p)=>{Object.assign(zero,mk(null));want=real=v?v.__s=mk(v):zero;ab=a;ub=u;ubo.length=0;wu=ru=unit;B.fill(undefined);'
       'prog=p;if(p)ep=p.__ep=(p.__ep||1)+1;caps.clear();b0=b1=b2=b3=be=-1};' + OLD)
js = Path(sys.argv[1]) / "index.js"
text = js.read_bytes().decode("utf-8")
if NEW in text:
    print("已经加过")
elif text.count(OLD) != 1:
    raise SystemExit("站点没打 patch_gl_keep.py")
else:
    temp = js.with_name("index.js.tmp")
    temp.write_bytes(text.replace(OLD, NEW).encode("utf-8"))
    temp.replace(js)
    print("已加")
