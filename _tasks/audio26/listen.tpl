<style>
*{box-sizing:border-box}body{margin:0;background:#0e1423;color:#e9f2fd;font:15px system-ui,"Microsoft Yahei",sans-serif}main,header{max-width:1000px;margin:auto;padding:20px 26px}header{position:sticky;top:0;background:#0e1423f9;border-bottom:1px solid #34415d}h1{font-size:24px;margin:0 0 15px}small{color:#89a4c6;font-size:12px}button,input,select{border:1px solid #364869;font:inherit;color:inherit;background:#1b2740;padding:9px 14px;border-radius:7px;cursor:pointer}input{min-width:130px;flex:1}button:hover,button:focus-visible,.playing{background:#214967;border-color:#64e0db}#mix{background:#8af1de;color:#072739;font-weight:bold}nav,.controls{display:flex;align-items:center;gap:10px;flex-wrap:wrap}audio{width:100%;height:38px;margin:12px 0}#current{flex:1}#list{display:grid;grid-template-columns:repeat(auto-fill,minmax(252px,1fr));gap:10px;margin-top:16px}#list button{display:flex;text-align:left;justify-content:space-between;align-items:center;gap:8px;min-height:72px}#list small{display:block;margin-top:5px;overflow-wrap:anywhere}#list span{min-width:0}#list b{font-weight:500;font-size:12px;white-space:nowrap;color:#89ebdf}#err{color:#ffa5a5}label{white-space:nowrap}label input{min-width:auto}#num{color:#aac2d9}
#compare{font-size:14px;text-decoration:none;color:#aee6ff;border:1px solid #405d7c;padding:9px 14px;border-radius:7px;display:inline-block}#compare:hover{background:#214967}#list .changed{border-left:3px solid #76e4d0}#prev{background:#ffce91;color:#251607;border:0;font-weight:bold}#next{background:#84f0d6;color:#08352d;border:0;font-weight:bold}#ab{margin:10px 0}#ab[hidden]{display:none}#ab small{font-size:13px}.controls button{font-size:14px}#current{font-size:14px;min-width:135px}#player{accent-color:#73eed6}header{z-index:1} @media(max-width:620px){header,main{padding:12px 14px}h1{font-size:21px}#current{flex-basis:100%;order:4}#list{grid-template-columns:1fr}#ab small{display:none}nav input{max-width:100%;width:120px}label{font-size:13px}}
</style><main><h1>超能学院　<span style="color:#89ebdf">声音库　·　02</span></h1><small>406 条游戏音频　/　选中带绿色标记的条目，可反复切换两版试听。视频中每段先播第一版，再播第二版。</small></main>
<header><div class="controls"><button id="mix">▶ 48 秒串烧</button><a id="compare" href="Academy-AB.mp4" target="_blank" rel="noreferrer">▶ 实机对比</a><span id="current">选择音频试听</span><label><input type="checkbox" id="repeat"> 循环</label></div><audio controls id="player" preload="none"></audio><div class="controls" id="ab" hidden><button id="prev">A　第一版</button><button id="next">B　第二版</button><small>点按即可从头播放</small></div><nav><select aria-label="按类别筛选" id="category"><option value="">全部分类</option></select><input id="query" type="search" placeholder="搜索用途、名称或文件路径" aria-label="搜索音频"><label><input id="only" type="checkbox"> 只听本轮更新 <span id="count"></span></label><span id="num"></span></nav><div id="err"></div></header>
<main><div id="list"></div></main>
<script>
const rows=ROWS_JSON,el=id=>document.getElementById(id)
const player=el('player'),cat=el('category'),q=el('query')
const previous=PREV_JSON
el('count').textContent=Object.keys(previous).length
let active='',selected=''
player.volume=.48
for(let c of new Set(rows.map(r=>r[0])))cat.add(new Option(c,c))
function play(p,title,old=false){
 active=p;selected=title
 el('ab').hidden=!previous[p]
 el('current').textContent=(previous[p]?(old?'A  /  ':'B  /  '):'')+title
 el('err').textContent=''
 player.src=old?previous[p]:p
 player.play().catch(e=>{if(e.name!=='AbortError')el('err').textContent='无法播放，请检查素材目录或浏览器格式支持。'})
 for(let b of el('list').children)b.classList.toggle('playing',b.dataset.file===active)
}
function refresh(){
 let f=document.createDocumentFragment(),term=q.value.trim().toLowerCase()
 for(let [c,p,label,secs] of rows){
  if(el('only').checked&&!previous[p])continue
  if(cat.value&&cat.value!==c||!(p+label+c).toLowerCase().includes(term))continue
  let b=document.createElement('button'),s=document.createElement('span'),name=document.createElement('small'),d=document.createElement('b')
  b.classList.toggle('changed',!!previous[p]);b.dataset.file=p;b.classList.toggle('playing',p===active)
  s.textContent=label;name.textContent=p.split('/').pop();s.append(name);d.textContent=secs.toFixed(2)+' s'
  b.append(s,d);b.title=p;b.onclick=()=>play(p,label+' · '+name.textContent);f.append(b)
 }
 el('num').textContent=f.children.length+' 条'
 el('list').replaceChildren(f)
}
el('prev').onclick=()=>play(active,selected,true)
el('next').onclick=()=>play(active,selected)
el('only').onchange=refresh
el('repeat').onchange=e=>player.loop=e.target.checked
el('mix').onclick=()=>play('Academy-Mix.mp3','超能学院 · 试听串烧')
q.oninput=refresh;cat.onchange=refresh;refresh()
</script></html>
