'use strict'
const {test}=require('node:test')
const assert=require('node:assert/strict')
const path=require('node:path')
const fs=require('node:fs')
const os=require('node:os')
const net=require('../network.cjs')
const c=require('../core.cjs')
const {core,desk,word}=require('../resources.cjs')
const {openDesk,checker,cleanHTML,zipWord,probe}=require('../research.cjs')
const {Connections}=require('../analysis.cjs')
const {Library,importList}=require('../library.cjs')
const sample=require('../../Tests/Fixtures/Regression.json')
const replay=require('../../Tests/Fixtures/Replay.js')
const quality=require('../../Tests/Fixtures/Quality.js')
const exchange=require('./exchange.cjs')
const input=n=>sample.cases[n-1].input
const signal=new AbortController().signal
const entry=(url,engine='bing')=>c.result({url,title:'swiftlang'},engine,'swiftlang',[])
test('Shared R01–R16 including navigation, evidence versions and blocked model invocation',()=>{
  assert.deepEqual(replay(core,sample,word,desk),sample.cases.map(row=>row.id))
})
test('Fixed offline sets for identity, relationships, monitoring, import, supported statements and traps',()=>{
  assert.deepEqual(quality(core,desk,word),{merge:20,distinct:20,relations:10,reordered:10,detected:10,noise:10,failures:10,paused:10,facts:24,traps:12,exchange:10})
})
test('Import requires genuine revision numbers and preserves the previous workspace',()=>{
  const p=core.fresh()
  core.apply(p,'revise',{text:'Independent check',date:'2026-12-31',links:[]})
  const decision={status:'待复核',rev:1,when:'2027-01-01T00:00:00Z'}
  const [claim]=p.claims
  claim.decisions.push(decision)
  const before=JSON.stringify(p)
  for(const invalid of [undefined,null,'invalid id','1',0,-1,2,1.1,true,{},[]]){
    const imported=JSON.parse(before)
    const [{decisions:[record]}]=imported.claims
    if(invalid===undefined)delete record.rev
    else record.rev=invalid
    assert.throws(()=>core.restore(imported,true))
    assert.equal(JSON.stringify(p),before)
  }
  const restored=core.restore(JSON.parse(before),true)
  const [restoredClaim]=restored.claims
  assert.deepEqual(restoredClaim.decisions,[decision])
  assert.equal(JSON.stringify(p),before)
})
test('Report references must identify existing material and revisions',()=>{
  const [sample]=require('../../Tests/Fixtures/MacProjects.json')
  const before=JSON.stringify(sample)
  assert.doesNotThrow(()=>core.restore(JSON.parse(before),true))
  const desk=openDesk(':memory:')
  try{
    desk.handle('record',{rows:[entry('https://example.org/demo')]})
    const old=desk.handle('state')
    for(const change of [
      report=>{report.refs={}},
      report=>{report.materials=null},
      (report,row)=>{row.numbers=[0]},
      (report,row)=>{row.numbers=[report.refs.length+1]},
      (report,row)=>{row.numbers=['1']},
      (report,row)=>{row.rev=0},
      (report,row)=>{row.rev='1'},
      (report,row)=>{row.rev=Number.MAX_SAFE_INTEGER}
    ]){
      const imported=JSON.parse(before)
      const [report]=imported.reports
      const [accepted]=report.accepted
      change(report,accepted)
      assert.throws(()=>core.restore(imported,true))
      assert.throws(()=>desk.handle('loadFile',{text:JSON.stringify(imported)}))
      assert.deepEqual(desk.handle('state'),old)
    }
    assert.equal(JSON.stringify(sample),before)
  }finally{desk.close()}
})
test('Masking treats punctuation literally and checks separated digits',()=>{
  assert.equal(core.mask('test [a]+. test',['[a]+.']),'test 【已遮盖】 test')
  assert.equal(core.mask('unchanged',['.*']),'unchanged')
  assert.equal(core.mask('test 12 34-56',['123456']),'test 【已遮盖】')
})
test('App adapters R01–R09 source keys, legacy marks, trusted work, outgoing fields and references',async()=>{
  const a=input(1),q=c.normalizedQuery({words:[a.word]})
  const rows=c.combine(a.urls.map((url,i)=>entry(url,a.engines[i])),q)
  assert.equal(rows.length,2);assert.equal(rows.flatMap(r=>r.observations).length,3)
  const b=input(2)
  const docs=c.evidence(b.urls.map(u=>entry(u)))
  assert.deepEqual(docs.map(v=>v.url),b.urls)
  const papers=net.parsePage(JSON.stringify(input(3)),'alex','sample',[])
  assert.equal(c.evidence(papers)[0].url,input(3).results[0].id)
  assert.notEqual(c.evidence([entry(input(3).results[0].id,'alex')])[0].url,input(3).results[0].id)
  const library=new Library()
  for(const engine of input(4).engines)library.add([entry(input(4).url,engine)])
  assert.equal(library.items.size,1)
  assert.deepEqual(library.list().rows[0].engines,input(4).engines)
  assert.equal(library.list().rows[0].observations.length,2)
  const old=importList(input(5).csv)[0]
  for(const item of [old,importList(c.toCSV([old]))[0]]){
    assert.equal(item.legacyReview,'我的账号');assert.equal(item.review,'待核对')
    assert.deepEqual(item.legacySources,['必应搜索=Web','360 搜索=Web'])
    assert.deepEqual(item.engines,['bing','so'])
  }
  const data=input(6),echo={...entry(b.urls[0]),title:data.public_title,snippet:data.public_snippet}
  let sent=''
  const cloud=new Connections(async(_provider,prompt)=>{
    if(!sent){sent='test';return 'PUER_OK'}
    sent=prompt;return '摘要 [1]'
  })
  const {id}=await cloud.verify({brand:'deepseek',model:'sample',key:'fixture'},signal)
  await cloud.report(id,[echo,entry(b.urls[1])],data.query,signal)
  assert.doesNotMatch(sent,/合成示例社|演示城|example.org|article=|fixture/)
  assert.equal(echo.title,data.public_title)
  for(const i of [7,8,9])assert.ok(c.citations(input(i).body,1))
})
test('Defaults and seven explicit choices, Google represented only by official browser view',async()=>{
  assert.deepEqual(c.defaultSources,['bing','duck','alex','baidu','so'])
  assert.equal(c.searchSources.length,7)
  assert.equal(c.names.crossref,'Crossref')
  const q=c.normalizedQuery({words:['Swift','SwiftUI','swiftlang'],engines:['google']})
  let requests=0
  const result=await net.search(q,[],{},signal,()=>{},()=>{requests++})
  assert.equal(requests,0);assert.equal(result.rows.length,3);assert.ok(result.rows.every(x=>x.browserOnly))
  assert.deepEqual(c.evidence(result.rows),[])
  assert.deepEqual(result.rows.map(x=>new URL(x.url).hostname),Array(3).fill('www.google.com'))
})
test('Max 4 in flight, one per host, one retry per transient fault, verification stops remaining host requests',async()=>{
  const active=new Set(),attempts={},events=[]
  let peak=0
  const q=c.normalizedQuery({words:['Swift','SwiftUI','swiftlang'],engines:Object.keys(c.names)})
  const pages={bing:'<rss><channel/></rss>',duck:'<p>No results found</p>',so:'未找到相关',baidu:'未找到相关',github:'{"items":[]}',alex:'{"results":[]}'}
  const outcome=await net.search(q,[],{},signal,p=>events.push(p),async u=>{
    const host=u.hostname
    assert.ok(!active.has(host));active.add(host);peak=Math.max(peak,active.size)
    attempts[host]=(attempts[host]||0)+1
    await new Promise(resolve=>setTimeout(resolve,8))
    active.delete(host)
    const engine=Object.keys(q.engines).map(i=>q.engines[i]).find(k=>net.requestFor(k,'Swift',q).hostname===host)
    if(engine==='duck')throw Error('需要验证')
    if(engine==='bing'&&attempts[host]===1)throw Error('连接超时')
    return pages[engine]
  })
  assert.equal(peak,4);assert.equal(attempts['www.bing.com'],4)
  assert.equal(attempts['html.duckduckgo.com'],1)
  assert.equal(events.length,21);assert.equal(outcome.status.length,21)
  assert.equal(outcome.attempts.length,22)
})
test('SQLite persistence, corrupt import isolation, revision lock, and built Word package',()=>{
  const folder=fs.mkdtempSync(path.join(os.tmpdir(),'puer-test-')),db=path.join(folder,'test.sqlite')
  try{
    const a=openDesk(db)
    assert.equal(a.desktop('view').projects.length,0);assert.ok(!fs.existsSync(db))
    a.handle('record',{rows:[entry('https://example.org/demo')]})
    assert.ok(!fs.existsSync(db))
    const id=a.desktop('save',{name:'sample'})
    const report=a.handle('word')
    assert.ok(zipWord(report.parts).length>1000)
    a.desktop('title',{name:'sample edited'})
    assert.throws(()=>a.handle('archive',{revision:report.revision}))
    a.close()
    const b=openDesk(db)
    b.desktop('open',{id})
    assert.equal(b.handle('state').name,'sample edited')
    assert.throws(()=>b.handle('loadFile',{text:'{"format":"puer.research"'}))
    assert.equal(b.handle('state').sources,1)
    b.desktop('recover',{id})
    assert.equal(b.handle('state').name,'sample · 已恢复')
    assert.notEqual(b.handle('state').id,id)
    b.close()
  }finally{fs.rmSync(folder,{recursive:true,force:true})}
})
test('Round trip ten macOS synthetic projects without starting subscriptions or accepting imported material automatically',()=>{
  const windows=exchange(),mac=require('../../Tests/Fixtures/MacProjects.json')
  assert.equal(windows.length,10);assert.equal(mac.length,10)
  const s=openDesk(':memory:')
  for(const [idx,p] of mac.entries()){
    s.handle('loadFile',{text:JSON.stringify(p)})
    s.desktop('importNow',{discard:true,confirmed:true})
    const state=s.desktop('view')
    assert.equal(state.project.quotes[0].exact,windows[idx].quotes[0].exact)
    assert.equal(state.project.reports[0].accepted[0].text,windows[idx].reports[0].accepted[0].text)
    assert.equal(state.summary.confirmed,0)
    assert.deepEqual(s.handle('due'),[])
    assert.throws(()=>s.handle('mask',{ids:[state.project.quotes[0].id],provider:'sample'}))
  }
  s.close()
})
test('Only matching public webpage may supply a quote, stale AI replies and provider changes rejected',()=>{
  const s=openDesk(':memory:'),url='https://example.org/a'
  s.handle('record',{rows:[entry(url)]})
  const guard={public:true,top:true,html:true,opened:url,current:url,capturedNav:7,currentNav:7}
  for(const change of [{top:false},{public:false},{signedIn:true},{loading:true},{html:false},{currentNav:8}]){
    assert.throws(()=>s.handle('capture',{guard:{...guard,...change},url,text:'page'}))
  }
  s.handle('capture',{guard,url,text:'page'})
  assert.throws(()=>s.handle('keep',{guard:{...guard,currentNav:8},start:0,end:4}))
  const q=s.handle('keep',{guard,start:0,end:4})
  const texts=s.handle('mask',{ids:[q],provider:'A'})
  s.handle('ready',{provider:'A',texts})
  assert.throws(()=>s.handle('send',{confirmed:true,provider:'B'}))
  assert.throws(()=>s.handle('send',{confirmed:false,provider:'A'}))
  assert.ok(s.handle('send',{confirmed:true,provider:'A'}).includes('page'))
  assert.throws(()=>s.handle('send',{confirmed:true,provider:'A'}))
  s.desktop('title',{name:'changed'})
  assert.throws(()=>s.handle('answer',{provider:'A',answer:'[]'}))
  s.close()
})
test('Monitoring adapter ignores menus, conditional request, redirection, malformed HTML, failure and cancellation',async()=>{
  for(let n=0;n<20;n++){
    const words=n%2?'发布说明 '+n+' 仍在预览。':'Release '+n+' is in preview.'
    const code=n%4===0?'<code>swift build -c release</code>':''
    const html='<body><nav>Menu noise</nav><main><p>'+words+'</p>'+code+'</main></body>'
    const text=cleanHTML(html)
    assert.ok(text.includes(words)&&!text.includes('Menu noise')&&(!code||text.includes('swift build')))
  }
  const job={endpoint:'https://example.org/notice',type:'web',etag:'v1',modified:'Mon, 01 Jan 2024 00:00:00 GMT'}
  let calls=0
  for(const [http,state] of [[304,'notModified'],[302,'redirect'],[429,'limited'],[403,'verify'],[500,'network']]){
    const r=await probe(job,signal,async(url,options)=>{
      calls++;assert.equal(options.redirect,'manual');assert.equal(options.credentials,'omit')
      assert.equal(options.headers['If-None-Match'],'v1')
      assert.equal(options.headers['If-Modified-Since'],job.modified)
      assert.equal(options.headers.Authorization,undefined)
      return new Response(null,{status:http})
    })
    assert.equal(r.status,state)
  }
  assert.equal(calls,5)
  const session=openDesk(':memory:')
  const rows=[entry(job.endpoint)]
  session.handle('record',{rows})
  session.desktop('save',{name:'watch'})
  const guard={public:true,top:true,html:true,capturedNav:1,currentNav:1,opened:job.endpoint,current:job.endpoint}
  for(const exact of ['One','Two']){
    session.handle('capture',{url:job.endpoint,guard,selection:{exact,start:0,end:exact.length}})
    const quote=session.handle('keep',{guard})
    session.desktop('watch',{quote,source:session.desktop('view').project.sources[0].id,type:'web',consent:true,frequency:'day'})
  }
  let hits=0
  const monitoring=checker(session,async()=>{hits++;return {status:'ok',text:'One Two'}})
  assert.equal((await monitoring.tick()).length,2)
  assert.equal(hits,1)
  await monitoring.tick()
  for(const w of session.desktop('view').project.subscriptions){
    session.desktop('adjust',{id:w.id,action:'pause'})
    await monitoring.tick(w.id)
  }
  assert.equal(hits,1)
  monitoring.close();session.close()
})

test('Six sources distinguish a hit, a recognized empty page, rate limiting and an unreadable response',async t=>{
  const samples=require('../../Tests/Fixtures/Sources.json')
  assert.equal(samples.length,6)
  for(const s of samples){
    assert.equal(net.parsePage(s.ok,s.key,'Swift',[]).length,1,s.key)
    assert.equal(net.parsePage(s.empty,s.key,'Swift',[]).length,0,s.key)
    assert.throws(()=>net.parsePage(s.invalid,s.key,'Swift',[]),undefined,s.key)
    const mock=t.mock.method(globalThis,'fetch',async()=>new Response(null,{status:s.limited.status,headers:{'retry-after':String(s.limited.retryAfter)}}))
    const start=Date.now()
    try{await assert.rejects(net.request(net.requestFor(s.key,'Swift',{})),e=>net.classify(e)==='限流'&&e.until>=start+44000)}
    finally{mock.mock.restore()}
  }
})
test('Two targets within five positions in each of three shuffles, 24 finite offline tasks',()=>{
  const rows=require('./bench.cjs')(c)
  for(const group of ['development','held-out']){
    const set=rows.filter(item=>item.group===group)
    assert.equal(set.length,12)
    console.log('Ranking',group,set.filter(x=>x.pass).length,'of 12; missed',set.filter(x=>!x.pass).map(x=>x.word))
    assert.ok(set.filter(x=>x.pass).length>=10)
  }
})
test('Manual summary approval sees the masked records and cancellation prevents the request',async()=>{
  let calls=0,shown
  const cloud=new Connections(async(_,prompt)=>{calls++;return calls===1?'PUER_OK':'OK [1]'})
  const {id}=await cloud.verify({brand:'deepseek',model:'example',key:'fixture'},signal)
  const row=c.result({url:'https://example.org/story?article=1',title:'模拟甲地 Swift',snippet:'合成乙社'},'bing','Swift',[])
  const config={clues:{historical:['模拟甲地','合成乙社']}}
  const answer=await cloud.report(id,[row],config,signal,false,undefined,async data=>{shown=data;return false})
  assert.equal(answer,null);assert.equal(calls,1);assert.equal(shown.material.length,1)
  assert.doesNotMatch(JSON.stringify(shown.material),/模拟甲地|合成乙社|example\.org/)
  assert.match(shown.material[0].title,/已遮盖/)
})

test('Repository priority is local even when results are sparse',()=>{
  const q=c.normalizedQuery({words:['Swift'],engines:['github'],task:'repository',scope:'example-owner'})
  assert.equal(net.requestFor('github','Swift',q).searchParams.get('q'),'Swift in:name is:public')
})

test('OpenAlex considers a ninth paper without a second request and rejects unusable identifiers',()=>{
  const query=c.normalizedQuery({words:['Example']})
  const results=Array.from({length:11},(_,i)=>({id:'https://openalex.org/W'+(i+1),display_name:'Paper '+(i+1)}))
  assert.equal(net.requestFor('alex','Example',query).searchParams.get('per_page'),'10')
  const papers=net.parsePage(JSON.stringify({results}),'alex','Example',[])
  assert.equal(papers.length,10);assert.equal(papers[8].title,'Paper 9')
  assert.throws(()=>net.parsePage('{"results":[{"id":"invalid"}]}','alex','Example',[]))
})

test('A site root does not displace an exact organization matching two keywords',()=>{
  const query=c.normalizedQuery({words:['swiftlang','Swift','SwiftUI']})
  const hit=(url,title,word,source)=>c.result({url,title},source,word,[])
  const rows=c.combine([hit('https://github.com/swiftlang','swiftlang','swiftlang','github'),
    hit('https://www.swift.org','Swift.org','Swift','bing'),hit('https://github.com/swiftlang','Swift · swiftlang','Swift','so')],query)
  assert.equal(rows[0].words.length,2)
  assert.ok(rows[1].reasons.includes('域名首页'))
})
test('Migration of a project produced on 0.4 retains evidence, reviews, subscriptions and report snapshots on two opens',()=>{
  const {DatabaseSync}=require('node:sqlite')
  const old=require('../../Tests/Fixtures/Upgrade04.json')
  const folder=fs.mkdtempSync(path.join(os.tmpdir(),'puer-test-')),file=path.join(folder,'old.sqlite')
  try{
    const database=new DatabaseSync(file)
    database.exec('CREATE TABLE projects(id TEXT PRIMARY KEY,body TEXT NOT NULL,previous TEXT,archived INTEGER NOT NULL DEFAULT 0)')
    database.prepare('INSERT INTO projects(id,body) VALUES(?,?)').run(old.id,JSON.stringify(old))
    database.close()
    for(let pass=1;pass<=2;pass++){
      const session=openDesk(file)
      try{
        session.desktop('open',{id:old.id})
        const state=session.desktop('view')
        for(const key of ['sources','rounds','quotes','claims','subscriptions','reports'])assert.deepEqual(state.project[key],old[key])
        assert.equal(state.summary.confirmed,1)
        assert.ok(session.handle('word').parts['word/document.xml'].includes('第四次核对'))
        if(pass===1)session.desktop('save',{name:'升级核对 0.5'})
      }finally{session.close()}
    }
  }finally{fs.rmSync(folder,{recursive:true,force:true})}
})
