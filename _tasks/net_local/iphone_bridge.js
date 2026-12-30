// 仅供 iPhone 本机试玩。调试侧车保留原 SDK 的入房、输入校验、同步和离房。
(() => {
  const decode=new TextDecoder();
  let stream=null, receive=null, busy=false, pending=[], url='', generation=0;
  function leave() {
    generation++;
    if(stream) stream.close();
    stream=receive=null;
    pending=[]; busy=false;
  }
  function lost() {
    const notify=receive;
    leave();
    if(notify) notify('state',JSON.stringify({state:'closed'}),new Uint8Array());
  }
  async function flush() {
    if (busy || !stream || !pending.length) return;
    busy=true;
    const current=generation, batch=[];
    let length=0;
    while (pending.length && batch.length<24 && length<10500) {
      const msg=JSON.stringify(pending.shift());
      length+=msg.length;
      batch.push(msg);
    }
    try {
      const res=await fetch('/ios/input'+url,{method:'POST',body:JSON.stringify(batch),cache:'no-store'});
      if (!res.ok) throw Error('input');
    } catch {
      if(current===generation) lost();
    } finally {
      if(current===generation){busy=false;flush();}
    }
  }
  function push(op,data={}) {
    if(!stream || stream.readyState!==1 || pending.length>=40) return false;
    if(op==='motion' && pending.length && pending[pending.length-1].op==='motion') pending.pop();
    pending.push({op,...data});
    Promise.resolve().then(flush);
    return true;
  }
  function start(cb) {
    if(stream || typeof cb!=='function') return false;
    receive=cb;
    const id=Array.from(crypto.getRandomValues(new Uint8Array(16)),b=>b.toString(16).padStart(2,'0')).join('');
    url='?id='+id+(new URLSearchParams(location.search).has('probe')?'&probe=1':'');
    const events=stream=new EventSource('/ios/events'+url);
    events.onmessage=ev=>{
      if(events!==stream) return;
      const raw=atob(ev.data), bytes=new Uint8Array(raw.length);
      for(let i=0;i<raw.length;i++) bytes[i]=raw.charCodeAt(i);
      const end=4+new DataView(bytes.buffer).getUint32(0,true);
      const {kind,header}=JSON.parse(decode.decode(bytes.subarray(4,end)));
      receive(kind,JSON.stringify(header),bytes.slice(end));
      if(kind==='state' && header.state==='ready') window.iosStep('online');
    };
    events.onerror=()=>{if(events===stream) lost();};
    return true;
  }
  window.XiuxianTransport={
    start,leave,
    applied:round=>push('applied',{round}),
    resync:cityVersion=>push('resync',{cityVersion}),
    switchScene:(mapId,mapVersion)=>push('scene',{mapId,mapVersion}),
    accountAction:text=>push('account',{intent:JSON.parse(text)}),
    stageMotion:(round,sample,x,y,z,mode)=>push('motion',{round,sample,x,y,z,mode}),
    stageCombat:(round,sample,text)=>push('combat',{round,sample,intent:JSON.parse(text)}),
    bag:(round,act,index,rev)=>push('bag',{round,act,index,rev}),
    pick:(round,dropId)=>push('pick',{round,dropId}),
    relay:(round,body)=>push('relay',{round,body}),
    claim:(round,body)=>push('claim',{round,body})
  };
  addEventListener('pagehide',leave);
  document.addEventListener('visibilitychange',()=>{if(!document.hidden && stream) push('resync');});
})();
