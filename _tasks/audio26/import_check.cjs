// Check Godot cache source hashes, including edits that preserve the original UID.
const {fs,scratch,root,projectFile}=require('./inventory.cjs')
const changes=JSON.parse(fs.readFileSync(scratch+'pass2/detail.json'))
const md5=f=>require('node:crypto').createHash('md5').update(fs.readFileSync(f)).digest('hex')
const stale=[]
for(let p of changes){
 const meta=fs.readFileSync(projectFile(p)+'.import','utf8')
 const dest=root+meta.match(/path="res:\/\/([^"]+)"/)[1]
 const check=dest.replace(/\.[^.]+$/,'.md5')
 if(!fs.existsSync(dest)||!fs.existsSync(check)||!fs.readFileSync(check,'utf8').includes('source_md5="'+md5(projectFile(p))+'"'))stale.push(p)
}
console.log('Imported '+(changes.length-stale.length)+'/'+changes.length,stale.slice(0,3))
if(stale.length)process.exitCode=1
