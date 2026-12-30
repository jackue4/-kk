// PF-182 诊断：记下每次压缩贴图和数组贴图上传的格式、尺寸、图形接口报错、数据是不是全零。
// k20_route.py --glup 时注入，结果分批写进页面日志，不影响正式包。查错误会强制等显卡，这一轮不看帧率。
(() => {
  const P = window.WebGL2RenderingContext && WebGL2RenderingContext.prototype;
  if (!P) return;
  const seen = new Map();
  const say = (t) => console.log('[perf] GLUP ' + t);
  const blank = (d, off, len) => {
    if (!d || !d.length) return 'none';
    const o = off || 0, n = len || d.length - o, step = Math.max(1, (n / 997) | 0);
    for (let i = 0; i < n; i += step) if (d[o + i]) return 'ok';
    return 'zero';
  };
  const wrap = (name, pick) => {
    const old = P[name];
    if (!old) return;
    P[name] = function (...a) {
      while (this.getError()) { /* 先清掉别处留下的错误 */ }
      const r = old.apply(this, a);
      const e = this.getError();
      const [fmt, size, data] = pick(a);
      const key = name + ' 0x' + fmt.toString(16) + ' err=' + e + ' ' + data;
      const row = seen.get(key) || { n: 0, eg: size };
      row.n += 1;
      if (!seen.has(key) || e && row.n < 4) say(key + ' ' + size);
      seen.set(key, row);
      return r;
    };
  };
  wrap('compressedTexImage2D', (a) => [a[2], a[3] + 'x' + a[4] + ' lv' + a[1], blank(a[6], a[7], a[8])]);
  wrap('compressedTexImage3D', (a) => [a[2], a[3] + 'x' + a[4] + 'x' + a[5] + ' lv' + a[1], blank(a[7], a[8], a[9])]);
  wrap('compressedTexSubImage3D', (a) => [a[8], a[5] + 'x' + a[6] + ' z' + a[4] + ' lv' + a[1], blank(a[9], a[10], a[11])]);
  wrap('texImage3D', (a) => [a[2], a[3] + 'x' + a[4] + 'x' + a[5] + ' lv' + a[1], a[9] ? blank(a[9], a[10]) : 'none']);
  wrap('texStorage3D', (a) => [a[2], a[3] + 'x' + a[4] + 'x' + a[5] + ' lv' + a[1], '-']);
  setInterval(() => { if (seen.size) say('汇总 ' + [...seen].map(([k, v]) => k + ' ×' + v.n).join(' | ')); }, 30000);
  const get = HTMLCanvasElement.prototype.getContext;
  HTMLCanvasElement.prototype.getContext = function (...a) {
    const gl = get.apply(this, a);
    if (gl && gl.getSupportedExtensions && !this.__glup) { this.__glup = 1; say('扩展 ' + (gl.getSupportedExtensions() || []).filter((x) => /compress|astc|etc|s3tc|bptc|float|timer/.test(x)).join(' ')); }
    return gl;
  };
})();
