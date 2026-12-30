'use strict'

// Parse in memory without a browser. Only fixed, application-owned selectors are used.
const {parseDocument}=require('htmlparser2')
const {selectAll,selectOne,is}=require('css-select')
const {removeElement,textContent}=require('domutils')

const ignored='script,style,template,noscript'
const blockNames=new Set('p li tr td th h1 h2 h3 h4 h5 h6 div pre blockquote section article br'.split(' '))
function discard(root,selector){
  for(const element of selectAll(selector,root))removeElement(element)
}
function rss(data){
  const doc=parseDocument(data,{xmlMode:true})
  discard(doc,ignored)
  const channel=selectOne('rss > channel',doc)
  if(!channel)throw Error('无法识别网页索引')
  const rows=selectAll('rss > channel > item',doc)
  if(!rows.length&&selectOne('rss > channel > entry,rss > channel > result,rss > channel > items',doc))throw Error('无法识别网页索引')
  return rows.slice(0,20).map(item=>{
    const field=key=>selectAll(key,item).map(textContent).join('')
    return {title:field('title'),snippet:field('description'),url:field('link')}
  })
}
function resultBlock(anchor){
  for(let el=anchor;el?.type==='tag';el=el.parent)
    if(is(el,'[mu],[data-landurl],.result,.c-container,.res-list'))return el
}
const links={
  duck:'.result__a',
  baidu:'#content_left h3 a[href],[mu] h3 a[href],h3.t a[href]',
  so:'h3.res-title a[href],li.res-list h3 a[href]'
}
function readIndex(data,engine,duckBase,publicUrl){
  if(/<!ENTITY/i.test(data))throw Error('无法安全读取此页')
  if(/anomaly-modal|challenge-form|百度安全验证|验证您的身份|请完成安全验证|请输入验证码|captcha-container/i.test(data))throw Error('搜索服务要求验证')
  if(engine==='bing')return rss(data)
  if(!Object.hasOwn(links,engine))throw Error('未知来源')
  const doc=parseDocument(data)
  discard(doc,ignored)
  const anchors=selectAll(links[engine],doc)
  if(!anchors.length&&!/未找到相关|没有找到|没找到|No results found|no-results/i.test(data))throw Error('页面结构变化或需要验证')
  const rows=[]
  for(const anchor of anchors.slice(0,30)){
    const block=resultBlock(anchor)
    if(is(anchor,'[data-tuiguang]')||(block&&is(block,'[data-tuiguang],.result--ad,.ad')))continue
    const candidates=[]
    for(const el of [anchor,block])for(const attr of ['data-mdurl','mu','data-landurl','data-url','data-land-url']){
      if(el&&Object.hasOwn(el.attribs,attr))candidates.push(el.attribs[attr])
    }
    let href=anchor.attribs.href||''
    if(href.startsWith('//'))href='https:'+href
    if(engine==='duck'){
      try{
        const u=new URL(href,duckBase)
        if(['duckduckgo.com','html.duckduckgo.com'].includes(u.hostname))href=u.searchParams.get('uddg')||''
      }catch{continue}
    }
    candidates.push(href)
    const url=candidates.find(value=>!!publicUrl(value))
    const summary=block&&selectOne('.result__snippet,.c-abstract,.res-desc,.res-rich,.c-span-last,[class*="abstract"]',block)
    rows.push({title:textContent(anchor),snippet:summary?textContent(summary):'',url})
  }
  return rows
}

// Preserve inline text while keeping paragraph and table boundaries separate.
// Do not insert nodes or recurse, even for a deeply nested page.
function bodyText(node){
  const stack=[node],parts=[]
  while(stack.length){
    const next=stack.pop()
    if(next===null){parts.push(' ');continue}
    if(next.type==='text'){parts.push(next.data);continue}
    if(!next.children)continue
    if(blockNames.has(next.name)){parts.push(' ');stack.push(null)}
    for(let i=next.children.length-1;i>=0;i--)stack.push(next.children[i])
  }
  return parts.join('').replace(/\s+/g,' ').trim()
}
function cleanHTML(raw){
  if(/<!ENTITY|captcha-container|challenge-form|百度安全验证|安全验证中|<title[^>]*>[^<]*(?:Access denied|Sign in to|Just a moment|验证码|登录|验证)/i.test(raw))throw Error('verify')
  const doc=parseDocument(raw)
  if(selectOne('input[type=password i],form[action*="/logout"],meta[name=user-login][content]:not([content=""])',doc))throw Error('verify')
  discard(doc,ignored+',head,title,nav,footer,aside,iframe,form,textarea,button,input,select,svg,canvas,[hidden],[aria-hidden=true i],[role=navigation],[role=banner],[role=dialog]')
  const article=selectOne('article,main,[role=main]',doc)||selectOne('body',doc)||doc
  const text=bodyText(article)
  if(!text||text.length>1500000)throw Error('format')
  return text
}
module.exports={readIndex,cleanHTML}
