'use strict'
;(()=>{
const api=window.desk
const $=id=>document.getElementById(id)
const all=query=>Array.from(document.querySelectorAll(query))
const value=id=>$(id).value.trim()
const show=(id,flag=true)=>{$(id).hidden=!flag}
const text=(id,v)=>{$(id).textContent=v}
const make=(tag,label,style)=>{
  const element=document.createElement(tag)
  if(label!=null)element.textContent=label
  if(style)element.className=style
  return element
}
const button=(label,action,style)=>{
  const el=make('button',label,style)
  el.type='button';el.onclick=run(action)
  return el
}
const click=(id,action)=>{$(id).onclick=run(action)}
const submit=(id,action)=>{$(id).onsubmit=run(async ev=>{ev.preventDefault();await action()})}
const run=fn=>async(...args)=>{try{await fn(...args)}catch(err){notice(err.message || '操作失败，请重试。')}}
let timer,pulse,busy=false,started=0,info,brand,chosen='',connections=[],country='CN',countryItems=[]
let entries=[],local=[],states=[],queries=[],checked=new Set(),filter='',profiles=false,includeExcluded=false,selectedID=''
let taskType='general',owner='',planNumber=0,progressive=false,reviewID=''
let collection={rows:[],dirty:false},report=null,initial=true
const measurement=()=>{
  const r=$('preview').getBoundingClientRect()
  return {x:r.left,y:r.top,width:r.width,height:r.height}
}
const modalOpen=()=>!!document.querySelector('dialog[open]:not(.docked)')
const resize=()=>{if(selectedID)api.bounds(modalOpen()||$('results').hidden?{}:measurement()).catch(()=>{})}
function notice(note) {
  clearTimeout(timer)
  const top=all('dialog[open]').at(-1)||document.body
  top.append($('message'))
  text('message',note);show('message')
  timer=setTimeout(()=>show('message',false),4600)
}
function modal(id) {
  if($(id).open)return
  show('message',false)
  if(selectedID)api.bounds({}).catch(()=>{})
  $(id).showModal()
}
for(const box of all('dialog')) {
  box.addEventListener('close',()=>{
    if(box.contains($('message'))){show('message',false);document.body.append($('message'))}
    requestAnimationFrame(resize)
  })
}
for(const control of all('[data-close]'))control.onclick=()=>control.closest('dialog').close()
function progress(number,caption,estimate=false) {
  $('progress').value=number
  text('percent',(estimate?'预计 ':'')+number+'%')
  if(caption)text('progressNote',caption)
}
async function withProgress(stage,action,caption='正在等待云端服务') {
  if(busy)throw Error('请先停止当前任务。')
  busy=true;started=Date.now();text('stage',stage)
  modal('busy');progress(2,caption,true)
  pulse=setInterval(()=>progress(Math.min(94,Math.floor(4+91*(1-Math.exp(-(Date.now()-started)/17000)))),null,true),300)
  try{
    const answer=await action()
    clearInterval(pulse);progress(100,'处理完成')
    await new Promise(r=>setTimeout(r,180))
    return answer
  } finally {
    clearInterval(pulse);busy=false;$('busy').close();$('busy').classList.remove('docked')
  }
}
click('stop',()=>api.cancel())
$('busy').oncancel=ev=>{ev.preventDefault();api.cancel()}
const words=()=>[value('keyword'),...($('moreWords').hidden?[]:[value('word2'),value('word3')])]
const current=()=>connections.find(ai=>ai.id===chosen)
function begin(){
  const point=!$('results').hidden
  document.body.classList.toggle('reading',point)
  show('options',!point);$('expand').setAttribute('aria-expanded','false')
  document.querySelector('main').scrollTop=0
}
function hideViewer(){
  selectedID='';$('extract').disabled=true;$('article').disabled=true;$('external').disabled=true;text('previewURL','网页预览')
  $('previewHint').querySelector('h2').textContent='从左侧选择一条结果'
  api.hide().catch(()=>{})
}
function collapse(id,control,forced){
  const visible=forced===undefined?$(id).hidden:forced
  show(id,visible);$(control).setAttribute('aria-expanded',String(visible));resize()
}
function resetSuggestion(){show('suggestion',false);show('sendNote',false);$('qualifier').value=''}
click('clearSuggestion',resetSuggestion)
click('related',()=>{collapse('moreWords','related');resetSuggestion();if(!$('moreWords').hidden)$('word2').focus()})
click('expand',()=>collapse('options','expand'))
click('toggleClues',()=>collapse('clues','toggleClues'))
$('phoneConsent').onchange=run(async()=>{
  const allowed=$('phoneConsent').checked
  $('prefix').disabled=$('phone').disabled=!allowed
  $('phone').placeholder=allowed?'电话号码（仅本机比对）':'同意协议后可比对号码'
  if(!allowed){
    $('phone').value=''
    $('countryFilter').value=''
    selectCountry('CN')
    const revised=await api.forgetPhone()
    if(revised&&revised.length===entries.length&&revised.every(row=>entries.some(old=>row.id===old.id))){
      entries=revised
      drawRows()
    }
  }
})
for(const id of ['keyword','word2','word3','direction'])$(id).oninput=resetSuggestion
$('direction').onkeydown=ev=>{
  if(ev.key==='Enter'&&!ev.shiftKey&&!ev.isComposing) {ev.preventDefault();$('searchForm').requestSubmit()}
}
click('home',()=>{
  hideViewer();show('results',false);begin()
  $('keyword').focus();$('keyword').select()
})
click('back',async()=>present(await api.history('back'),true))
click('forward',async()=>present(await api.history('forward'),true))
click('guide',()=>modal('help'))
click('settings',()=>modal('prefs'))
click('refine',async()=>{
  if(!current())return aiHub()
  if(!value('direction'))throw Error('请先写下要查的方向。')
  const qualifier=await withProgress('提炼检索词',()=>api.suggest({words:words(),direction:value('direction')}))
  if(!qualifier)return
  $('qualifier').value=qualifier;show('suggestion');show('sendNote');$('qualifier').focus()
})
function queryInput(){
  return {words:words(),task:taskType,scope:owner,direction:value('direction'),qualifier:value('qualifier'),
    exact:$('exact').checked,engines:all('#engines input:checked').map(el=>el.value),
    clues:{phoneConsent:$('phoneConsent').checked,phone:$('phoneConsent').checked?value('phone'):'',
      country:info.codes[country],place:value('place'),organization:value('organization'),exclude:value('exclude')}}
}
click('studio',()=>api.studio(''))
click('privacy',()=>api.studio('privacy'))
click('scholar',()=>api.studio('scholar'))
click('projects',()=>api.studio('manage'))
click('extract',()=>api.studio('selection'))
click('article',()=>api.studio('body'))
function planInput(){
  const base=queryInput()
  const planned=['term1','term2','term3'].map(value).filter(Boolean)
  return {...base,task:value('subject'),scope:value('scope'),words:planned,
    qualifier:planned.join()===words().filter(Boolean).join()?base.qualifier:'',
    engines:all('#planSources input:checked').map(el=>el.value)}
}
async function updatePlan(){
  const n=++planNumber,inputs=planInput()
  $('applyPlan').disabled=true
  try{
    const list=await api.plan(inputs)
    if(n!==planNumber)return
    for(const id of all('#engines input').map(el=>el.value)){
      const item=list.find(v=>v.engine===id)
      text('plan-'+id,item?item.words.join('　·　'):'不发送')
    }
    text('planNote',(inputs.engines.includes('google')?'Google 在应用右侧打开官方结果页。':'')+'只按上表发送。已连接的个人服务也会查询原关键词。')
    $('applyPlan').disabled=!list.length
  }catch(err){if(n===planNumber)text('planNote',err.message)}
}
click('plan',async()=>{
  $('subject').value=taskType;$('scope').value=owner
  const terms=words()
  for(const [i,id] of ['term1','term2','term3'].entries())$(id).value=terms[i]||''
  const list=$('planSources');list.replaceChildren()
  for(const el of all('#engines input')){
    const label=make('label'),check=el.cloneNode(true)
    check.checked=el.checked
    const output=make('small');output.id='plan-'+el.value
    label.append(check,make('span',info.names[el.value]),output);list.append(label)
  }
  modal('planDialog');await updatePlan()
})
$('planDialog').oninput=updatePlan
click('applyPlan',()=>{
  const input=planInput()
  if(words().filter(Boolean).join()!==input.words.join())resetSuggestion()
  for(const [i,id] of ['keyword','word2','word3'].entries())$(id).value=input.words[i]||''
  collapse('moreWords','related',input.words.length>1)
  for(const el of all('#engines input'))el.checked=input.engines.includes(el.value)
  taskType=input.task;owner=input.scope;text('taskName',$('subject').selectedOptions[0].textContent)
  $('planDialog').close();$('searchForm').requestSubmit()
})
submit('searchForm',async()=>{
  const options=queryInput()
  if(busy)return
  progressive=false
  const data=await withProgress('正在搜索',()=>api.search(options),'正在查询所选来源')
  present(data,false,progressive);progressive=false
  if(current()?.automatic && entries.some(row=>!row.excluded&&!row.direct&&!row.browserOnly))await analyze(true)
})
function present(data,history=false,preserve=false) {
  if(!preserve){
    hideViewer();checked.clear();filter='';profiles=false;includeExcluded=false
  }
  show('results');begin()
  entries=data.rows;local=data.privateRows;states=data.status;queries=data.words
  if(preserve)checked=new Set([...checked].filter(id=>entries.some(item=>item.id===id)))
  $('back').disabled=!data.back;$('forward').disabled=!data.forward
  if(history){
    for(const [i,id] of ['keyword','word2','word3'].entries())$(id).value=queries[i]||''
    collapse('moreWords','related',queries.length>1)
    resetSuggestion()
  }
  drawRows()
  const auto=entries.find(row=>row.browserOnly||row.direct)
  if(auto&&!history&&!selectedID)run(()=>preview(auto))()
}
function visible(){
  return entries.filter(item=>(!filter||item.words.includes(filter))&&(!profiles||!!item.profile)&&(includeExcluded||!item.excluded))
}
function drawRows() {
  const hits=$('hits')
  const showing=visible()
  hits.replaceChildren()
  const choices=queries.length>1?['',...queries]:['']
  $('filters').replaceChildren(...choices.map(term=>{
    const count=entries.filter(r=>(!term||r.words.includes(term)) && (includeExcluded||!r.excluded) && (!profiles||r.profile)).length
    return button((term.length>14?term.slice(0,13)+'…':term||'全部')+' '+count,()=>{filter=term;drawRows()},term===filter?'selected':'')
  }))
  $('profiles').classList.toggle('selected',profiles)
  $('all').classList.toggle('selected',includeExcluded)
  text('all',includeExcluded?'隐藏排除项':'显示全部')
  const failed=states.filter(s=>!s.ok).length
  text('sourceInfo',failed?'来源异常 '+failed:'来源状态')
  if(selectedID && !showing.some(r=>r.id===selectedID))hideViewer()
  if(!showing.length){
    const none=make('div',null,'empty')
    none.append(make('h3',entries.length?'当前筛选下没有结果':failed?'部分来源暂时不可用':'没有公开匹配'),
      make('p',entries.length?'试试「显示全部」或关闭仅主页。':'查看来源状态，或精简关键词后重试。'))
    hits.append(none)
  }
  for(const row of showing) {
    const line=make('section',null,'hit')
    line.dataset.id=row.id;line.classList.toggle('active',row.id===selectedID)
    const check=make('input');check.type='checkbox';check.disabled=!!row.browserOnly;check.checked=checked.has(row.id)
    check.setAttribute('aria-label','选取 '+row.title)
    check.onchange=()=>{if(check.checked)checked.add(row.id);else checked.delete(row.id);updateActions()}
    const content=make('div')
    const title=button(row.title,()=>preview(row),'rowTitle')
    const tag=[row.profile?'Sherlock · '+row.profile:row.kind,row.engines.map(e=>info.names[e]).join(' / ')].filter(Boolean).join('　')
    content.append(title,make('small',tag||'公开网页','tag'))
    if(row.reasons?.length&&!row.browserOnly)content.append(make('small',row.reasons.join(' · '),'rank'))
    if(row.snippet)content.append(make('p',row.snippet))
    content.append(make('small',new URL(row.url).hostname+(row.localMatches?'　匹配 '+row.localMatches+' 条本机线索':'')))
    line.append(check,content);hits.append(line)
  }
  for(const entry of local){
    const note=make('div',null,'private')
    note.append(make('small',entry.source+' · 仅本机显示','gold'),make('h3',entry.title),make('p',entry.snippet));hits.append(note)
  }
  updateActions()
}
function updateActions() {
  const n=checked.size
  $('collect').disabled=!n
  $('analysis').disabled=!(n?entries.filter(r=>checked.has(r.id)):visible()).some(r=>!r.direct&&!r.browserOnly)
  $('collect').lastChild.textContent=n?'加入清单 '+n:'加入清单'
  $('analysis').title='分析勾选项，未勾选时分析可见的公开结果'
}
click('profiles',()=>{profiles=!profiles;drawRows()})
click('all',()=>{includeExcluded=!includeExcluded;drawRows()})
click('connectionDetails',()=>{$('statusDialog').close();return api.studio('connections')})
click('sourceInfo',()=>{
  $('statuses').replaceChildren(...states.map(s=>make('p',s.source+' · '+s.word+'　'+s.message,s.ok?'':'gold')))
  if(!states.length)text('statuses','当前直接预览网址，未请求搜索服务。')
  show('retry',states.some(o=>!o.private&&!o.extra&&!o.ok&&o.retryable===true))
  show('supplement',states.some(o=>['bing','duck','baidu','so'].includes(o.engine)))
  show('repositorySearch',states.some(o=>o.engine==='github')&&!entries.some(r=>r.kind==='公开仓库'))
  modal('statusDialog')
})
async function supplement(mode,repository=false) {
  $('statusDialog').close()
  const choices=new Set(checked)
  const data=await withProgress('补充检索',()=>api.retry({mode,repository}),'保留已选资料')
  if(!data)return
  present(data,true)
  checked=choices;drawRows()
}
click('retry',()=>supplement('failed'))
click('supplement',()=>supplement('extra'))
click('repositorySearch',()=>supplement('extra',true))
async function preview(row) {
  selectedID=row.id
  for(const el of all('.hit'))el.classList.toggle('active',el.dataset.id===row.id)
  $('article').disabled=$('extract').disabled=!!row.direct||!row.engines.length
  $('external').disabled=false;text('previewURL',row.url)
  $('previewHint').querySelector('h2').textContent='正在打开原网页…'
  await api.preview({id:row.id,rect:measurement()})
}
click('external',()=>api.openPage(selectedID))
new ResizeObserver(resize).observe($('preview'))
window.addEventListener('resize',resize)

const services=[
  ['openai','ChatGPT','OpenAI API','在 OpenAI 开发者平台创建项目密钥，使用支持 Chat Completions 的模型 ID。'],
  ['gemini','Gemini','Antigravity CLI 或 API','在 Google AI Studio 登录 Google 账号，创建 API 密钥，填写该项目有权限使用的文本模型 ID。'],
  ['qwen','千问','阿里云百炼','在阿里云百炼找到工作空间，核对地域，复制该空间的密钥与千问模型 ID。'],
  ['doubao','豆包','火山方舟 API','在火山方舟北京区开通模型，复制 API 密钥与模型 ID 或 ep- 开头的推理接入点 ID。'],
  ['deepseek','DeepSeek','Harness 或 API','登录 DeepSeek 开放平台，核对余额，创建 API 密钥并填写模型 ID。聊天账号和 API 额度可能分开。'],
  ['custom','其他服务','兼容 Chat Completions','只填写自己信任的 HTTPS 服务。密钥和请求将发往你填写的地址，请先核对域名。']
]
function aiHub(){
  if(!$('aiDialog').open)modal('aiDialog')
  show('choice');show('setup',false);show('connected',false)
  text('welcome',initial?'欢迎使用雾灯查':'接入云端 AI')
  text('skip',initial&&!connections.length?'暂不接入，直接搜索':'完成')
  $('aiForm').reset();$('apiKey').value='';drawConnections()
}
function setup(key) {
  brand=key
  show('choice',false);show('connected',false);show('setup')
  show('geminiModes',brand==='gemini')
  show('baseRow',brand==='custom');show('workspaceRow',brand==='qwen')
  show('harnessOption',brand==='deepseek'&&info.harness)
  $('harness').checked=brand==='deepseek'&&info.harness
  $('model').value=brand==='deepseek'?'deepseek-flash':''
  credentials(brand==='gemini')
}
let statusRequest=0
const usesAntigravity=()=>brand==='gemini'&&$('antigravityMode').getAttribute('aria-pressed')==='true'
async function detectAntigravity(){
  const request=++statusRequest
  const status=label=>text('antigravityStatus',label)
  status('正在检测 Antigravity CLI…')
  text('serviceHelp','安装后在 PowerShell 运行 agy login，按提示登录 Google 账号，再点「重新检测」。')
  $('recheckAntigravity').disabled=true
  $('verifyAI').disabled=true
  try{
    const check=await api.antigravityStatus()
    if(request!==statusRequest)return
    if(!check.installed)status('未找到 Antigravity CLI')
    else if(!check.compatible)status('请更新 Antigravity CLI')
    else if(!check.loggedIn)status('请登录 Antigravity CLI')
    else{
      status('已登录 Antigravity CLI')
      text('serviceHelp','可直接点击「验证并连接」，无需输入 API 密钥。')
      $('verifyAI').disabled=false
    }
  }catch{
    if(request===statusRequest)status('检测失败，请重试或改用 Gemini API')
  }finally{
    if(request===statusRequest)$('recheckAntigravity').disabled=false
  }
}
function credentials(cli=false) {
  ++statusRequest
  const use=$('harness').checked
  const service=services.find(s=>s[0]===brand)
  $('serviceTitle').replaceChildren(window.serviceMark(cli?'antigravity':brand),service[1])
  $('antigravityMode').setAttribute('aria-pressed',String(cli))
  $('geminiAPIMode').setAttribute('aria-pressed',String(!cli))
  show('antigravityCheck',cli);show('antigravityNote',cli)
  $('verifyAI').disabled=false
  $('apiKey').value=''
  show('credentials',!use&&!cli)
  show('portal',brand!=='custom')
  if(cli){
    $('portal').lastChild.textContent='官方安装与登录说明'
    return detectAntigravity()
  }
  text('serviceHelp',use?'打开 DeepSeek Harness，按官方提示授权并选中云端模型。再回来验证，只读调用无需终端。若当前工具不可用，请取消上方勾选并使用 API。':service[3])
  $('portal').lastChild.textContent=use?'打开 DeepSeek Harness':'打开官方控制台'
}
$('harness').onchange=()=>credentials()
click('antigravityMode',()=>{if(!usesAntigravity())return credentials(true)})
click('geminiAPIMode',()=>{if(usesAntigravity())return credentials()})
click('recheckAntigravity',detectAntigravity)
click('portal',()=>$('harness').checked?api.openHarness():api.portal(usesAntigravity()?'antigravity':brand))
click('connect',aiHub);click('pickAgain',aiHub);click('addAI',aiHub)
click('skip',()=>$('aiDialog').close());click('doneAI',()=>$('aiDialog').close())
$('aiDialog').addEventListener('close',()=>{
  $('apiKey').value=''
  if(initial){initial=false;api.agree().catch(()=>{})}
  $('keyword').focus()
})
submit('aiForm',async()=>{
  if($('verifyAI').disabled)return
  const input=usesAntigravity()?{brand:'antigravity'}:$('harness').checked?{brand:'harness'}:
    {brand,model:value('model'),key:value('apiKey'),base:value('base'),workspace:value('workspace'),region:value('region')}
  $('apiKey').value=''
  const next=await withProgress('验证 '+services.find(s=>s[0]===brand)[1],()=>api.verify(input),'正在核对服务回复')
  chosen=next.id;connections=next.list
  show('setup',false);show('connected')
  text('successLabel','已连接 '+current().label)
  drawConnections()
})
function drawConnections() {
  const list=$('activeAI')
  list.replaceChildren(new Option('本次不用 AI',''))
  for(const ai of connections)list.add(new Option(ai.label+(ai.automatic?' · 自动':''),ai.id))
  list.value=chosen;show('activeAI',connections.length>0)
  $('auto').checked=!!current()?.automatic
  $('connectedList').replaceChildren()
  for(const ai of connections){
    const row=make('div',null,'row')
    row.append(make('span',ai.label),button(chosen===ai.id?'已选中':'使用',async()=>{if(chosen!==ai.id)await choose(ai.id)}))
    if(chosen===ai.id)row.append(button(ai.automatic?'关闭自动分析':'启用自动分析',()=>authorize(!ai.automatic)))
    row.append(button('断开',async()=>{connections=await api.disconnect(ai.id);if(chosen===ai.id)chosen='';drawConnections()}))
    $('connectedList').append(row)
  }
}
async function choose(id){connections=await api.select(id);chosen=id;drawConnections()}
async function authorize(allow){connections=await api.automatic(allow);drawConnections()}
$('activeAI').onchange=run(()=>choose(value('activeAI')))
$('auto').onchange=run(()=>authorize($('auto').checked))
async function analyze(automatic) {
  if(!current())return aiHub()
  const ids=checked.size?[...checked]:visible().map(row=>row.id)
  const generated=await withProgress('正在分析公开结果',()=>api.report({automatic,ids}),'正在等待 '+current().label)
  if(!generated)return
  report=generated;show('previousReport')
  if(automatic)notice('报告已生成，点击「查看报告」核对来源。')
  else showReport()
}
function showReport(){
  if(!report)return
  text('provider',report.provider+'　'+new Date(report.created).toLocaleString('zh-CN'))
  text('reportBody',report.body)
  $('references').replaceChildren(make('h3','公开来源'))
  if(report.warning)$('references').prepend(make('p',report.warning,'gold'))
  for(const item of report.items)$('references').append(make('p','['+item.number+'] '+item.title+'　'+item.source+'\n'+item.url))
  modal('reportDialog')
}
click('analysis',()=>analyze(false));click('previousReport',showReport)
click('export',async()=>{if(await api.exportDoc())notice('Word 报告已保存。')})

function updateLibrary(data){
  if(!data)return
  collection=data
  text('count',(data.rows.length?String(data.rows.length):'')+(data.dirty?' *':''))
  if($('listDialog').open)drawLibrary()
}
function drawLibrary(){
  const filter=value('filterList').toLowerCase()
  const filtered=collection.rows.filter(r=>[r.title,r.url,r.review].join(' ').toLowerCase().includes(filter))
  const box=$('records')
  box.replaceChildren()
  if(!filtered.length)box.append(make('p',filter?'没有匹配项。':'在结果中勾选条目，再点「加入清单」。'))
  for(const row of filtered.slice(0,500)){
    const el=make('div',null,'row')
    const link=button(row.title,()=>api.openPage(row.id));link.title='在浏览器查看 '+row.url
    const status=make('select');status.setAttribute('aria-label','核对状态')
    for(const name of ['待核对','相关','无关','不确定'])status.add(new Option(name,name))
    status.value=row.review;status.onchange=run(async()=>updateLibrary(await api.mark({id:row.id,review:status.value})))
    el.append(link,status,button('移出',async()=>updateLibrary(await api.remove(row.id))))
    box.append(el)
  }
  if(filtered.length>500)box.append(make('p','这里只显示前 500 条，请缩小筛选范围。导出包含所有记录。'))
  $('saveList').disabled=!collection.rows.length
}
click('collect',async()=>{
  const before=collection.rows.length
  updateLibrary(await api.library({add:[...checked]}));notice('已加入 '+(collection.rows.length-before)+' 条，重复项已合并。')
})
click('list',async()=>{updateLibrary(await api.library());drawLibrary();modal('listDialog')})
$('filterList').oninput=drawLibrary
click('saveList',async()=>{updateLibrary(await api.save());if(!collection.dirty)notice('已保存全部记录。')})
click('import',async()=>{
  const data=await api.importList()
  if(data){updateLibrary(data);drawLibrary();modal('listDialog');notice('已导入 '+data.added+' 条新记录。')}
})
click('paste',()=>modal('pasteDialog'))
click('pasteAdd',async()=>{
  if(!value('links'))throw Error('请提供至少一条 HTTPS 链接。')
  const data=await api.importList({text:value('links')})
  updateLibrary(data);$('links').value='';$('pasteDialog').close();drawLibrary();modal('listDialog')
})

const extras=[['khoj','Khoj · 个人知识库'],['monica','Monica · 通讯录'],['presidio','Presidio · 公开摘要脱敏']]
function buildServices(){
  for(const [key,title] of extras){
    const block=make('details');block.append(make('summary',title))
    const field=(id,caption,type,placeholder)=>{
      const el=make('input');el.id=id;el.type=type;el.placeholder=placeholder||''
      const label=make('label',caption)
      if(type==='checkbox')label.prepend(el);else label.append(el)
      block.append(label)
    }
    field(key+'On','本次运行启用','checkbox')
    field(key+'Host','服务地址','text','HTTPS 地址或本机回环地址')
    field(key+'Key','令牌'+(key==='monica'?'':'（可选）'),'password')
    if(key==='monica')field('vault','资料库 ID','text')
    if(key==='presidio'){
      const language=make('select');language.id='language'
      language.add(new Option('英语','en'));language.add(new Option('中文','zh'));block.append(language)
    }
    $('services').append(block)
  }
}
submit('config',async()=>{
  const input={alex:value('alexKey')}
  for(const [key] of extras) input[key]={enabled:$(key+'On').checked,origin:value(key+'Host'),token:value(key+'Key'),vault:value('vault'),language:value('language')}
  const flags=await api.configure(input)
  $('prefs').close()
  text('homeNote',flags.hasPrivate?'已启用私人来源 · 只有公开结果用于 AI 报告':'Sherlock 优先匹配主页　·　回车搜索所选来源')
  notice(flags.redacting?'已启用 Presidio，脱敏失败时分析会停止。':'已应用检索设置。')
})
function flag(code) {
  const el=make('img')
  el.src='assets/flags/'+code.toLowerCase()+'.svg';el.alt=code;el.onerror=()=>el.remove()
  return el
}
function selectCountry(code) {
  country=code
  $('prefix').replaceChildren(flag(code),make('span',code+' +'+info.codes[code]))
}
function countries(){
  const q=value('countryFilter').toLowerCase()
  const list=$('countryList')
  list.replaceChildren()
  for(const [code,name,dial] of countryItems){
    if(![code,name,'+'+dial].join(' ').toLowerCase().includes(q))continue
    const b=button('',()=>{selectCountry(code);$('countries').close();$('phone').focus()})
    b.append(flag(code),make('span',name),make('small',code+'　+'+dial))
    list.append(b)
  }
  if(!list.children.length)list.append(make('p','未找到该地区或区号，请换一个关键词。'))
}
click('prefix',()=>{$('countryFilter').value='';countries();modal('countries');$('countryFilter').focus()})
$('countryFilter').oninput=countries
click('feedback',()=>modal('feedbackDialog'))
click('exportFeedback',async()=>{if(await api.feedback(value('feedbackText')))notice('已导出反馈文件，没有对外发送。')})
async function update(){
  modal('updateDialog');show('install',false);show('downloadProgress',false)
  text('updateStatus','正在检查 GitHub 稳定版…')
  try{
    const next=await api.update()
    text('updateStatus',next.available?'可更新至 '+next.version+' · '+(next.size/1048576).toFixed(1)+' MB':'当前已是最新版本。')
    show('install',next.available)
  } catch(err){text('updateStatus',err.message)}
}
click('quickUpdate',update);click('update',update);click('releases',()=>api.releases())
click('install',async()=>{
  $('install').disabled=true;show('downloadProgress');$('downloadProgress').value=0
  text('updateStatus','正在下载 Windows 安装包…')
  try{if(!await api.install())text('updateStatus','已取消安装，当前版本保持不变。')}
  catch(err){text('updateStatus',err.message)}
  finally{$('install').disabled=false;show('downloadProgress',false)}
})
click('closeUpdate',()=>$('updateDialog').close())
$('updateDialog').addEventListener('close',()=>api.cancel().catch(()=>{}))
async function approveMaterial(consent){
  if(!reviewID)return
  const id=reviewID;reviewID=''
  $('reviewDialog').close();$('reviewMaterial').replaceChildren()
  await api.approveReport({id,consent})
}
click('cancelReport',()=>approveMaterial(false))
click('confirmReport',()=>approveMaterial(true))
$('reviewDialog').oncancel=ev=>{ev.preventDefault();run(()=>approveMaterial(false))()}
api.listen(event=>{
  if(event.type==='review'){
    reviewID=event.id
    text('reviewService',event.label+'　·　'+event.material.length+' 条公开摘要')
    $('reviewMaterial').replaceChildren(...event.material.map(row=>{
      const item=make('section')
      item.append(make('b','['+row.number+'] '+row.title),make('small','　'+row.source),make('p',row.snippet))
      return item
    }))
    modal('reviewDialog')
  }else if(event.type==='restore'){
    progressive=false
    if(event.data)present(event.data,true)
    else{hideViewer();show('results',false);begin()}
  }else if(event.type==='search'){
    if(event.rows?.length&&event.words){
      if(!progressive){
        progressive=true
        hideViewer();checked.clear();filter='';profiles=false;includeExcluded=false
        if($('results').hidden){show('results');begin()}
      }
      entries=event.rows;states=event.status;queries=event.words;local=[];drawRows()
      if($('busy').open&&!$('busy').classList.contains('docked')){
        $('busy').close();$('busy').classList.add('docked');$('busy').show()
      }
    }
    clearInterval(pulse);progress(Math.round(96*event.done/event.total),event.source+' 已响应　'+event.done+' / '+event.total)
  } else if(event.type==='revisit'){
    present(event.data,true);run(()=>preview(entries[0]))()
  } else if(event.type==='research'){
    text('studio',event.alerts?'研究工作台 · '+event.alerts+' 条提醒':'研究工作台')
    text('homeNote',event.name?'当前项目　'+event.name:'从零散线索中，找到值得相信的出处。')
  } else if(event.type==='projectError')notice('无法读取本机项目，请检查文件。')
  else if(event.type==='download'){
    $('downloadProgress').value=event.percent
    text('updateStatus',event.percent>=100?'正在校验 SHA-256…':'已下载 '+event.percent+'%')
  } else if(event.type==='loaded' && event.id===selectedID) text('previewURL',event.url)
  else if(event.type==='unavailable'&&event.id===selectedID)$('previewHint').querySelector('h2').textContent='网页加载失败，可在浏览器中打开'
  else if(event.type==='key' && !modalOpen()){
    if(event.key==='u')$('quickUpdate').click()
    if(event.key==='l'){$('keyword').focus();$('keyword').select()}
    if(event.key===',')$('connect').click()
    if(event.key==='s'&&collection.rows.length)$('saveList').click()
  }
})
async function start(){
  info=await api.start()
  text('version','雾灯查 '+info.version)
  text('installed','雾灯查 '+info.version+' · Windows x64')
  const display=new Intl.DisplayNames('zh-Hans',{type:'region'})
  const priority=['CN','HK','MO','TW','US','GB','CA','SG','JP','KR','AU']
  const order=c=>priority.includes(c)?priority.indexOf(c):priority.length
  countryItems=Object.entries(info.codes).map(([k,v])=>[k,display.of(k)||k,v]).sort((a,b)=>order(a[0])-order(b[0])||a[1].localeCompare(b[1],'zh'))
  selectCountry('CN')
  for(const id of [...info.defaultSources,'github','google']){
    const name=info.names[id]
    const label=make('label',name),check=make('input');check.type='checkbox';check.value=id;check.checked=info.defaultSources.includes(id)
    label.prepend(check);$('engines').append(label)
  }
  for(const [key,title,detail] of services){
    const el=button('',()=>setup(key));el.dataset.brand=key
    el.append(window.serviceMark(key),make('strong',title),make('small',detail))
    $('brands').append(el)
  }
  buildServices()
  initial=info.first
  if(initial)aiHub()
  else $('keyword').focus()
}
run(start)()
})()
