// Install only the verified inventory. Never overwrite independent edits or .import metadata.
const {fs,root,stage,scratch,projectFile}=require('./inventory.cjs')
const report=JSON.parse(fs.readFileSync(scratch+'verify.json','utf8'))
if(report.bad.length||report.distinct!==406||report.stats.length!==406)throw Error('Verification incomplete')
const digest=p=>require('node:crypto').createHash('sha256').update(fs.readFileSync(p)).digest('hex')
const revert=process.argv.includes('--restore')
const src=revert?scratch+'original/':stage
for(let {p,sha,original} of report.stats){
 if(digest(src+p)!==(revert?original:sha)||digest(scratch+'original/'+p)!==original)throw Error('Unverified source: '+p)
 if(![sha,original].includes(digest(projectFile(p))))throw Error('Concurrent edit: '+p)
}
let copied=0
for(let {p,sha,original} of report.stats){
 let now=digest(projectFile(p)),goal=revert?original:sha
 if(now===goal)continue
 if(now!==(revert?sha:original))throw Error('Concurrent edit: '+p)
 fs.copyFileSync(src+p,projectFile(p))
 if(digest(projectFile(p))!==goal)throw Error(p)
 copied++
}
console.log('Verified 406, copied',copied)

