// 复用开发侧车。只有 GodotTransport 连接房间，手机只能调用项目已有的调试命令。
const path = require('node:path');
const {createRequire} = require('node:module');
module.exports = function createHost(server,port) {
  const pkg=path.join(server,'package.json');
  const ts=createRequire(pkg)('tsx/cjs/api').require;
  const {GodotTransport}=ts('./src/client/godot_transport.ts',pkg);
  const {joinOptions}=ts('./src/shared/identity.ts',pkg);
  const {packSidecarPacket,dispatchSidecarCommand}=ts('./src/client/sidecar.ts',pkg);
  const sessions=new Map();
  const address='http://127.0.0.1:'+port;
  const stamp=()=>new Date().toLocaleTimeString('zh-CN',{hour12:false});
  return function handle(req,res,target) {
    const key=target.searchParams.get('id');
    const end=code=>{res.writeHead(code);res.end();};
    if (!/^[0-9a-f]{32}$/.test(key || '')) return end(400);
    if (req.method==='GET' && target.pathname==='/ios/events') {
      const user=target.searchParams.has('probe')?'ioscheck':'iphone';
      if (sessions.has(key) || [...sessions.values()].some(s=>s.user===user)) return end(409);
      const tr=new GodotTransport({endpoint:address,join:{...joinOptions(),debugPlayer:user}});
      const current={tr,user};
      sessions.set(key,current);
      res.on('close',()=>{
        sessions.delete(key);
        tr.leave();
        console.log(stamp(),user,'已退出试玩');
      });
      res.writeHead(200,{'Content-Type':'text/event-stream; charset=utf-8','Cache-Control':'no-cache, no-transform'});
      res.socket.setNoDelay(true);
      res.write(': connected\n\n');
      let notified=false;
      tr.start((kind,header,positions)=>{
        if (res.destroyed || res.writableEnded) return;
        if (res.writableLength>1024*1024) return res.destroy();
        if (kind==='state') console.log(stamp(),user,'状态',JSON.parse(header).state);
        if (!notified && (kind==='frame'||kind==='peers')) {
          notified=true;
          console.log(stamp(),user,'已收到房间同步');
        }
        const bytes=packSidecarPacket(kind,header,positions);
        res.write('data: '+Buffer.from(bytes).toString('base64')+'\n\n');
      });
      return;
    }
    const current=sessions.get(key);
    if (req.method!=='POST' || !current || target.pathname!=='/ios/input') return end(404);
    const size=Number(req.headers['content-length']);
    if (!Number.isInteger(size) || size<2 || size>65536) return end(400);
    const parts=[];
    req.on('data',item=>parts.push(item));
    req.on('end',()=>{
      if(sessions.get(key)!==current) return end(410);
      let batch;
      try { batch=JSON.parse(Buffer.concat(parts).toString('utf8')); } catch {return end(400);}
      if (!Array.isArray(batch) || batch.length>40) return end(400);
      for(const line of batch) {
        if (typeof line!=='string') return end(400);
        try { dispatchSidecarCommand(line,current.tr); } catch {return end(400);}
      }
      end(204);
    });
  };
};
