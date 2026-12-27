'use strict'
const {clean,publicUrl,result,combine,maskSpans,names,fold} = require('./core.cjs')
const endpoints = Object.freeze({bing:'https://www.bing.com/search',duck:'https://html.duckduckgo.com/html/',
  github:'https://api.github.com/search/users',alex:'https://api.openalex.org/works',
  baidu:'https://www.baidu.com/s',so:'https://www.so.com/s'})
function requestFor(engine,word,query,repos) {
  if(!Object.hasOwn(endpoints,engine)) throw Error('未知来源')
  const qualified=word+(query.qualifier?' '+query.qualifier:'')
  const url=new URL(repos ? 'https://api.github.com/search/repositories' : endpoints[engine])
  const set=(k,v)=>url.searchParams.set(k,v)
  if(engine==='github') {
    if (repos) {
      if(!['user','org'].includes(repos) || !/^[a-zA-Z0-9-]{1,39}$/.test(word)) throw Error('仓库范围无效')
      set('q',repos+':'+word+' is:public');set('per_page',5);set('sort','stars')
    } else {set('q','"'+word+'" in:login,name');set('per_page',10)}
  } else if (engine==='alex') {
    set('search',qualified);set('per_page',5);set('select','id,display_name,publication_year,cited_by_count,doi')
  } else {
    if (engine==='bing')set('format','rss')
    set(engine==='baidu'?'wd':'q',query.exact ? '"'+word+'"'+(query.qualifier?' '+query.qualifier:'') : qualified)
  }
  return url
}
async function request(url,{method='GET',token='',body,signal,timeout=18000,limit=4000000,accept='application/json'}={}) {
  const headers={'Accept':accept,'User-Agent':'Wudengcha-Windows/0.2'}
  if(token)headers.Authorization='Bearer '+token
  if(body)headers['Content-Type']='application/json'
  const deadline=AbortSignal.timeout(timeout)
  const cancel=signal ? AbortSignal.any([deadline,signal]):deadline
  let reply
  try {
    reply=await fetch(url,{method,redirect:'manual',credentials:'omit',cache:'no-store',headers,
      body:body ? JSON.stringify(body):undefined,signal:cancel})
    const code=reply.status
    if (code!==200) {
      await reply.body?.cancel()
      if (code===401 || (code===403 && token))throw Error('请核对授权和可用额度')
      if (code===429)throw Error('请求过多或额度不足')
      if (code===202 || code===403 || code>=300 && code<400)throw Error('需要验证或发生跳转')
      throw Error('服务返回 HTTP '+code)
    }
    const chunks=[]
    let bytes=0
    for await (const part of reply.body) {
      bytes+=part.length
      if(bytes>limit)throw Error('响应过大')
      chunks.push(part)
    }
    return Buffer.concat(chunks).toString('utf8')
  } catch(e) {
    if(signal?.aborted)throw Error('已停止')
    if(deadline.aborted)throw Error('连接超时')
    if(/^(请核对|请求过多|需要验证|服务返回 HTTP |响应过大)/.test(e.message))throw e
    throw Error('无法访问服务，请检查网络与连接设置')
  }
}
function json(data) {
  try {return JSON.parse(data)}catch{throw Error('服务响应格式错误')}
}
function parsePage(data,engine,word,templates,repos) {
  const list=[]
  function add(row) {const item=result(row,engine,word,templates);if(item)list.push(item)}
  if(engine==='github') {
    const page=json(data)
    if (!Array.isArray(page?.items))throw Error('无法识别结果')
    for (const p of page.items.slice(0,repos?5:10)) {
      if (repos) {
        if(typeof p?.full_name!=='string' || p.visibility!=='public' || p.html_url!=='https://github.com/'+p.full_name)continue
        const parts=p.full_name.split('/')
        if(parts.length!==2||fold(parts[0])!==fold(word)||!/^[a-zA-Z0-9_.-]+$/.test(parts[1])||['.','..'].includes(parts[1]))continue
        add({title:p.full_name,snippet:[p.description,p.language].filter(Boolean).join(' · '),url:p.html_url,kind:'公开仓库'})
      } else if (/^[a-z0-9-]{1,39}$/i.test(p?.login) && ['User','Organization'].includes(p.type) && p.html_url==='https://github.com/'+p.login) {
        add({title:p.login,url:p.html_url,kind:p.type==='Organization'?'组织':'公开主页'})
      }
    }
  } else if(engine==='alex') {
    const page=json(data)
    if(!Array.isArray(page?.results))throw Error('无法识别文献')
    for(const p of page.results.slice(0,5)) if(/^https:\/\/openalex\.org\/W\d+$/.test(p?.id)) {
      add({title:p.display_name,url:p.id,kind:'学术文献',snippet:[p.publication_year && p.publication_year+' 年',
        Number.isInteger(p.cited_by_count)?'被引 '+p.cited_by_count+' 次':'',p.doi].filter(Boolean).join(' · ')})
    }
  } else {
    if (/<!ENTITY/i.test(data)) throw Error('无法安全读取此页')
    if (/anomaly-modal|challenge-form|百度安全验证|验证您的身份|请完成安全验证|请输入验证码|captcha-container/i.test(data))throw Error('搜索服务要求验证')
    const $=require('cheerio').load(data,engine==='bing'?{xml:true}:{})
    $('script,style,template,noscript').remove()
    if (engine==='bing') {
      if(!$('rss,channel').length)throw Error('无法识别网页索引')
      $('item').slice(0,20).each((_,e)=>add({title:$(e).find('title').text(),snippet:$(e).find('description').text(),url:$(e).find('link').text()}))
    } else {
      const selector={duck:'.result__a',baidu:'#content_left h3 a[href],[mu] h3 a[href],h3.t a[href]',so:'h3.res-title a[href],li.res-list h3 a[href]'}[engine]
      const anchors=$(selector)
      if(!anchors.length && !/未找到相关|没有找到|没找到|No results found|no-results/i.test(data)) throw Error('页面结构变化或需要验证')
      anchors.slice(0,30).each((_,e)=>{
        const a=$(e),block=a.closest('[mu],[data-landurl],.result,.c-container,.res-list')
        if(a.is('[data-tuiguang]')||block.is('[data-tuiguang],.result--ad,.ad'))return
        const candidates=[]
        for (const el of [a,block])for(const attr of ['data-mdurl','mu','data-landurl','data-url','data-land-url'])candidates.push(el.attr(attr))
        let href=a.attr('href')||''
        if(href.startsWith('//'))href='https:'+href
        if(engine==='duck') {
          try {
            const u=new URL(href,endpoints.duck)
            if(['duckduckgo.com','html.duckduckgo.com'].includes(u.hostname))href=u.searchParams.get('uddg')||''
          } catch {return}
        }
        candidates.push(href)
        const url=candidates.find(value=>!!publicUrl(value))
        const snippet=block.find('.result__snippet,.c-abstract,.res-desc,.res-rich,.c-span-last,[class*="abstract"]').first().text()
        add({title:a.text(),snippet,url})
      })
    }
  }
  return list
}

function service(input,kind) {
  if(!input?.enabled)return null
  const text=String(input.origin||'').trim()
  let url
  try { url=new URL(text) } catch {throw Error('请填写完整的服务地址。')}
  const loop=['localhost','127.0.0.1','[::1]'].includes(url.hostname) && ['http:','https:'].includes(url.protocol)
  if(text.length>720 || url.search || url.hash || url.username || url.password || !loop&&!publicUrl(text)) throw Error('服务地址必须是 HTTPS 或本机回环地址。')
  const token=String(input.token||'').trim()
  if(token.length>3000 || /\s/.test(token))throw Error('请核对服务令牌。')
  if(kind==='monica' && (!token || !/^[a-z0-9-]{1,100}$/i.test(input.vault||'')))throw Error('请核对 Monica 令牌和资料库 ID。')
  return {url:url.href.replace(/\/+$/,''),token,vault:input.vault,language:input.language==='zh'?'zh':'en'}
}
function configure(input) {
  const alex=String(input.alex||'').trim()
  if(alex.length>1024 || /\s/.test(alex))throw Error('请核对 OpenAlex 密钥。')
  return {alex,khoj:service(input.khoj,'khoj'),monica:service(input.monica,'monica'),presidio:service(input.presidio,'presidio')}
}
async function privateSearch(config,kind,word,signal,send=request) {
  const a=config[kind],isK=kind==='khoj'
  const url=new URL(a.url+(isK?'/api/search':'/api/v1/vaults/'+a.vault+'/contacts'))
  url.searchParams.set(isK?'q':'query',word)
  if(isK)url.searchParams.set('n','5')
  const reply=json(await send(url,{token:a.token,signal}))
  const entries=isK?reply:reply?.data
  if(!Array.isArray(entries)) throw Error('无法读取私人来源')
  return entries.slice(0,5).map(row=>{
    const c=row?.attributes||row||{}
    return {private:true,source:isK?'Khoj':'Monica',title:clean(isK?row?.additional?.heading:c.name || [c.first_name,c.last_name].join(' '),140),
      snippet:isK?clean(row?.entry,380):''}
  }).filter(row=>row.title||row.snippet)
}
async function redact(items,presidio,signal,send=request) {
  if(!presidio)return items
  const text=items.flatMap(item=>[item.title,item.snippet]).join('\x1f')
  try {
    const raw=await send(presidio.url+'/analyze',{method:'POST',token:presidio.token,signal,
      body:{text,language:presidio.language,score_threshold:0.4}})
    const output=maskSpans(text,json(raw)).split('\x1f')
    if(output.length!==items.length*2)throw Error()
    return items.map((i,n)=>({...i,title:output[n*2],snippet:output[n*2+1]}))
  } catch {throw Error('Presidio 脱敏未完成，已停止向 AI 发送。')}
}
async function search(query,templates,config,signal,onProgress,send=request) {
  const rows=[],privateRows=[],status=[],tasks=[]
  for (const word of query.words) {
    for (const engine of query.engines) tasks.push({engine,word})
    for(const engine of ['khoj','monica']) if(config[engine])tasks.push({word,engine,private:true})
  }
  if(!tasks.length) throw Error('请至少选择一个搜索来源。')
  let done=0
  const total=tasks.length
  async function execute(task) {
    const {word,engine}=task
    const source=names[engine] || (engine==='khoj'?'Khoj':'Monica')
    try {
      if(task.private) {
        const local=await privateSearch(config,engine,word,signal,send)
        privateRows.push(...local)
        status.push({source,word,message:local.length+' 条',ok:true})
      } else {
        const get=async repos=>parsePage(await send(requestFor(engine,word,query,repos),{
          token:engine==='alex'?config.alex:'',signal,accept:['github','alex'].includes(engine)?'application/json':engine==='bing'?'application/rss+xml, application/xml':'text/html'
        }),engine,word,templates,repos)
        const found=await get()
        rows.push(...found)
        let count=found.length
        if(engine==='github' && /源码|代码|仓库|repository|source code/i.test(query.direction+' '+query.qualifier)) {
          const owner=found.find(r=>fold(r.title)===fold(word))
          if(owner)try {
            const repos=await get(owner.kind==='组织'?'org':'user')
            rows.push(...repos);count+=repos.length
          } catch {status.push({source:'GitHub 仓库',word,message:'暂不可用',ok:false})}
        }
        status.push({source,word,message:count+' 条',ok:true})
      }
    } catch(err) {
      status.push({source,word,message:clean(err.message,70),ok:false})
    }
    if(!signal.aborted)onProgress({done:++done,total,source})
  }
  async function worker(){
    while(tasks.length&&!signal.aborted)await execute(tasks.shift())
  }
  await Promise.all(Array.from({length:Math.min(5,total)},worker))
  if(signal.aborted)throw Error('已停止搜索。')
  return {rows:combine(rows,query),privateRows,status}
}
module.exports={requestFor,request,parsePage,search,configure,redact,json,privateSearch}
