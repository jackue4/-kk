// 仅附加到测量页，不改正式脚本和统一路线。把引擎实参、启用日志与补丁开关分别取证。
(() => {
  'use strict';
  const send = window.__pfRoutePost;
  const log = console.log;
  let e01 = false, background = document.hidden;
  console.log = function (...args) {
    if (String(args[0]).includes('[E-01] --e01-on')) e01 = true;
    return log.apply(this, args);
  };
  document.addEventListener('visibilitychange', () => { if (document.hidden) background = true; });
  // 以动画帧相邻时刻记录首次跳画或强制等待附近的间隔。它包含浏览器调度，不直接当作某个技能的耗时。
  let last = 0, hid = 0, sync = 0, firstHide = null, firstSync = null, maxGap = 0;
  function sample(now) {
    const pk = window.__pkGL;
    const gap = last ? Math.round((now - last) * 10) / 10 : null;
    if (pk && (pk.hid > hid || pk.sync > sync)) {
      const event = {at_ms: Math.round(now), gap_ms: gap, hidden: pk.hid - hid, sync: pk.sync - sync};
      if (!firstHide && event.hidden) firstHide = event;
      if (!firstSync && event.sync) firstSync = event;
      maxGap = Math.max(maxGap, gap || 0);
      hid = pk.hid;
      sync = pk.sync;
    }
    last = now;
    requestAnimationFrame(sample);
  }
  requestAnimationFrame(sample);
  window.__pfRoutePost = function (r) {
    // 只读 s() 快照，不能调用 n()，以免探针干扰黑场连续三帧清零的计数。
    const config = typeof GODOT_CONFIG !== 'undefined' && GODOT_CONFIG.args;
    r.pf116 = {config: config ? Array.from(config) : null, e01, background,
      nopk: new URLSearchParams(location.search).has('nopk'), firstHide, firstSync, maxGap};
    send(r);
    firstHide = firstSync = null;
    maxGap = 0;
  };
})();
