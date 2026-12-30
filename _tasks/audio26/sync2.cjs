// Swap only take-2 files. Check all sources before the first write.
const {fs,root,stage,scratch,projectFile}=require('./inventory.cjs')
const dir=scratch+'pass2/', revert=process.argv.includes('--restore')
const base=JSON.parse(fs.readFileSync(dir+'before.json'))
const latest=JSON.parse(fs.readFileSync(scratch+'verify.json'))
const diff=new Set(JSON.parse(fs.readFileSync(dir+'detail.json')))
const hash=p=>require('node:crypto').createHash('sha256').update(fs.readFileSync(p)).digest('hex')
const old=new Map(base.stats.map(({p,sha})=>[p,sha]))
if([base,latest].some(v=>v.bad.length||v.stats.length!==406||v.distinct!==406))throw Error('Invalid report')
let changes=[]
for(const {p,sha} of latest.stats){
 const a=old.get(p),b=sha
 if(diff.has(p)!==(a!==b)||hash(dir+'before/'+p)!==a||hash(stage+p)!==b)throw Error('Verification stale: '+p)
 const source=(revert?dir+'before/':stage)+p, dest=projectFile(p), goal=revert?a:b
 const now=hash(dest)
 if(now===goal)continue
 if(now!==(revert?b:a))throw Error('Runtime changed: '+p)
 changes.push({dest,source,now,goal})
}
for(let {dest,source,now,goal} of changes){
 if(hash(dest)!==now||hash(source)!==goal)throw Error('Concurrent edit '+dest)
 fs.copyFileSync(source,dest)
 if(hash(dest)!==goal)throw Error('Copy failed '+dest)
}
console.log('Verified 406, changed '+changes.length)
