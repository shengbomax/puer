/* Project session in the privileged process only. Native code supplies SQLite
 * storage, file pickers, optional network requests and the provider identity. */
'use strict'
const ResearchDesk=(()=>{
  function create(core,store,word){
    let project=core.fresh(),capture=null,transfer=null,batch=null,revision=0
    let results=null,started=''
    // The desktop renderer can select a result, never submit metadata as a trusted hit.
    const scholar=()=>typeof ResearchScholar!=='undefined'?ResearchScholar:require('./ResearchScholar.js')
    let stream=null,general=[],personal=null
    const identity=()=>personal??=(typeof ResearchPersonal!=='undefined'?ResearchPersonal:require('./ResearchPersonal.js')).session()
    const diagnostics=()=>typeof ResearchDiagnostic!=='undefined'?ResearchDiagnostic:require('./ResearchDiagnostic.js')
    const academic=()=>stream??=scholar().session()
    function snapshot(value){
      const added=results?.token===value.token?results.added:new Map()
      results={...value,added}
      return value
    }
    const clone=v=>JSON.parse(JSON.stringify(v))
    const insist=(condition,message)=>{if(!condition)throw Error(message)}
    function finish(p){
      core.validate(p)
      if(p.id){
        const body=JSON.stringify(p)
        insist(body.length<=8000000,'项目过大，请另存或分项目整理。')
        store({action:'put',id:p.id,body})
      }
      project=p
      batch=null
      revision++
    }
    function read(id,previous=false){
      insist(id,'请选择本机项目。')
      const p=JSON.parse(store({action:'get',id,previous}))
      insist(p.id===id,'项目标识有误。')
      return core.restore(p)
    }
    function projects(archived=false){
      return store({action:'all',archived}).map(row=>{
        try{
          const p=core.validate(JSON.parse(row.body))
          return p.id===project.id&&!archived?project:p
        }catch{return {id:row.id,broken:true,name:'项目损坏 · 可尝试恢复上一版'}}
      })
    }
    function change(op,data){
      const p=clone(project)
      const result=core.apply(p,op,data)
      p.updated=new Date().toISOString()
      finish(p)
      return result
    }
    function replace(p,d){
      insist(project.id||d.discard===true||!project.sources.length&&!project.rounds.length&&!project.claims.length,'切换前请确认已保存临时内容。')
      project=p
      capture=null;transfer=null;batch=null;stream?.clear();results=null;general=[];revision++
      return true
    }
    function view(){
      return {...core.apply(project,'_view'),revision,capture,projects:projects().map(p=>p.broken?p:core.summary(p))}
    }
    function search(d){
      const contains=(text,key)=>!key||String(text).toLocaleLowerCase().includes(String(key).trim().toLocaleLowerCase())
      let results=[]
      for(const p of projects().filter(p=>!p.broken)){
        if(d.project&&p.id!==d.project)continue
        for(const s of p.sources){
          if((d.state&&s.review!==d.state)||!contains(s.site,d.site)||d.date&&s.created.slice(0,10)!==d.date)continue
          const excerpts=p.quotes.filter(q=>q.source===s.id).map(q=>q.exact)
          const names=p.relations.filter(r=>r.source===s.id&&r.status!=='已撤销').map(r=>r.from+' '+r.to)
          if(!contains(names.join(' ')+' '+s.url+' '+s.title,d.org)||!contains([s.title,s.url,s.note,s.snippet,...excerpts,...names].join(' '),d.keyword))continue
          results.push({project:p.id,name:p.name,id:s.id,title:s.title,url:s.url,review:s.review,when:s.created,note:s.note,excerpts:excerpts.length})
          if(results.length>=150)return results
        }
      }
      return results
    }
    function desktop(action,d={}){
      if(core.editable.includes(action))return change(action,d)
      switch(action){
        case 'view':return view()
        case 'preview':return core.apply(project,'preview',d)
        case 'new':return replace(core.fresh(),d)
        case 'open':return replace(read(d.id),d)
        case 'recover':{
          const p=read(d.id,true)
          core.apply(p,'_identify',{id:store({action:'uuid'}),asCopy:true})
          p.name+=' · 已恢复'
          replace(p,d);finish(p);return true
        }
        case 'save':{
          const p=clone(project)
          core.apply(p,'title',d)
          if(!p.id||d.asCopy)core.apply(p,'_identify',{id:store({action:'uuid'}),asCopy:d.asCopy})
          p.updated=new Date().toISOString()
          finish(p)
          return p.id
        }
        case 'dependencies':return projects().filter(p=>!p.broken&&p.id!==d.id).flatMap(p=>p.imports
          .filter(v=>v.project===d.id).map(v=>({name:p.name,source:v.source,local:v.local})))
        case 'archived':return projects(true).map(p=>p.broken?p:core.summary(p))
        case 'archiveProject':case 'restoreProject':{
          insist(d.confirmed===true&&d.id&&d.id!==project.id,'请先切换到其他项目并确认操作。')
          const archive=action==='archiveProject'
          store({action:'archive',id:d.id,archived:archive})
          return true
        }
        case 'library':return search(d)
        case 'reuse':return change('_reuse',{other:read(d.project),source:d.source})
        case 'importNow':{
          insist(transfer&&transfer.rev===revision&&d.confirmed===true,'请重新预览导入内容。')
          if(transfer.kind==='csv'){
            const count=change('_csv',{text:transfer.text})
            transfer=null;return count
          }
          return replace(transfer.p,d)
        }
        case 'cancel':capture=null;batch=null;transfer=null;return true
        case 'extract':{
          insist(capture&&capture.text,'本页正文已关闭。')
          return core.excerpt(capture.text,d.start,d.end)
        }
        default:throw Error('不支持此操作。')
      }
    }
    // Only the trusted native account window can submit a public snapshot. No project
    // data is an input to the account API. Use the same release/claim rules as local watches.
    function accountReview(data) {
      const {repo,releases,original}=data
      insist(typeof repo==='string'&&/^[a-z0-9-]{1,39}\/[a-z0-9_.-]{1,100}$/.test(repo)
        &&Array.isArray(releases)&&releases.length<=100,'版本记录不可用，请重新检查。')
      const demo=repo==='example/training-notes'
      const url='https://github.com/'+repo
      insist(core.identity(url)===url,'仓库地址有误。')
      const matches=p=>p.sources.find(s=>s.key===url&&s.origin==='public')
      const linked=p=>p.subscriptions.find(s=>s.accountReview===true&&s.state==='监测中'&&s.source===matches(p)?.id)
      // Prefer the already-linked project. Link a matching active project only on explicit review.
      const target=projects().filter(p=>!p.broken).find(linked)
      const local=!demo&&project.id&&matches(project)&&!project.subscriptions.some(s=>
        s.type==='github'&&s.source===matches(project).id&&s.state!=='已取消')
      const next=target?clone(target):local?clone(project):core.fresh()
      insist(project.id||(!project.sources.length&&!project.rounds.length&&!project.claims.length),
        '请先在工作台保存临时研究，再打开复核项目。')
      const apply=(op,d)=>core.apply(next,op,d)
      if(!next.id){
        apply('_identify',{id:store({action:'uuid'})})
        apply('title',{name:demo?'演示 · 离线导出（虚构资料）':'版本复核 · '+repo,
          objective:demo?'用虚构的 v1.0 说明练习核对原句和结论。':'对照正式发布说明，在本机核对原文。'})
        apply('_record',{words:[repo],rows:[{url,title:demo?'演示仓库（虚构资料）':repo,engine:'github'}]})
      }
      const source=matches(next)
      insist(source,'没有可复核的公开仓库。')
      let watch=linked(next)
      const check=rows=>{
        const outcome=apply('_check',{id:watch.id,revision:watch.revision,endpoint:watch.endpoint,status:'ok',releases:rows})
        insist(['baseline','changed','same'].includes(outcome.state),'版本记录无效，未改变项目。')
      }
      if(!watch){
        if(demo){
          const text=original?.[0]?.body
          insist(text==='v1.0 支持离线导出。','演示样例不可用。')
          const quote=apply('_capture',{url,selection:core.excerpt(text,0,text.length)})
          const cid=apply('revise',{text:'【演示】该工具 v1.0 可以离线导出。',links:[{quote,version:1,relation:'支持'}]})
          apply('confirm',{id:cid,rev:1,human:true})
        }
        const id=apply('watch',{type:'github',source:source.id,frequency:'manual',consent:true})
        watch=next.subscriptions.find(s=>s.id===id)
        watch.accountReview=true
        if(Array.isArray(original))check(original)
      }
      check(releases)
      next.updated=new Date().toISOString()
      finish(next)
      capture=null;transfer=null;batch=null;stream?.clear();results=null;general=[]
      return {project:next.id,sub:watch.id}
    }
    function handle(op,d={}){
      if(op==='personalWord')return {parts:word({personal:identity().apply(op,d)})}
      if(op.startsWith('personal'))return identity().apply(op,d)
      switch(op){
        case 'desktop':return desktop(d.action,d.data)
        case 'state':return core.summary(project)
        case 'accountReview':return accountReview(d)
        case 'scholarClear':stream?.clear();results=null;return true
        case 'scholarBegin':results=null;return academic().start(d,d.token)
        case 'scholarTake':return academic().take(d)
        case 'scholarOne':return snapshot(academic().complete(d))
        case 'scholarSnapshot':return snapshot(academic().snapshot(d.token,d.stop===true))
        case 'scholarPlan':
          results=null
          started=new Date().toISOString()
          return scholar().plan(d)
        case 'scholarResults':{
          insist(typeof d.token==='string'&&d.token,'检索已停止。')
          const {papers,statuses}=scholar().combine(d.plan,d.responses)
          const attempts=statuses.map(s=>{
            const r=d.responses.find(v=>v.engine===s.engine)
            return {...s,elapsed:r?.elapsed,perSource:Number.isFinite(r?.elapsed)}
          })
          results={token:d.token,query:d.plan.query,papers,statuses,attempts,started,added:new Map(),ended:new Date().toISOString()}
          return {token:d.token,query:results.query,papers,statuses}
        }
        case 'scholarLink':case 'scholarAdd':{
          insist(results&&results.token===d.token&&Number.isSafeInteger(d.index),'结果已过期，请重新检索。')
          const paper=d.id?results.papers.find(p=>p.id===d.id):results.papers[d.index]
          insist(paper,'结果已过期，请重新检索。')
          if(op==='scholarLink')return paper.url
          if(results.added.has(paper.id))return results.added.get(paper.id)
          const {query,started,ended}=results
          const row=scholar().row(paper,query)
          const attempts=results.attempts.map(a=>({...a,word:query,when:a.when||ended}))
          row.observations.forEach(o=>{o.when=ended})
          const copy=clone(project)
          const [id]=core.apply(copy,'_record',{task:'academic',words:[query],started,attempts,rows:[row]})
          insist(id,'该条目的链接未通过项目安全检查，请直接核对原站。')
          const source=copy.sources.find(s=>s.id===id)
          source.bibliography=[...paper.warnings,paper.citation.replace(/^\[\d+\]\s*/,'')].join(' ').slice(0,2000)
          source.snippet=source.bibliography.slice(0,900)
          copy.updated=new Date().toISOString()
          finish(copy)
          results.added.set(paper.id,id)
          return id
        }
        case 'connections':return {general,academic:diagnostics().clean(results?.attempts)}
        case 'record':
          if(Array.isArray(d.attempts))general=diagnostics().clean(d.attempts).map(r=>({...r,manual:!!d.supplement}))
          return change('_record',d)
        case 'capture':{
          const url=core.cleanLink(d.url)
          insist(core.captureAllowed(d.guard)&&url&&url===core.cleanLink(d.guard.current),'页面已变化或不属于可提取的公开网页，请返回结果重新选取。')
          const source=project.sources.find(s=>s.key===core.identity(url)&&s.origin==='public')
          insist(source,'请在本次检索的公开网页中选取原文。')
          capture={source:source.id,url,nav:d.guard.currentNav,text:d.text||'',selection:d.selection||null}
          return true
        }
        case 'keep':{
          insist(capture&&core.captureAllowed(d.guard)&&capture.nav===d.guard.currentNav&&core.cleanLink(d.guard.current)===capture.url,'页面已变化，请回到原网页重新选取。')
          const selection=capture.selection||core.excerpt(capture.text,d.start,d.end)
          const value=change('_capture',{url:capture.url,selection,replaces:d.replaces})
          capture=null
          return value
        }
        case 'loadFile':{
          transfer=null
          insist(typeof d.text==='string'&&d.text.length<=8000000,'请选择完整的小型项目文件。')
          if(d.csv){
            const info=core.apply(project,'_csvPreview',{text:d.text})
            transfer={text:d.text,rev:revision,kind:'csv'}
            return {kind:'csv',...info}
          }
          const p=core.restore(JSON.parse(d.text.replace(/^\ufeff/,'')),true)
          transfer={p,rev:revision,kind:'json'}
          return {kind:'json',...core.summary(p),reports:p.reports.length,subscriptions:p.subscriptions.length}
        }
        case 'json':return JSON.stringify(core.validate(project))
        case 'word':{
          insist(d.revision==null||d.revision===revision,'项目已变化，请重新预览。')
          const report=core.apply(project,'preview',d)
          insist((report.accepted.length||report.materials.length)&&!report.imported,'请先核对本机资料再生成新报告。')
          return {parts:word(report),revision,name:report.name,when:report.when}
        }
        case 'archive':{
          insist(d.revision===revision,'文档已导出，项目有变化，未写入历史。')
          if(!d.id)return change('_archive',{pending:d.pending}).id
          return d.id
        }
        case 'mask':{
          batch=null
          const items=core.prepare(project,d.ids,d.clues||[])
          batch={items,revision,provider:d.provider,ready:false}
          return items.map(x=>x.text)
        }
        case 'ready':{
          insist(batch&&batch.provider===d.provider&&revision===batch.revision&&!batch.ready&&d.texts?.length===batch.items.length,'连接或原文有变，请重新预览。')
          for(const [i,item] of batch.items.entries()){
            const text=d.texts[i]
            insist(text&&typeof text==='string'&&Array.from(text).length<=600,'脱敏失败，已停止发送。')
            item.text=core.checkedMask(text,d.clues||[])
          }
          batch.ready=true
          return {provider:d.label,count:batch.items.length,prompt:core.prompt(batch.items)}
        }
        case 'send':{
          insist(d.confirmed===true&&batch?.ready&&batch.provider===d.provider&&revision===batch.revision&&!batch.sent,'请重新预览并单独授权本次发送。')
          batch.sent=true
          return core.prompt(batch.items)
        }
        case 'answer':{
          insist(batch?.sent&&batch.provider===d.provider&&revision===batch.revision,'原文或服务已变化，未应用这次回复。')
          return change('_draft',{items:batch.items,answer:d.answer})
        }
        case 'due':{
          const list=d.id?[project]:projects().filter(p=>!p.broken)
          return list.flatMap(p=>core.due(p,Date.now(),d.id).map(item=>({...item,project:p.id})))
        }
        case 'pending':{
          const p=projects().find(p=>p.id===d.project&&!p.broken)
          return !!p&&core.due(p,Date.now(),d.id).some(v=>v.revision===d.revision&&v.endpoint===d.endpoint)
        }
        case 'checked':{
          if(!handle('pending',d))return {state:'ignored'}
          if(project.id===d.project)return change('_check',d)
          const p=read(d.project),result=core.apply(p,'_check',d)
          p.updated=new Date().toISOString()
          store({action:'put',id:p.id,body:JSON.stringify(core.validate(p))})
          return result
        }
        case 'dismiss':personal=null;capture=null;batch=null;transfer=null;stream?.clear();results=null;return true
        default:throw Error('未授权的命令。')
      }
    }
    function invoke(json){
      try{
        const {op,data}=JSON.parse(json)
        return JSON.stringify({ok:true,value:handle(op,data)})
      }catch(e){
        const message=String(e?.message||'')
        return JSON.stringify({ok:false,error:/^(?:[\u3400-\u9fff]|AI |CSV )/.test(message)?message:'操作失败，请核对项目文件和可用空间。'})
      }
    }
    return {handle,invoke}
  }
  return {create}
})()
if(typeof module!=='undefined')module.exports=ResearchDesk
