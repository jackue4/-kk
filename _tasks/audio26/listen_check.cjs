// Offline check of the packaged player. Run its inline script in a minimal DOM.
const {fs,stage,scratch,root,projectFile}=require('./inventory.cjs')
const vm=require('node:vm'),assert=require('node:assert/strict')
const html=fs.readFileSync(stage+'Listen.html','utf8'),v=JSON.parse(fs.readFileSync(scratch+'verify.json'))
const map=new Map(v.stats.map(r=>[r.p,r.sha]))
const all={},node=()=>({value:'',checked:false,hidden:false,dataset:{},children:[],classList:{toggle(){}},
 append(...a){this.children.push(...a)},add(x){this.append(x)},play(){return Promise.resolve()},
 replaceChildren(x){this.children=x.children}})
for(const [,id] of html.matchAll(/id="([^"]+)"/g))all[id]=node()
const ctx={document:{getElementById:x=>all[x],createDocumentFragment:node,createElement:node},Option:function(a,b){this.value=b}}
vm.runInNewContext(html.split('<script>')[1].split('</script>')[0],ctx)
assert.equal(all.list.children.length,406)
const sha=x=>require('node:crypto').createHash('sha256').update(x).digest('hex')
for(const b of all.list.children){
 const p=b.dataset.file
 assert.equal(sha(fs.readFileSync(stage+p)),map.get(p))
 assert.equal(sha(fs.readFileSync(projectFile(p))),map.get(p))
 b.onclick();assert.equal(all.player.src,p)
}
all.only.checked=true;all.only.onchange()
assert.equal(all.list.children.length,90)
for(const b of all.list.children){
 b.onclick();assert(!all.ab.hidden);all.prev.onclick()
 const p=b.dataset.file
 assert.deepEqual(Buffer.from(all.player.src.split(',')[1],'base64'),fs.readFileSync(scratch+'pass2/before/'+p))
 all.next.onclick();assert.equal(all.player.src,p)
}
all.query.value='loot_legend';all.query.oninput();assert.equal(all.list.children.length,1)
all.repeat.checked=true;all.repeat.onchange({target:all.repeat});assert(all.player.loop)
all.mix.onclick();assert(all.ab.hidden);assert.equal(all.player.src,'Academy-Mix.mp3')
console.log('Player: 406 references match installed data, 90 A/B pairs verified, search/repeat/mix OK')
