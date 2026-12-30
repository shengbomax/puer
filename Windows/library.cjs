'use strict'
const {randomUUID}=require('node:crypto')
const {publicUrl,canonical,clean,names,fold}=require('./core.cjs')

function parseCSV(input) {
  const rows=[]
  let row=[],value='',inside=false
  for(let i=0;i<input.length && rows.length<5001;i++){
    const ch=input[i]
    if(ch==='"') {
      if(inside&&input[i+1]==='"'){value+='"';i++}
      else inside=!inside
    } else if(!inside&&ch===',') {
      if(row.length>150)throw Error('列数过多，请选择普尔查导出的 CSV。')
      row.push(value);value=''
    } else if(!inside&&(ch==='\n'||ch==='\r')){
      row.push(value);rows.push(row);row=[];value=''
      if(ch==='\r'&&input[i+1]==='\n')i++
    } else value+=ch
  }
  if(value||row.length)rows.push([...row,value])
  return rows
}
const reviews=['待核对','相关','无关','不确定']
function importList(text) {
  const input=text.replace(/^\uFEFF/,'').trim()
  const rows=parseCSV(input)
  const header=(rows[0]||[]).map(fold)
  const col=options=>header.findIndex(h=>options.includes(h))
  const link=col(['网址','url','链接','link','profile url','url_user','主页链接','主页'])
  const title=col(['标题','名称','title','name','平台','site'])
  const snippet=col(['摘要','说明','snippet','备注'])
  const source=col(['来源','source']),oldSource=col(['desk_sources']),oldMark=col(['旧标记'])
  const review=col(['核对状态','状态','review'])
  const items=link>=0 ? rows.slice(1) : (input.match(/https:\/\/[^\s<>"\u3000，。]+/g)||[]).slice(0,5000).map(u=>[u])
  const parsed=[]
  for(const cells of items) {
    const url=publicUrl(clean(cells[link>=0?link:0],4096))
    if(!url)continue
    const rawSource=cells[oldSource]||cells[source]||''
    const engines=Object.keys(names).filter(k=>rawSource.includes(names[k])||cells[source]?.includes(names[k]))
    parsed.push({id:randomUUID(),url:url.href,title:clean(cells[title],240)||url.hostname,
      snippet:clean(cells[snippet],500),words:[],engines,profile:'',kind:'本机清单',legacyReview:clean(cells[oldMark]||cells[review],160),
      legacySources:rawSource.split(/\|| \/ /).filter(Boolean).map(v=>clean(v,130)),
      review:reviews.includes(cells[review])?cells[review]:'待核对'})
  }
  return parsed
}

class Library {
  constructor(){this.items=new Map();this.seen=new Set();this.dirty=false}
  add(rows) {
    let added=0
    for(const row of rows) {
      const key=canonical(row.url)
      if(!key||row.private||row.browserOnly)continue
      const hits=row.observations?.length?row.observations:(row.engines||[]).map(engine=>({engine}))
      if(this.seen.has(key)){
        const item=[...this.items.values()].find(x=>canonical(x.url)===key)
        item.engines=[...new Set([...item.engines,...row.engines])]
        item.observations.push(...hits)
        item.legacyReview||=row.legacyReview
        item.legacySources=[...new Set([...(item.legacySources||[]),...(row.legacySources||[])])]
        this.dirty=true
        continue
      }
      if(this.items.size>=5000)continue
      const id=randomUUID()
      const saved={id,title:row.title,url:row.url,snippet:row.snippet,engines:[...row.engines],observations:[...hits],legacyReview:row.legacyReview,legacySources:row.legacySources,
        review:row.review||'待核对',kind:row.kind||'',profile:row.profile||''}
      this.items.set(id,saved);this.seen.add(key);added++
    }
    if(added)this.dirty=true
    return added
  }
  change(id,review){
    const current=this.items.get(id)
    if(!current || !reviews.includes(review))throw Error('请重新选择记录。')
    current.review=review;this.dirty=true
  }
  remove(id){
    const current=this.items.get(id)
    if(!current)return
    this.seen.delete(canonical(current.url));this.items.delete(id);this.dirty=true
  }
  list(){return {rows:[...this.items.values()],dirty:this.dirty}}
}
module.exports={importList,Library}
