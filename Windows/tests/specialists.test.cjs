'use strict'
const {test}=require('node:test')
const assert=require('node:assert/strict')
const {randomUUID}=require('node:crypto')
const {normalizedQuery,result,combine,forgetPhoneMatches,searchSources,revisitResult}=require('../core.cjs')
const {scholarResponse}=require('../network.cjs')
const {openDesk}=require('../research.cjs')

test('Phone clues require affirmative consent and cannot match a longer number or span separate fields',()=>{
  const phone='202-555-0143',country='1'
  const query=phoneConsent=>normalizedQuery({words:['fixture'],clues:{phone,country,phoneConsent}})
  for(const value of [false,undefined,'true',1])assert.throws(()=>query(value))
  const sample=query(true)
  const matches=(title,snippet='')=>combine([result({url:'https://example.org/public',title,snippet},'bing','fixture',[])],sample)[0].localMatches
  assert.equal(matches('Call +1 (202) 555-0143'),1)
  assert.equal(matches('Call 20255501430'),0)
  assert.equal(matches('202555','0143'),0)
  const raw=result({url:'https://example.org/test',title:phone},'bing','fixture',[])
  const rows=combine([raw],sample)
  assert.ok(forgetPhoneMatches(rows))
  assert.deepEqual(rows,combine([raw],normalizedQuery({words:['fixture']})))
  assert.ok(!forgetPhoneMatches(rows))
  sample.clues.phoneConsent=false
  assert.throws(()=>matches(phone))
  assert.throws(()=>normalizedQuery({words:['２０２５５５０１４３']}))
  assert.deepEqual(normalizedQuery({words:['fixture'],engines:[...searchSources,'crossref']}).engines,searchSources)
})

test('Only the two anonymous literature endpoints are contacted and raw network errors stay local',async()=>{
  const signal=new AbortController().signal
  let calls=0
  const send=async(url,options)=>{
    calls++
    assert.equal(url.hostname,'api.crossref.org')
    assert.deepEqual(options,{signal,method:'GET',timeout:18000,limit:5000000})
    return '{"status":"ok"}'
  }
  for(const url of ['http://api.crossref.org/works','https://api.crossref.org.example.org/works',
    'https://api.crossref.org/works?token=fixture','https://api.crossref.org/prefixes','https://api.openalex.org/works',
    'https://user@api.crossref.org/works','https://api.crossref.org:8443/works']){
    const reply=await scholarResponse({engine:'crossref',url},signal,send)
    assert.ok(reply.error)
  }
  assert.equal(calls,0)
  const item={engine:'crossref',url:'https://api.crossref.org/works?query.bibliographic=sample'}
  const success=await scholarResponse(item,signal,send)
  assert.deepEqual(success.body,{status:'ok'})
  assert.equal(calls,1)
  const failure=await scholarResponse(item,signal,async()=>{throw Error('test-only request details')})
  assert.ok(failure.error&&!failure.error.includes('test-only'))
  const limited=await scholarResponse(item,signal,async()=>{
    throw Object.assign(Error('请求过多或额度不足'),{httpStatus:429,body:'test-only response details'})
  })
  assert.deepEqual(limited,{engine:'crossref',error:'请求过多或额度不足',httpStatus:429})
  await assert.rejects(scholarResponse(item,AbortSignal.abort(),send))
  assert.equal(calls,1)
})

test('Scholarly metadata stays temporary until an explicit add and is invalidated on cancellation',async()=>{
  const s=openDesk(':memory:')
  try{
    const plan=s.handle('scholarPlan',{query:'10.1234/xyz'}),token=randomUUID()
    const signal=new AbortController().signal
    const responses=await Promise.all(plan.requests.map(item=>scholarResponse(item,signal,async url=>{
      if(url.hostname==='api.openalex.org')throw Error('连接超时')
      return JSON.stringify({status:'ok',message:{DOI:'10.1234/xyz',title:['Synthetic paper'],type:'journal-article',
        author:[{given:'Jane',family:'Doe'}],published:{'date-parts':[[2021]]}}})
    })))
    const choice={token,index:0}
    const result=s.handle('scholarResults',{plan,responses,token})
    assert.equal(result.papers.length,1)
    assert.equal(result.statuses.filter(x=>x.ok).length,1)
    assert.equal(s.desktop('view').project.sources.length,0)
    assert.equal(s.handle('scholarLink',choice),'https://doi.org/10.1234/xyz')
    assert.throws(()=>s.handle('scholarAdd',{token:randomUUID(),index:0}))
    s.handle('scholarAdd',choice)
    const [paper]=s.desktop('view').project.sources
    assert.equal(paper.observations[0].engine,'crossref')
    assert.ok(paper.snippet.includes('2021'))
    const {row}=revisitResult(paper,[])
    assert.deepEqual(row.engines,['crossref'])
    assert.equal(row.trustedDoi,true)
    assert.equal(row.url,'https://doi.org/10.1234/xyz')
    s.handle('scholarClear')
    assert.throws(()=>s.handle('scholarLink',choice))
    assert.throws(()=>s.handle('scholarAdd',choice))
  }finally{s.close()}
})
