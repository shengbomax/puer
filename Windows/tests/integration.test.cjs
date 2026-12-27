'use strict'
const {test}=require('node:test')
const assert=require('node:assert/strict')
const {parsePage}=require('../network.cjs')
const {Library,importList}=require('../library.cjs')
const {result,toCSV}=require('../core.cjs')
const templates=require('../../Resources/templates.json')
test('HTML, RSS, localization and challenge detection',()=>{
  const fixtures={
    bing:'<rss><channel><item><title>Swift 组织</title><description>A &amp; B</description><link>https://github.com/swiftlang</link></item></channel></rss>',
    duck:'<div class="result"><a class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fgithub.com%2Fswiftlang">Swift 组织</a></div>',
    so:'<li class="res-list"><h3 class="res-title"><a href="https://github.com/swiftlang">Swift 组织</a></h3></li>',
    baidu:'<div id="content_left"><div mu="https://github.com/swiftlang"><h3><a href="https://www.baidu.com/link?x=1">Swift 组织</a></h3></div></div>'
  }
  for(const [key,data] of Object.entries(fixtures)){
    const rows=parsePage(data,key,'swiftlang',templates)
    assert.equal(rows.length,1,key);assert.equal(rows[0].profile,'GitHub')
    assert.equal(rows[0].title,'Swift 组织')
    assert.throws(()=>parsePage('百度安全验证',key,'swiftlang',templates))
  }
  assert.throws(()=>parsePage('<!ENTITY malicious>','bing','Swift',templates))
})
test('Private-free CSV round trip, deduplication and local review',()=>{
  const list=new Library()
  const row=result({title:'Example "demo", 测试',url:'https://example.org/abc',snippet:'first, second'},'bing','test',templates)
  assert.equal(list.add([row,row]),1)
  const id=list.list().rows[0].id
  list.change(id,'相关')
  const saved=toCSV(list.list().rows)
  const parsed=importList(saved)
  assert.equal(parsed[0].title,row.title);assert.equal(parsed[0].review,'相关')
  assert.equal(parsed[0].snippet,row.snippet);assert.deepEqual(parsed[0].engines,['bing'])
  list.remove(id)
  assert.equal(list.list().rows.length,0)
  assert.equal(importList('https://example.org/\nhttps://127.0.0.1\nfile:///tmp/a').length,1)
})
test('Word report has a real OOXML directory and handles special characters',async()=>{
  const data=await require('../report.cjs').doc({created:new Date().toISOString(),provider:'示例',body:'## 核心发现\nSwift <demo> & 组织 [1]',
    items:[{number:1,url:'https://example.org/',title:'可核对的来源',source:'必应',snippet:'示例'}]})
  assert.ok(Buffer.isBuffer(data));assert.equal(data.slice(0,2).toString(),'PK')
  assert.ok(data.includes('word/document.xml') && data.includes('[Content_Types].xml'))
})
