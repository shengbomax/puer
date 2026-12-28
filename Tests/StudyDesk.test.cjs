'use strict'
const test=require('node:test')
const assert=require('node:assert/strict')
const core=require('../Resources/ResearchCore.js')
const desk=require('../Resources/ResearchDesk.js')
const word=require('../Resources/ResearchWord.js')
const privacy=require('../Resources/ResearchPrivacy.js')
const fs=require('node:fs')
const path=require('node:path')
function setup(){
  let saved=''
  const {handle}=desk.create(core,r=>{
    if(r.action==='uuid')return '12345678-abcd-4567-8865-123456789012'
    if(r.action==='put')saved=r.body
    if(r.action==='get')return saved
    if(r.action==='all')return []
  },word)
  return {handle,desktop:(action,data)=>handle('desktop',{action,data})}
}
test('The local-only check neither sends to the studio nor saves inputs',()=>{
  const {handle}=setup(),original=handle('json')
  const email='sample@example.org'
  const report=privacy.scan({email,paste:email,consent:true},JSON.parse(original))
  assert.equal(report.results[0].count,1)
  assert.equal(handle('json'),original)
  assert.doesNotMatch(JSON.stringify(report),/sample@example/)
  for(const op of ['privacy','scholarResults','scholarPlan','scholarAdd','scholarLink'])
    assert.throws(()=>handle('desktop',{action:op,data:{}}))
})
test('Crossref survives save/reopen, rejected URLs cannot become observations and project change invalidates results',()=>{
  const {desktop,handle}=setup()
  const id=desktop('save',{name:'测试项目',objective:'只保存选定文献'})
  const plan=handle('scholarPlan',{query:'公开出版'})
  const responses=[{engine:'alex',error:'匿名访问受限'},{engine:'crossref',body:{message:{items:[
    {title:['测试文献'],DOI:'10.1122/234567891011'},
    {title:['无效'],DOI:'10.1122/../private'}]}}}]
  const {token,papers}=handle('scholarResults',{token:'offline',plan,responses})
  const key={token,index:0}
  assert.equal(papers.length,1)
  assert.equal(handle('scholarLink',key),'https://doi.org/10.1122/234567891011')
  handle('scholarAdd',key)
  desktop('new',{discard:true})
  assert.throws(()=>handle('scholarAdd',key))
  desktop('open',{id})
  const project=JSON.parse(handle('json'))
  assert.equal(project.sources[0].observations[0].engine,'crossref')
  assert.equal(project.rounds[0].attempts.find(r=>r.engine==='alex').status,'匿名访问受限')
  assert.equal(project.quotes.length,0)
  assert.equal(project.claims.length,0)
  assert.ok(!core.isSafeLink('https://example.org/10.1122/234567891011','doi'))
})
test('All workspace resources ship in the Mac and Windows resource sets',()=>{
  const root=path.join(__dirname,'..')
  const html=fs.readFileSync(path.join(root,'Resources','Research.html'),'utf8')
  const project=fs.readFileSync(path.join(root,'雾灯查.xcodeproj','project.pbxproj'),'utf8')
  assert.match(html,/connect-src 'none'/)
  for(const [,filename] of html.matchAll(/(?:src|href)="(Research[^"]+)"/g)){
    assert.match(filename,/^Research\w*\.(?:js|css)$/)
    assert.ok(fs.existsSync(path.join(root,'Resources',filename)))
    assert.ok(project.includes('>'+filename+'<'))
  }
})
