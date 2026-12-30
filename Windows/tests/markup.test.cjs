'use strict'
const test=require('node:test')
const assert=require('node:assert/strict')
const {cleanHTML,readIndex}=require('../public-markup.cjs')
const read=(s,key='duck')=>readIndex(s,key,'https://html.duckduckgo.com/',v=>v?.startsWith('https://example.org/'))
test('Readable article text preserves inline spelling, paragraphs, tables and line breaks',()=>{
  assert.equal(cleanHTML('<title>Heading</title><section>Hello <b>Wor</b>ld<br>你好 &amp; 欢迎</section>'),'Hello World 你好 & 欢迎')
  assert.equal(cleanHTML('<body>other<main><p>正文</p><aside>ignored</aside><table><tr><td>A</td><td>B</td></tr></table></main></body>'),'正文 A B')
  assert.equal(cleanHTML('<nav>noise</nav><section hidden>private</section><p>Open</p><span aria-hidden="TRUE">invisible</span>'),'Open')
  assert.equal(cleanHTML('<html><body><p>新闻<p>下一段'),'新闻 下一段')
})
test('Credential forms, verification pages and script-only text never become a saved document',()=>{
  for(const html of ['<input type="PASSWORD">','<form action="/logout"></form>','<meta name="user-login" content="test">','<title>验证码</title>'])assert.throws(()=>cleanHTML(html+'abc'),/verify/)
  assert.throws(()=>cleanHTML('<script>text</script><style>text</style>'),/format/)
})
test('RSS handles CDATA and localized entities, and ignores items outside the channel',()=>{
  const feed='<rss><channel><item><title><![CDATA[数据 <A>]]></title><description>A &amp; B</description><link>https://example.org/a</link></item></channel><item>extra</item></rss>'
  assert.deepEqual(read(feed,'bing'),[{title:'数据 <A>',snippet:'A & B',url:'https://example.org/a'}])
  assert.throws(()=>read('<rss><channel><entry/></channel></rss>','bing'))
})
test('Search result links, descriptions, redirect parameters and ad filtering',()=>{
  const ok='<div class="result"><a class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fexample.org%2Fitem">Hello <b>World</b></a><p class="result__snippet">新闻</p></div>'
  assert.deepEqual(read(ok+ok.replace('class="result"','class="result ad"')),[{title:'Hello World',snippet:'新闻',url:'https://example.org/item'}])
  assert.deepEqual(read('<div mu="https://example.org/original"><h3><a href="/redirect">原文</a></h3></div>','baidu'),[{title:'原文',snippet:'',url:'https://example.org/original'}])
})
test('Both distribution lockfiles pin the same document parser and packaging overrides',()=>{
  const pkg=require('../package.json')
  assert.ok(pkg.build.files.includes('public-markup.cjs'))
  for(const lock of [require('../package-lock.json'),require('../compat/package-lock.json')]){
    for(const key of ['domutils','css-select','htmlparser2'])assert.equal(lock.packages['node_modules/'+key].version,pkg.dependencies[key])
    for(const [k,v] of Object.entries(lock.packages)){
      assert.ok(!k.endsWith('/cheerio')&&!k.endsWith('/parse5'))
      if(k.endsWith('/css-what'))assert.equal(v.version,'8.1.0')
      if(k.endsWith('/tar'))assert.equal(v.version,pkg.overrides.tar)
    }
  }
})
