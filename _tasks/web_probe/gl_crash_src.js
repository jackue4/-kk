// 诊断：手机显卡驱动编某段着色器时直接崩（黑鲨 4S，骁龙 870）。每段源码先同步报回电脑，再编、再等结果，
// 所以浏览器一死，.src.jsonl 里最后一条就是凶手。k20_route.py --dumpsrc --inject=gl_crash_src.js 时用。很慢，别拿来看帧率。
(() => {
  const P = WebGL2RenderingContext.prototype, comp = P.compileShader, link = P.linkProgram;
  const say = o => { try { const x = new XMLHttpRequest(); x.open('POST', '/src', false); x.send(JSON.stringify(o)); } catch (e) {} };
  let n = 0;
  P.compileShader = function (s) {
    const i = ++n, t = performance.now();
    say({at: 'compile', i, type: this.getShaderParameter(s, 0x8B4F), src: this.getShaderSource(s)});
    comp.call(this, s);
    const ok = this.getShaderParameter(s, 0x8B81);
    s.__i = i;
    if (!ok) say({at: 'bad', i, log: this.getShaderInfoLog(s)});
  };
  P.linkProgram = function (p) {
    const ids = (this.getAttachedShaders(p) || []).map(s => s.__i);
    say({at: 'link', ids});
    link.call(this, p);
    const ok = this.getProgramParameter(p, 0x8B82);
    say({at: 'linked', ids, ok});
  };
})();
