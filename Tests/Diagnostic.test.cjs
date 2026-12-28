'use strict'
const {test}=require('node:test')
const assert=require('node:assert/strict')
const {read}=require('../Resources/ResearchSelf.js')
const privacy=require('../Resources/ResearchPrivacy.js')
const diagnostic=require('../Resources/ResearchDiagnostic.js')
const scholar=require('../Resources/ResearchScholar.js')
const desk=require('../Resources/ResearchDesk.js')
const core=require('../Resources/ResearchCore.js')
const directory=require('../Resources/Maigret.json')
const word=require('../Resources/ResearchWord.js')
const token='offline'
const plan={token,query:'Synthetic book'}
const doi='10.1234/example'
const first={engine:'crossref',body:{message:{items:[{title:['Testing one'],DOI:doi,type:'journal-article'}]}}}
const second={engine:'alex',body:{results:[{title:'Testing one',doi,id:'https://openalex.org/W123456',type:'article',cited_by_count:10}]}}
function begin(){
  let clock=1000000
  const stream=scholar.session(()=>clock)
  stream.start(plan,token)
  for(const engine of ['crossref','alex'])assert.equal(stream.take({token,engine}).engine,engine)
  return {stream,advance:ms=>{clock+=ms},put:response=>stream.complete({token,response})}
}

test('Two explicit drafts compare per-field physical lines without copying identifiers or old locations',async()=>{
  const fields={consent:true,code:'1',phone:'2025550143',email:'desk@example.org'}
  const check=privacy.fileSession(()=>true)
  await check.select([new File(['2025550143 2025550143 desk@example.org\n2025550143'],'old.txt')])
  const before=privacy.counts(check.scan(fields))
  assert.deepEqual(before,{phone:2,email:1,priority:1})
  await check.select([new File(['\n'.repeat(7)+'desk@example.org'],'new.csv')])
  const data=check.scan(fields)
  assert.deepEqual(privacy.counts(data),{phone:0,email:1,priority:0})
  assert.deepEqual(data.results[1].locations,['本机文件 · 第 8 行'])
  assert.doesNotMatch(privacy.changes(before,data),/0143|desk@|old\.txt|第 1 行/)
  check.clear()
  assert.throws(()=>check.scan(fields))
})

const links=['https://GITHUB.COM:443/synthetic/','https://github.com/synthetic','https://github.com/another']
const rows=links.map((url_user,i)=>({url_user,username:'same',name:'Shared display name',status:{status:i===1?'Available':'Claimed'}}))
test('Owner reports in CSV, keyed JSON, JSON arrays, NDJSON and JSONL preserve conflicts and separate distinct URLs',()=>{
  const lines=rows.map(row=>JSON.stringify(row)).join('\n')
  const csv='\ufeffusername,name,url_user,exists,error_reason\r\n'+rows.map(r=>'same,"Example, site",'+r.url_user+','+r.status.status+',').join('\r\n')
  for(const [ext,content] of [['csv',csv],['json',JSON.stringify(rows)],['json',JSON.stringify({a:rows[0],b:rows[1],c:rows[2]})],['ndjson',lines],['jsonl',lines]]){
    const report=read(content,ext,directory)
    assert.equal(report.rows.length,2)
    assert.equal(report.merged,1)
    assert.ok(report.rows[0].conflict&&!report.rows[1].conflict)
    assert.equal(report.rows[0].mark,'待核对')
    assert.deepEqual(report.rows[0].records,[{at:1,verdict:'有记录'},{at:2,verdict:'未发现'}])
    assert.doesNotMatch(JSON.stringify(report),/username|same|url_user/)
    assert.match(report.rows[0].site,/github/i)
  }
})
test('Owner file limits, malformed input, unsafe URIs, private parameters and inert CSV',()=>{
  for(const url_user of ['javascript:alert(1)','file:///etc/passwd','https://user:p@example.org/a','https://example.org:9000/a','data:text/html,a'])
    assert.throws(()=>read(JSON.stringify({url_user}),'json'))
  assert.throws(()=>read('url_user,url_user\nx,z','csv'))
  assert.throws(()=>read('url_user\n"bad','csv'))
  assert.throws(()=>read(JSON.stringify(Array(5001).fill(rows[0])),'json'))
  assert.throws(()=>read(' '.repeat(1000001),'csv'))
  assert.throws(()=>read('[]','txt'))
  const parsed=read('url_user,exists\n=SUM(1),yes\nhttps://example.org/p?secret=CANARY#name,yes','csv')
  assert.equal(parsed.skipped,1)
  assert.doesNotMatch(JSON.stringify(parsed),/CANARY|SUM/)
})
test('The fast result renders at 800 ms and the slow result merges at 6500 ms with independent durations',()=>{
  for(const [a,b] of [[first,second],[second,first]]){
    const {stream,advance,put}=begin()
    advance(800)
    const partial=put(a)
    assert.equal(partial.papers.length,1)
    assert.ok(partial.statuses.find(x=>x.engine===b.engine).pending)
    advance(5700)
    const final=put(b)
    assert.equal(final.papers[0].id,partial.papers[0].id)
    assert.equal(final.papers[0].records.length,2)
    assert.deepEqual(final.attempts.map(x=>x.elapsed),[800,6500])
    assert.throws(()=>put(b))
    assert.throws(()=>stream.take({token,engine:a.engine,retry:true}))
  }
})
test('Only one transient retry is admitted, success survives; zero and timeout have different outcomes',()=>{
  const {stream,put,advance}=begin()
  put(first)
  advance(7000)
  const failed=put({engine:'alex',error:'连接超时'})
  assert.ok(failed.statuses[1].retryable)
  assert.equal(failed.papers.length,1)
  assert.throws(()=>stream.take({token,engine:'crossref',retry:true}))
  stream.take({token,engine:'alex',retry:true})
  advance(250)
  const final=put({engine:'alex',body:{results:[]}})
  assert.equal(final.papers[0].id,failed.papers[0].id)
  assert.equal(final.statuses[1].ok,true)
  assert.equal(final.statuses[1].count,0)
  assert.deepEqual(final.attempts.map(a=>a.attempt),[1,1,2])
  assert.throws(()=>stream.take({token,engine:'alex',retry:true}))
})
test('429 cooldown blocks retries and new requests for that source; stop, clear and replaced tokens reject late results',()=>{
  const {stream,put,advance}=begin()
  const limited=put({engine:'alex',error:'请求过多',httpStatus:429,until:1120000})
  assert.equal(limited.statuses[1].retryable,false)
  assert.throws(()=>stream.take({token,engine:'alex',retry:true}))
  stream.snapshot(token,true)
  assert.throws(()=>put(first))
  stream.clear()
  advance(61000)
  stream.start(plan,'next')
  assert.equal(stream.take({token:'next',engine:'alex'}),null)
  assert.match(stream.snapshot('next').statuses[1].status,/冷却/)
  assert.throws(()=>put(first))
  advance(60000)
  stream.start(plan,'later')
  assert.ok(stream.take({token:'later',engine:'alex'}))
  assert.throws(()=>stream.take({token:'later',engine:'private'}))
})
test('Connection detail uses an allowlist and fixed labels, excluding private, unsent, AI and preview traffic',()=>{
  const base={engine:'bing',elapsed:100,offset:40,local:20,word:'PRIVATE',status:'HTTP 500 PRIVATE',url:'https://example.org/SECRET',body:'SECRET',sent:true}
  const rows=diagnostic.clean([base,{...base,sent:false},{...base,private:true},{...base,browserOnly:true},{...base,engine:'google'},
    {...base,engine:'khoj'},{...base,engine:'AI'},{...base,engine:'constructor'},{...base,elapsed:-1},{...base,ok:true,count:0}])
  assert.equal(rows.length,2)
  assert.equal(rows[1].label,'返回 0 条')
  assert.doesNotMatch(JSON.stringify(rows),/PRIVATE|SECRET|example\.org|body|url|word|500/)
})
test('Source duration is captured at response time, retained after saving; no diagnostics or private content enters the project',()=>{
  const {handle}=desk.create(core,()=>{throw Error('unexpected write')},word)
  handle('scholarBegin',plan)
  for(const engine of ['crossref','alex'])handle('scholarTake',{token,engine})
  const one=handle('scholarOne',{token,response:{...first,elapsed:800}})
  const two=handle('scholarOne',{token,response:{...second,elapsed:6500}})
  assert.ok(two.version>one.version)
  assert.equal(handle('connections').academic.length,2)
  assert.doesNotMatch(JSON.stringify(handle('connections')),/Synthetic|Testing|example/)
  assert.equal(JSON.parse(handle('json')).sources.length,0)
  handle('scholarAdd',{token,index:0,id:one.papers[0].id})
  assert.deepEqual(JSON.parse(handle('json')).rounds[0].attempts.map(a=>[a.elapsed,a.perSource]),[[800,true],[6500,true]])
  handle('scholarClear')
  assert.equal(handle('connections').academic.length,0)
  assert.throws(()=>handle('scholarAdd',{token,index:0}))
  for(const action of ['scholarBegin','scholarTake','scholarOne','connections','checkExit','runtimeStats'])assert.throws(()=>handle('desktop',{action}))
})
test('Exit address must be a single IPv4/IPv6 literal; missing samples do not appear as zeros',()=>{
  for(const bad of [null,'127.0.0.1','::1','1.2.3.444','1.2.3.4/32','01.0.0.1','1234:::abcd','<span>','x.com','2001:db8::1%en0','192.0.2.1\n'])assert.equal(diagnostic.formatIP(bad),null)
  for(const [ip,version] of [['192.0.2.11',4],['2001:db8:1::cafe',6]]){
    const value=diagnostic.formatIP(ip)
    assert.equal(value.version,version)
    assert.ok(!value.masked.includes(ip))
  }
  assert.deepEqual(diagnostic.usage(null,null),{cpu:'不可用',memory:'不可用'})
  assert.deepEqual(diagnostic.usage({time:1,cpu:2},{time:2,cpu:3.25,rss:10485760}),{cpu:'125.0%',memory:'10.0 MiB'})
})
