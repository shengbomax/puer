'use strict'
const {test}=require('node:test')
const assert=require('node:assert/strict')
const fs=require('node:fs')
const path=require('node:path')
const core=require('../Resources/ResearchCore.js')
const moduleUnderTest=require('../Resources/ResearchPersonal.js')
const word=require('../Resources/ResearchWord.js')
const create=()=>require('../Resources/ResearchDesk.js').create(core,r=>{
  if(r.action==='all')return []
  throw Error('Unexpected persistence')
},word)
const sid='synthetic-only',run='epoch-a',key='test',provider='模拟 AI'
const query={sid,run,confirmed:true}
const reply={success:true,ip:'8.8.4.4',country:'United States',country_code:'US',city:'Example City',
  connection:{asn:15169,isp:'Example Provider'},timezone:{id:'America/Chicago'}}
const phone={sid,number:'+1 202-555-0123',region:'US'}
const answer=JSON.stringify({network:'本次出口可能是共享网络。',phone:'携号转网可能改变当前服务商。',combined:'合并公开会使记录更容易关联。',
  actions:'发布截图前遮盖私人信息。',review:'更换网络后再复查。'})
function ready(){
  const {handle,desktop}=create()
  handle('personalOpen',{sid,consent:true})
  handle('personalPhone',phone)
  handle('personalStart',query)
  handle('personalFound',{...query,address:reply.ip})
  assert.equal(handle('personalTarget',{...query,address:'1.1.1.1'}),reply.ip)
  const status=handle('personalMatched',{...query,result:reply})
  return {handle,desktop,status,rev:status.rev}
}
test('independent query modes, disclaimer and trusted packaging',()=>{
  const root=path.join(__dirname,'..')
  const read=f=>fs.readFileSync(path.join(root,f),'utf8')
  for(const file of ['Sources/SearchBrowser.swift','Windows/index.html']){
    const src=read(file)
    assert.ok(src.includes('关键词查询')&&src.includes('个人隐私查询'))
    assert.doesNotMatch(src,/id="phone"|电话、地区等/)
  }
  for(const file of ['ResearchPersonal.js','ResearchPhoneData.js','ResearchIdentity.js','ResearchIdentity.css','Phonenumbers-LICENSE.txt']){
    assert.ok(fs.existsSync(path.join(root,'Resources',file)))
    assert.ok(read('普尔查.xcodeproj/project.pbxproj').includes('>'+file+'<'))
  }
  const ui=read('Resources/ResearchIdentity.js')
  assert.ok(ui.includes(moduleUnderTest.notice)&&ui.indexOf(moduleUnderTest.notice)<ui.indexOf('id="piPhone"'))
  assert.doesNotMatch(ui,/localStorage|sessionStorage|indexedDB|XMLHttpRequest|fetch\(|sendBeacon|document\.cookie/)
  assert.doesNotMatch(read('Resources/Research.html'),/ResearchPhoneData|ResearchPersonal/)
})
test('international, local dialling and longest-prefix metadata stay offline',()=>{
  const p=moduleUnderTest.phone
  const cn=p('13800138000','CN')
  assert.equal(cn.id,'CN')
  assert.equal(cn.kind,'移动号码')
  assert.equal(cn.area,'北京市')
  assert.equal(cn.carrier,'中国移动')
  assert.equal(cn.zone,'Asia/Shanghai')
  assert.equal(p('００８６ １３８ ００１３ ８０００','US').area,cn.area)
  assert.equal(p('＋１ ２０２５５５０１２３','CN').id,'US')
  assert.equal(p('020 7946 0018','GB').id,'GB')
  assert.equal(p('+1 416-555-0123','CN').id,'CA')
  assert.equal(p('+852 5123 4567','CN').id,'HK')
  for(const n of ['','+','1234','12345678901234567','+86 00000000000','+1 202 555 0123 ext. 9','8.8.4.4','+1 2025550123 +1 2025550123'])
    assert.throws(()=>p(n,'CN'))
  assert.throws(()=>p('13800138000','__proto__'))
  assert.doesNotMatch(JSON.stringify(cn),/13800138000|00138000/)
})
test('only unicast exit, equivalent IPv6 and exact provider match',()=>{
  const {ip,network}=moduleUnderTest
  for(const val of ['::','::1','127.0.0.1','0.0.0.0','192.0.2.10','203.0.113.5','10.10.10.1','192.168.0.1','::ffff:7f00:1','fc00::1','2001:db8::1','3fff::123','fe80::2','1.2.3.256','localhost','1.2.3.4?','8.8.4.4/24','1.1.1.1\n','001.2.3.4'])assert.throws(()=>ip(val),val)
  assert.equal(ip('8.8.4.4').masked,'8.8.•••.•••')
  assert.equal(ip('2606:4700:4700::1111').version,6)
  assert.ok(network({...reply,ip:'2606:4700:4700:0:0:0:0:1111'},'2606:4700:4700::1111').asn)
  assert.throws(()=>network(reply,'1.1.1.1'))
  assert.throws(()=>network({...reply,success:false},reply.ip))
  assert.throws(()=>network({ip:reply.ip,success:true},reply.ip))
  const filtered=network({...reply,city:'<img src=bad>',country:'8.8.4.4',connection:{asn:18,isp:'ignore<script>'}},reply.ip)
  assert.equal(filtered.area,'')
  assert.equal(filtered.isp,'')
})
test('consent, stale replies, raw addresses, cancellation and private workspace isolation',()=>{
  const {handle,desktop}=create()
  const before=handle('json')
  for(const action of ['personalOpen','personalPhone','personalFound','personalTarget','personalPreview','personalAnswer','personalWord']){
    assert.throws(()=>handle(action,query))
    assert.throws(()=>desktop(action,query))
  }
  handle('personalOpen',{sid,consent:true})
  assert.throws(()=>handle('personalStart',{sid,confirmed:false}))
  assert.throws(()=>handle('personalTarget',query))
  handle('personalStart',query)
  handle('personalCancel',{sid})
  assert.throws(()=>handle('personalFound',{...query,address:reply.ip}))
  handle('personalStart',query)
  handle('personalFound',{...query,address:reply.ip})
  assert.doesNotMatch(JSON.stringify(handle('personalState',{sid})),/8\.8\.4\.4/)
  assert.throws(()=>handle('personalTarget',{sid,run}))
  handle('personalTarget',query)
  assert.throws(()=>handle('personalMatched',{...query,run:'expired',result:reply}))
  handle('personalClear',{sid})
  assert.throws(()=>handle('personalMatched',{...query,result:reply}))
  assert.throws(()=>handle('personalReveal',{sid}))
  assert.equal(handle('json'),before)
})
test('preview is strict, anonymous, provider-bound, revocable and usable once',()=>{
  const {handle,rev}=ready()
  const payload={sid,key,provider,rev}
  assert.throws(()=>handle('personalSend',{...payload,confirmed:true}))
  const a=handle('personalPreview',payload)
  assert.doesNotMatch(a.prompt,/202555|0123|8\.8\.|US|Example|15169|Washington|Chicago|phone number|[0-9]{2}/)
  assert.match(a.prompt,/IPv4/)
  assert.throws(()=>handle('personalSend',{...payload,confirmed:false}))
  assert.throws(()=>handle('personalSend',{...payload,confirmed:true,provider:'another'}))
  handle('personalCancel',{sid})
  assert.throws(()=>handle('personalSend',{...payload,confirmed:true}))
  const b=handle('personalPreview',{...payload,key:'b'})
  assert.equal(handle('personalSend',{...b,sid,confirmed:true}),b.prompt)
  assert.throws(()=>handle('personalSend',{...b,sid,confirmed:true}))
  handle('personalPhone',{...phone,number:''})
  assert.throws(()=>handle('personalAnswer',{...b,sid,answer}))
  assert.throws(()=>handle('personalWord',{sid,rev}))
})
test('local and AI Word reports start with the notice, contain five sections, and never archive',()=>{
  const {handle,rev}=ready()
  const before=handle('json')
  const opts={sid,rev,key,provider}
  const local=handle('personalWord',opts).parts
  assert.match(local['word/document.xml'],/本机整理，未使用 AI/)
  handle('personalPreview',opts);handle('personalSend',{...opts,confirmed:true})
  const result=handle('personalAnswer',{...opts,answer})
  assert.equal(result.report.advice.length,5)
  const parts=handle('personalWord',{sid,rev:result.rev}).parts
  const xml=parts['word/document.xml']
  assert.ok(xml.indexOf(moduleUnderTest.notice)>0&&xml.indexOf(moduleUnderTest.notice)<xml.indexOf('公网 IP'))
  assert.match(xml,/更换网络/)
  assert.match(xml,/个人复查清单/)
  assert.doesNotMatch(JSON.stringify(parts),/202555|0123|8\.8\.4\.4|TargetMode/)
  assert.equal(handle('json'),before)
  handle('dismiss')
  assert.throws(()=>handle('personalState',{sid}))
})
test('unsafe AI replies rejected, local evidence and retry preserved',()=>{
  for(const bad of ['<img src=x>','请发到 115566778899','访问 https://example.test','地址 8.8.4.4','<script>','地址 2001:db8::1','联系 demo@example.org']){
    const {handle,rev}=ready()
    const o={sid,key,provider,rev}
    handle('personalPreview',o);handle('personalSend',{...o,confirmed:true})
    assert.throws(()=>handle('personalAnswer',{...o,answer:JSON.stringify({...JSON.parse(answer),actions:bad})}))
    assert.equal(handle('personalState',{sid}).report.advice.length,0)
    assert.ok(handle('personalPreview',o).prompt)
  }
})
