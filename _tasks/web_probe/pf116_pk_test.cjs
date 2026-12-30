// 不启动浏览器，用同一套调用顺序验证源文件、压缩副本和预设，防止只改源文件忘记同步。
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const read = file => fs.readFileSync(path.join(__dirname, file), 'utf8').trim();
const src = read('../perf_kit/web/pk_gl.js');
const built = read('../perf_kit/web_gl_patch.js');
const head = read('../../export_presets.cfg').match(/^html\/head_include=(.*)$/m);
assert.ok(head && JSON.parse(head[1]).startsWith('<script>' + built + '</script>'));
assert.equal(src.split('\n').map(l => l.trim().replace(/\s+\/\/ .*$/, ''))
  .filter(l => l && !l.startsWith('//')).join(' '), built);

function run(code, ext, search) {
  const raf = [], calls = [];
  class GL {
    createShader() { return {}; }
    getExtension(name) {
      assert.equal(name, 'KHR_parallel_shader_compile');
      if (ext === 'throw') throw Error('不可用');
      return ext;
    }
    enable() {}
    disable() {}
    getParameter() { return 77; }
    shaderSource(s, text) { s.text = text; }
    getShaderSource(s) { return s.text; }
    compileShader() { calls.push('compile'); }
    getShaderParameter() { return false; }
    getShaderInfoLog() { return '原生编译日志'; }
    attachShader() {}
    linkProgram() { calls.push('link'); }
    getProgramParameter(p, k) { return k === 0x91B1 ? p.ready : true; }
    useProgram() { calls.push('use'); }
    drawArrays() { calls.push('draw'); }
    drawElements() { calls.push('draw'); }
    uniform1i() { calls.push('sampler'); }
    getUniformLocation() { return {real: true}; }
    deleteProgram() { calls.push('delete'); }
    viewport() {}
  }
  const native = {...Object.getOwnPropertyDescriptors(GL.prototype)};
  const ctx = {WebGL2RenderingContext: GL, location: {search}, performance, console,
    requestAnimationFrame: f => raf.push(f)};
  ctx.window = ctx;
  vm.runInNewContext(code, ctx);
  const gl = new GL(), st = ctx.window.__pkGL;
  const a = gl.createShader(), b = gl.createShader(), p = {};
  if (search.includes('nopk')) {
    assert.equal(st, undefined);
    assert.deepEqual(Object.getOwnPropertyDescriptors(GL.prototype), native);
    return;
  }
  gl.enable(3089);
  assert.equal(gl.getParameter(3089), true);
  gl.disable(3089);
  assert.equal(gl.getParameter(3089), false);
  assert.equal(gl.getParameter(0), 77);
  for (const s of [a,b]) {
    gl.shaderSource(s, 'uniform SceneDataBlock {};' );
    gl.compileShader(s);
    gl.attachShader(p,s);
  }
  gl.linkProgram(p);
  if (!ext || ext === 'throw' || !ext.COMPLETION_STATUS_KHR) {
    assert.equal(st.mode, 'scissor');
    for (const k of Object.keys(native)) {
      if (!['enable','disable','getParameter'].includes(k)) assert.equal(gl[k], native[k].value);
    }
    assert.equal(gl.getShaderParameter(a, 0x8B81), false);
    assert.equal(gl.getShaderInfoLog(a), '原生编译日志');
    gl.useProgram(p);
    gl.drawArrays();
    assert.deepEqual(calls, ['compile','compile','link','use','draw']);
    assert.equal(raf.length + st.hid + st.sync + st.issued + st.n(), 0);
    return;
  }
  // 第一次绑定只存配置，第二次才提交；跳画数按绘制调用算，另一画布不受该程序影响。
  assert.equal(st.mode, 'parallel');
  gl.useProgram(p);
  const loc = gl.getUniformLocation(p, 'tex');
  p.uniformLocsById = {1: loc};
  gl.uniform1i(loc, 2);
  assert.deepEqual(calls, []);
  if (search.includes('offscreen')) {
    gl.drawingBufferWidth = 1280;
    gl.drawingBufferHeight = 720;
    gl.viewport(0,0,64,64);
  }
  gl.useProgram(p);
  gl.drawArrays();
  gl.drawElements();
  if (search.includes('offscreen')) {
    assert.equal(st.sync, 1);
    assert.equal(st.hid + st.n(), 0);
    assert.deepEqual(calls, ['compile','compile','link','use','sampler','draw','draw']);
    raf.shift()();
    assert.equal(raf.length, 0);
    return;
  }
  assert.equal(st.hid, 2);
  assert.equal(st.n(), 1);
  assert.deepEqual(calls, ['compile','compile','link']);
  assert.equal(new GL().drawArrays, native.drawArrays.value);
  raf.shift()();
  assert.equal(st.n(), 1);
  p.ready = true;
  raf.shift()();
  assert.equal(raf.length, 0);
  for (let i = 0; i < 3; i++) assert.equal(st.n(), 0);
  assert.equal(st.clean, 3);
  gl.useProgram(p);
  gl.drawArrays();
  assert.equal(p.uniformLocsById[1], 0);
  assert.deepEqual(calls, ['compile','compile','link','use','sampler','draw']);
  assert.equal(st.sync + st.fail, 0);
  assert.equal(st.ready, 1);
}

for (const code of [src, built]) {
  const ext = {COMPLETION_STATUS_KHR: 0x91B1};
  for (const e of [null, {}, 'throw', ext]) run(code, e, '');
  run(code, ext, '?r=1&nopk');
  run(code, ext, '?offscreen');
}
console.log('PF116 源码、压缩副本、预设一致，12 组模拟调用通过');

// 测量页不能为了取样额外调用 n()，也不应把上个分段第一次跳画重复算到下个分段。
function observe(pk) {
  let visibility, posted;
  const queue = [], state = {hid: 0, sync: 0, n() { throw Error('误调用 n()'); }};
  const ctx = {console: {log() {}}, URLSearchParams,
    location: {search: pk ? '?r=1' : '?nopk&g=0'},
    document: {hidden: false, addEventListener(_, fn) { visibility = fn; }},
    requestAnimationFrame: fn => queue.push(fn),
    __pfRoutePost(r) { posted = r.pf116; }};
  if (pk) ctx.__pkGL = state;
  ctx.window = ctx;
  vm.createContext(ctx);
  vm.runInContext(read('pf116_observe.js'), ctx);
  vm.runInContext('const GODOT_CONFIG = {args: ["--e01-on", "--"]};', ctx);
  ctx.console.log('[E-01] --e01-on: skip default specialization pre-compile (web)');
  queue.shift()(100);
  state.hid += 12;
  state.sync++;
  queue.shift()(120);
  ctx.__pfRoutePost({});
  assert.equal(posted.e01, true);
  assert.equal(posted.nopk, !pk);
  assert.equal(posted.background, false);
  assert.equal(posted.maxGap, pk ? 20 : 0);
  assert.equal(posted.firstHide?.hidden, pk ? 12 : undefined);
  assert.equal(posted.firstSync?.sync, pk ? 1 : undefined);
  assert.equal(posted.config[0], '--e01-on');
  ctx.document.hidden = true;
  visibility();
  ctx.document.hidden = false;
  queue.shift()(140);
  ctx.__pfRoutePost({});
  assert.equal(posted.background, true);
  assert.equal(posted.firstHide, null);
  assert.equal(posted.firstSync, null);
  assert.equal(posted.maxGap, 0);
}
observe(true);
observe(false);
console.log('PF116 两组测量页开关、分段、后台检测通过');
