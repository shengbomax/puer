/* Execute in the browser's isolated main-frame world. Returns only plain
 * strings, never markup. No handlers, navigation, storage or network calls. */
(mode=>{
  const error=message=>({error:message})
  if(window!==window.top||document.contentType!=='text/html'||document.readyState!=='complete'||!document.body)
    return error('请等待公开 HTML 主页载入完成。')
  if(document.querySelector('input[type="password"],[autocomplete="current-password"],meta[name="user-login"][content]:not([content=""]),a[href*="/logout"],form[action*="/logout"]')||
    /验证码|安全验证|人机验证|Access denied|Just a moment|Sign in to/i.test(document.title))
    return error('此页面包含登录或验证内容，请改用公开页面。')
  const skip='script,style,noscript,template,nav,footer,aside,iframe,form,textarea,button,input,select,svg,canvas,[hidden],[contenteditable]:not([contenteditable="false"]),[aria-hidden="true"],[role="navigation"],[role="banner"],[role="dialog"]'
  const sel=window.getSelection()
  if(mode==='selection'&&(!sel||sel.rangeCount!==1||sel.isCollapsed))return error('请先在网页上选中一段连续文字。')
  const range=mode==='selection'?sel.getRangeAt(0):null
  const main=document.querySelector('article,main,[role="main"]')||document.body
  const root=range&&!main.contains(range.commonAncestorContainer)?document.body:main
  if(range&&(!root.contains(range.commonAncestorContainer)||String(sel).length>1400))return error('请在当前网页中选择不超过 600 字的连续原文。')
  const doc=[],offsets=[]
  let count=0,size=0
  const walker=document.createTreeWalker(root,NodeFilter.SHOW_TEXT)
  let node
  while((node=walker.nextNode())){
    if(++count>75000||size>1200000)return error('页面过长，请改用精简的公开原文页。')
    const el=node.parentElement
    if(!el||el.closest(skip)||!node.data.length)continue
    const style=getComputedStyle(el)
    if(style.display==='none'||style.visibility!=='visible'||!el.getClientRects().length)continue
    const text=node.data
    const block=el.closest('p,li,tr,td,th,h1,h2,h3,h4,h5,h6,div,pre,blockquote,section,article')
    if(doc.length&&offsets[offsets.length-1].block!==block){doc.push('\n');size++}
    offsets.push({node,start:size,block})
    doc.push(text);size+=text.length
  }
  const full=doc.join('')
  if(!full.trim())return error('正文无法提取，请改用手动选段。')
  if(!range)return {text:full.replace(/[ \t]+\n/g,'\n').replace(/\n\s*\n\s*\n+/g,'\n\n').trim()}
  const selected=offsets.filter(o=>range.intersectsNode(o.node))
  if(!selected.length)return error('不能读取表单、导航栏或登录内容，请改选正文。')
  const a=selected[0],b=selected[selected.length-1]
  const start=a.start+(a.node===range.startContainer?range.startOffset:0)
  const end=b.start+(b.node===range.endContainer?range.endOffset:b.node.length)
  const exact=full.slice(start,end).trim(),normalize=s=>s.replace(/\s+/g,'')
  if(!exact||normalize(exact)!==normalize(sel.toString()))return error('所选内容跨越不可提取的区域，请重新选择一段完整正文。')
  if(Array.from(exact).length>600)return error('每段最多 600 字，请缩小选区。')
  const pos=full.indexOf(exact,start)
  return {selection:{exact,start:pos,end:pos+exact.length,
    prefix:Array.from(full.slice(Math.max(0,pos-135),pos)).slice(-64).join(''),
    suffix:Array.from(full.slice(pos+exact.length,pos+exact.length+135)).slice(0,64).join('')}}
})
