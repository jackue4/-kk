// 只在本机诊断页工作。原路线已收集帧时、显存和进程数据，这里不把它们重复加到堆上。
(function () {
  "use strict";
  if (location.hostname !== "127.0.0.1" || location.pathname !== "/route_probe.html") return;
  var now = function () { return performance.now(); };
  var bytes = function (x) { return typeof x === "number" && isFinite(x) && x >= 0 ? x : null; };
  var store = null, pending = false, cursor = 0, full = false, reads = [], idb = false;
  var peak = {}, samples = 0, since = 0, raf = [], last = null, maxGap = 0, lastSample = 0;

  // 只在明确要求定位长帧时保留时间线。统一用页面单调时钟，原点供同机房间日志对齐。
  // 长任务可能在下一个阶段才回调，按原始开始时间关联。既不带调用栈、脚本地址，也不包装高频 GL 接口。
  var timed = /[?&]pf66timing=1(?:&|$)/.test(location.search);
  var watchers = [], timeline = null;
  function resetTiming() {
    timeline = {origin_ms:bytes(performance.timeOrigin), raf:[], sampling:[], longtask:null, longFrame:null, overflow:false};
    watchers.forEach(function (w) { timeline[w.key] = []; });
  }
  function keep(key, item) {
    // 只截断附加诊断，避免正文过大导致原有分段结果无法发回。
    if (timeline[key].length < 64) timeline[key].push(item);
    else timeline.overflow = true;
  }
  function watch(type, key) {
    try {
      if (PerformanceObserver.supportedEntryTypes.indexOf(type) < 0) return;
      function add(list) {
        list.forEach(function (e) {
          if (e.duration < 50) return;
          var item = [e.startTime, e.duration];
          if (key === "longFrame") item.push(bytes(e.blockingDuration), bytes(e.renderStart), bytes(e.styleAndLayoutStart));
          keep(key, item);
        });
      }
      var observer = new PerformanceObserver(function (list) { add(list.getEntries()); });
      observer.observe({type:type});
      watchers.push({key:key, drain:function () { if (observer.takeRecords) add(observer.takeRecords()); }});
    } catch (_) {} // 不支持的浏览器保留空值，不能解释为没有长任务。
  }
  if (timed) {
    watch("longtask", "longtask");
    watch("long-animation-frame", "longFrame");
    resetTiming();
  }

  // 不自行开库、不扫描键或读取值。仅旁听游戏本来就会做的 get，完成时间不含后续验签和挂载。
  try {
    var proto = IDBObjectStore.prototype, get = proto.get;
    var observe = function (key) {
      var start = now(), req = get.apply(this, arguments);
      try {
        if (this.name === "files" && this.transaction.db.name === "xiuxian-content-v1" && typeof key === "string") {
          var note = function (e) {
            reads.push({key:key, start:start, end:now(), ok:e.type === "success"});
          };
          req.addEventListener("success", note);
          req.addEventListener("error", note);
        }
      } catch (_) { idb = false; }
      return req;
    };
    if (typeof get === "function") {
      proto.get = observe;
      idb = proto.get === observe;
    }
  } catch (_) {}
  function estimate() {
    if (pending || !navigator.storage || !navigator.storage.estimate) return;
    pending = true;
    navigator.storage.estimate().then(function (s) {
      store = {at:now(), usage:bytes(s.usage), quota:bytes(s.quota),
        indexedDB:s.usageDetails ? bytes(s.usageDetails.indexedDB) : null};
      pending = false;
    }, function () { pending = false; store = null; });
  }

  // 峰值为分段离散采样下界。主线程卡住时计时器也会停，记录最大空档便于回查漏采。
  function sample() {
    var t = now(), fs = null, js = null, wasm = null;
    try { fs = window.__pf66sizes() || null; } catch (_) {}
    try { js = bytes(performance.memory.usedJSHeapSize); } catch (_) {}
    try { wasm = bytes(window.__pf66wasm()); } catch (_) {}
    var snap = {js:js, wasm:wasm, fs:fs ? fs.main + fs.data + fs.pck : null};
    Object.keys(snap).forEach(function (k) {
      if (snap[k] !== null) peak[k] = Math.max(peak[k] || 0, snap[k]);
    });
    maxGap = Math.max(maxGap, t - lastSample);
    lastSample = t;
    samples++;
    snap.files = fs;
    // 采样间隔还包括页面自身的阻塞，另计统计目录和取堆信息的同步耗时。
    if (timed) keep("sampling", [t, now() - t]);
    return snap;
  }
  setInterval(sample, 500);
  try { estimate(); setInterval(estimate, 2000); } catch (_) {}

  // 只计算与真实内容请求重叠的浏览器回调间隔。同一个间隔即使遇到并发请求，也只记一次。
  function frame(t) {
    if (last !== null) raf.push([last, t]);
    // 返厅一般没有下载，单列整段的回调长间隔，不能依赖下载交集来定位。
    if (timed && last !== null && t - last >= 50) keep("raf", [last, t - last]);
    last = t;
    requestAnimationFrame(frame);
  }
  requestAnimationFrame(frame);
  function gaps(rows) {
    var spans = rows.filter(function (v) { return v.path.indexOf("/content/") === 0 && v.end > v.start; });
    if (!spans.length) return null;
    var values = [];
    raf.forEach(function (pair) {
      if (spans.some(function (r) { return pair[1] > r.start && pair[0] < r.end; })) values.push(pair[1] - pair[0]);
    });
    values.sort(function (a, b) { return a - b; });
    var n = values.length;
    return n ? {n:n, p95:values[Math.floor((n - 1) * 0.95)], max:values[n - 1]} : null;
  }
  try {
    performance.setResourceTimingBufferSize(4096);
    performance.addEventListener("resourcetimingbufferfull", function () { full = true; });
  } catch (_) {}
  function transfers() {
    var all = performance.getEntriesByType("resource"), rows = [];
    if (cursor > all.length) full = true;
    // 异步请求按开始时刻排序，后完成的早发请求可插在游标之前，所以以已见条目身份去重。
    all.forEach(function (e) {
      if (seen.has(e)) return;
      seen.add(e);
      var url = new URL(e.name);
      if (url.origin !== location.origin || !/^\/(?:index\.(?:pck|wasm)|content_manifest\.json|content\/.*)$/.test(url.pathname)) return;
      rows.push({path:decodeURIComponent(url.pathname), start:e.startTime, end:e.responseEnd,
        body:bytes(e.encodedBodySize), transfer:bytes(e.transferSize)});
    });
    cursor = all.length;
    return rows;
  }
  var seen = new WeakSet(), post = window.__pfRoutePost;
  window.__pfRoutePost = function (r) {
    // 不往原页面常驻的 __pfRoute.segs 里塞明细，避免探针本身造成逐轮上升。
    var copy = Object.assign({}, r);
    try {
      var current = sample(), rows = transfers();
      copy.pf66 = {since:since, at:lastSample, current:current, peak:peak, samples:samples,
        max_gap_ms:maxGap, storage:store, reads:idb ? reads : null, resources:rows,
        incomplete:full, download_raf:gaps(rows)};
      if (timed) {
        // 先取尚未回调的记录，再转移这一段的引用。和原路线一样不在页面累计所有阶段。
        watchers.forEach(function (w) { w.drain(); });
        copy.pf66.timing = timeline;
      }
    } catch (_) { copy.pf66 = null; }
    if (timed) resetTiming();
    since = lastSample;
    peak = {}; samples = 0; maxGap = 0; reads = []; raf = [];
    return post(copy);
  };
})();
