// PF-182 诊断：把引擎链接过的每个着色器程序的源码报回电脑，给手机上的编译小测试页用。只在 route_probe.py --dumpsrc 时插入。
(() => {
  const P = WebGL2RenderingContext.prototype, link = P.linkProgram, tfv = P.transformFeedbackVaryings, tf = new WeakMap();
  P.transformFeedbackVaryings = function (p, v, m) { tf.set(p, m + ',' + v.join(',')); return tfv.call(this, p, v, m); };
  P.linkProgram = function (p) {
    // 预编要关掉。它编的是清单里裁剪过的源码，录下来记号和引擎的原文对不上，做出来的新清单一个都接不上
    const k = window.__pkGL;
    if (k && k.warm && !k.__dumping) { k.__dumping = true; k.warm = () => 0; }
    const s = (this.getAttachedShaders(p) || []).map(x => [this.getShaderParameter(x, 0x8B4F), this.getShaderSource(x)]);
    fetch('/src', {method: 'POST', body: JSON.stringify({ms: Math.round(performance.now()), fed: !!(window.__pkGL || {}).fed, tf: tf.get(p) || 0, s})}).catch(() => {});
    return link.call(this, p);
  };
})();
