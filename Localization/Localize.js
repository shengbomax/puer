// Installed only on the two built-in file:// main frames by the native host.
// Translate interface text and accessibility labels without replacing controls,
// reading input values, resetting a form or changing the application's models.
((dictionary,initial)=>{
  'use strict'
  let code=initial
  const templates=[]
  const prior=new WeakMap()
  const attributes=['aria-label','placeholder','title','aria-description']
  const protect='script,style,pre,code,blockquote,[translate=no],[contenteditable=true],.quoteText,.excerpt,.piAddress,.sourceBody,#piAdvice .piSection'
  for(const [key,value] of Object.entries(dictionary)) {
    if(!key.includes('{{'))continue
    const parts=key.split(/\{\{\d\}\}/)
    if(parts.length>5)continue
    const quote=s=>s.replace(/[.*+?^${}()|[\]\\]/g,'\\$&')
    templates.push([new RegExp('^'+parts.map(quote).join('(.{1,160}?)')+'$','u'),value,parts.join('').length])
  }
  templates.sort((a,b)=>b[2]-a[2])
  function translate(raw) {
    if(code!=='en' || !/[\u3400-\u9fff]/u.test(raw) || raw.length>2000)return raw
    const trimmed=raw.trim()
    let result=dictionary[trimmed]
    if(!result && trimmed.length<380){
      for(const [pattern,replacement] of templates){
        const m=pattern.exec(trimmed)
        if(!m)continue
        result=replacement.replace(/\{\{(\d)\}\}/g,(_,i)=>{
          const part=m[Number(i)]||''
          return Object.hasOwn(dictionary,part)?dictionary[part]:part
        })
        break
      }
    }
    return result ? raw.replace(trimmed,()=>result) : raw
  }
  function translateSlot(node,key){
    const current=key?node.getAttribute(key):node.nodeValue
    if(!current)return
    const stored=prior.get(node)
    const source=stored?.[key]?.result===current ? stored[key].source:current
    const result=translate(source)
    if(result===current)return
    const slots=stored||{}
    slots[key]={source,result}
    prior.set(node,slots)
    if(key)node.setAttribute(key,result)
    else node.nodeValue=result
  }
  function visit(node){
    if(node.nodeType===3) {
      if(!node.parentElement?.closest(protect+',textarea'))translateSlot(node,'')
      return
    }
    if(node.nodeType!==1 || node.closest(protect))return
    if(node.matches('[data-language]')) {
      const next=code==='en'?'中文':'English'
      if(node.textContent!==next)node.textContent=next
      node.setAttribute('lang',code==='en'?'zh-CN':'en')
      return
    }
    for(const key of attributes)if(node.hasAttribute(key))translateSlot(node,key)
    if(node.matches('textarea,input'))return
    for(const child of node.childNodes)visit(child)
  }
  function localize(){
    if(!document.documentElement)return
    document.documentElement.lang=code==='en'?'en':'zh-CN'
    visit(document.documentElement)
    watcher.takeRecords()
  }
  const watcher=new MutationObserver(changes=>{
    for(const m of changes){
      if(m.type==='childList'){
        for(const child of m.addedNodes)visit(child)
      } else if(m.type==='characterData')visit(m.target)
      else if(!m.target.closest(protect))translateSlot(m.target,m.attributeName)
    }
    watcher.takeRecords()
  })
  watcher.observe(document,{subtree:true,childList:true,characterData:true,attributes:true,attributeFilter:attributes})
  const select=next=>{
    if(!['zh','en'].includes(next))return
    code=next
    localize()
    document.dispatchEvent(new Event('puerLanguageChanged'))
  }
  window.PuerLocale=Object.freeze({get code(){return code},select,translate})
  if(document.documentElement)localize()
  document.addEventListener('DOMContentLoaded',localize)
})
