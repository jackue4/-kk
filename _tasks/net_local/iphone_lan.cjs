// 仅供局域网 iPhone 测试。复用已导出的模拟包和原有试玩服，不改包、不依赖安卓调试桥。
const fs = require('node:fs');
const path = require('node:path');
const https = require('node:https');
const net = require('node:net');
const { spawn } = require('node:child_process');
const root = path.resolve(__dirname, '../../..');
const server = path.join(root, '服务端/xiuxian-server');
const local = path.join(root, 'artifacts/iphone-lan');
const read = name => fs.readFileSync(path.join(local, name));
const { host, token, url } = JSON.parse(read('access.json'));
const origin = 'https://' + host + ':8181';
if (url !== origin + '/?k=' + token || !/^[\w-]{24}$/.test(token)) throw Error('请重新生成二维码');
const base = path.join(root, 'artifacts/web-pf58/site_sim');
const pack = process.argv[2] || fs.readdirSync(base).filter(x => /^bs-r\d+$/.test(x))
  .sort((a,b) => Number(b.slice(4)) - Number(a.slice(4)))[0];
if (!/^bs-r\d+$/.test(pack)) throw Error('未找到手机模拟包');
const site = fs.realpathSync(path.join(base, pack));
const stamp = () => new Date().toLocaleTimeString('zh-CN', {hour12:false});
const boot=fs.readFileSync(path.join(__dirname,'iphone_bridge.js'));
const title = '超能学院';
const meta = [
  '<meta name="apple-mobile-web-app-capable" content="yes">',
  '<meta name="mobile-web-app-capable" content="yes">',
  '<meta name="apple-mobile-web-app-title" content="' + title + '">',
  '<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">',
  '<meta name="theme-color" content="#2460ff">',
  '<link rel="manifest" href="/app.webmanifest?k=' + token + '">'
].join('\n');
const manifest = JSON.stringify({name:title,short_name:title,display:'standalone',scope:'/',
  orientation:'landscape',start_url:url,id:'/academy-test',background_color:'#080b17',theme_color:'#2460ff',
  icons:[{src:'/index.apple-touch-icon.png',sizes:'180x180',type:'image/png'}]});
const html = fs.readFileSync(path.join(site, 'index.html'), 'utf8')
  .replace('</head>', meta + '\n</head>')
  .replace(/(const GODOT_CONFIG = \{"args":)\[[^\]]*\]/, '$1["--e01-on","--"]')
  .replace('<script src="index.js"></script>', '<script src="/ios_boot.js"></script>$&');
if (!html.includes('["--e01-on","--"]') || !html.includes('src="/ios_boot.js"') ||
    !html.includes('app.webmanifest')) throw Error('测试包的启动页不匹配');
// 只在本次测试入口用现有的静图回退路径。避免开场和引擎同时持有两套 WebGL 资源。
// 仅记录预先约定的加载阶段，不采集页面内容、手势或用户输入。
const report = [
  '<script>(()=>{const seen=new Set();',
  'window.iosStep=(s)=>{if(seen.has(s))return;seen.add(s);',
  'fetch("/stage/"+s,{method:"POST",keepalive:true}).catch(()=>{});};',
  'iosStep(navigator.standalone?"home":"web");',
  'addEventListener("webglcontextlost",()=>iosStep("gpu-lost"),true);',
  'addEventListener("error",()=>iosStep("error"));',
  'addEventListener("unhandledrejection",()=>iosStep("rejection"));',
  '})();</script>'
].join('');
const lite = html
  .replace('["--e01-on","--"]','["--e01-on","--","--low-mem","--dpr-cap=1","--pf182-no-prelink"]')
  .replace('<script src="/ios_boot.js">',report+'<script src="/ios_boot.js">')
  .replace('paint(true);','poster();return;')
  .replace('Promise.all([engine.init(exe), engine.preloadFile(pack, pack)])',
    'engine.init(exe).then(()=>{iosStep("wasm");return engine.preloadFile(pack,pack)}).then(()=>iosStep("pack"))')
  .replace('return engine.start();','iosStep("start");return engine.start().then(()=>iosStep("engine"));')
  .replace('function finish() {','function finish() {iosStep("ready");')
  .replace('function fail(err, kind) {','function fail(err, kind) {iosStep("fail");')
  .replace('beats = 0; heardGame = true;', 'iosStep("game");beats = 0; heardGame = true;');
const types = {'.js':'text/javascript', '.wasm':'application/wasm', '.json':'application/json',
  '.png':'image/png', '.txt':'text/plain', '.ogv':'video/ogg', '.gz':'application/gzip'};
const files = new Map();
for (const item of fs.readdirSync(site,{recursive:true,withFileTypes:true})) {
  if (!item.isFile()) continue;
  const file = path.join(item.parentPath,item.name);
  const rel = path.relative(site,file).split(path.sep).join('/');
  if (/^(content\/|gnd\/|content_manifest\.json$|index\.(?:[a-z.:-]+\.)?(?:png|wasm|pck|js)$|sim_content_hud\.js$)/.test(rel)
      && fs.realpathSync(file).startsWith(site + path.sep)) files.set('/'+rel,file);
}
for (const file of ['/index.wasm','/index.js','/index.pck','/content_manifest.json','/index.apple-touch-icon.png']) {
  if (!files.has(file)) throw Error('缺少 '+file);
}
const peer = {host:'127.0.0.1',port:39487};
const handleBridge=require('./iphone_host.cjs')(server,peer.port);
const cookie = '__Host-Academy=' + token;
function allowed(req) {
  return req.headers.host === host + ':8181' &&
    (!req.headers.origin || req.headers.origin === origin) &&
    (req.headers.cookie || '').split(/;\s*/).includes(cookie);
}
function answer(res,status,kind,body='') {
  res.writeHead(status,{'Content-Type':kind,'Content-Length':Buffer.byteLength(body)});
  res.end(body);
}
function request(req,res) {
  res.setHeader('Referrer-Policy','no-referrer');
  res.setHeader('Cache-Control','private, no-store');
  res.setHeader('X-Content-Type-Options','nosniff');
  res.setHeader('X-Frame-Options','DENY');
  const deny = () => answer(res,404,'text/plain');
  if (req.headers.host !== host+':8181' || !req.url.startsWith('/') || req.url.startsWith('//')) return deny();
  const target = new URL(req.url, origin);
  let p;
  try { p=decodeURIComponent(target.pathname); } catch { return deny(); }
  const isPhone = /iPhone|iPad/.test(req.headers['user-agent'] || '');
  if (req.method==='GET' && (p==='/' || p==='/app.webmanifest') && target.searchParams.get('k')===token) {
    if (p==='/app.webmanifest') return answer(res,200,'application/manifest+json',manifest);
    res.setHeader('Set-Cookie',cookie + '; Path=/; Secure; HttpOnly; SameSite=Strict');
    console.log(stamp(),isPhone?'iPhone / iPad':'浏览器','已打开入口',pack);
    return answer(res,200,'text/html; charset=utf-8',lite);
  }
  if (!allowed(req) && p!=='/index.apple-touch-icon.png') return deny();
  if (req.method==='POST' && /^\/stage\/(web|home|wasm|pack|start|engine|game|ready|online|gpu-lost|error|rejection|fail)$/.test(p)) {
    console.log(stamp(),isPhone?'iPhone / iPad':'浏览器',p.slice(7));
    return answer(res,204,'text/plain');
  }
  if(p==='/ios/events'||p==='/ios/input') return handleBridge(req,res,target);
  if (!['GET','HEAD'].includes(req.method)) return deny();
  if (p==='/ios_boot.js') return answer(res,200,'text/javascript',boot);
  const file=files.get(p);
  if (!file || !fs.existsSync(file)) return deny();
  const stat = fs.statSync(file);
  const etag = '"' + pack + '-' + stat.size + '-' + Math.floor(stat.mtimeMs) + '"';
  res.setHeader('Cache-Control','private, no-cache');
  res.setHeader('ETag',etag);
  if (req.headers['if-none-match']===etag) {res.writeHead(304);res.end();return;}
  const mime=types[path.extname(file)] || 'application/octet-stream';
  let start=0,end=stat.size-1;
  const range = /^bytes=(\d+)-(\d*)$/.exec(req.headers.range || '');
  if (range) {
    start=Number(range[1]); if(range[2]) end=Math.min(end,Number(range[2]));
    if(start>end) return answer(res,416,'text/plain');
    res.setHeader('Content-Range','bytes '+ start+'-'+end+'/'+stat.size);
  }
  res.writeHead(range?206:200,{'Content-Type':mime,'Content-Length':end-start+1,'Accept-Ranges':'bytes'});
  if(req.method==='HEAD' || !stat.size) { res.end(); return; }
  if (p==='/index.pck' || p==='/content_manifest.json' || p.endsWith('map_shibuya.pck')) {
    res.once('finish',()=>console.log(stamp(),isPhone?'iPhone / iPad':'浏览器','已发送',path.basename(file)));
  }
  const stream=fs.createReadStream(file,{start,end});
  stream.on('error',()=>res.destroy());
  res.on('close',()=>stream.destroy());
  stream.pipe(res);
}
const app=https.createServer({key:read('server.key'),cert:read('chain.pem')},request);
let room;
function stop(){
  if(room?.exitCode===null) room.kill();
  app.close();
}
process.on('exit',stop);
for(const signal of ['SIGTERM','SIGINT']) process.on(signal,()=>process.exit(0));
const check=net.createServer();
check.on('error',()=>{console.error('试玩端口已占用，保留原进程。');process.exit(1);});
check.listen(peer.port,peer.host,()=>check.close(()=>{
  const fd=fs.openSync(path.join(local,'room.log'),'a');
  room=spawn(process.execPath,['--import','tsx',path.join(__dirname,'play_server.mjs'),
    '--port='+peer.port,'--store=iphone-lan'],{cwd:server,windowsHide:true,stdio:['ignore',fd,fd]});
  fs.closeSync(fd);
  room.once('exit',()=>process.exit(1));
  fs.writeFileSync(path.join(local,'process.json'), JSON.stringify({pid:process.pid,room:room.pid,pack}));
  const deadline=Date.now()+120000;
  function ready(){
    const probe=net.connect(peer,()=>{
      probe.destroy();
      app.listen(8181,host,()=>console.log(stamp(),pack,origin,'已就绪，扫描 iPhone.png 试玩'));
    });
    probe.on('error',()=>{ if(Date.now()>deadline) process.exit(1); else setTimeout(ready,400); });
  }
  ready();
}));
