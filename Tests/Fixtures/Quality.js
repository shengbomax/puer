/* Deterministic, public synthetic QA. No credentials, file or network access. */
function quality(core,desk,word){
  const assert=(condition,message)=>{if(!condition)throw Error(message)}
  const rejected=(fn,name)=>{try{fn()}catch{return}throw Error('unexpected acceptance '+name)}
  const project=()=>({...core.fresh(),id:'11111111-1111-4111-a111-111111111111'})
  const url='https://example.org/notice?article=10',repo='https://github.com/swiftlang/swift'
  const row=(u=url)=>({url:u,engine:'bing',title:'Research project',snippet:'Independent example',word:'Demo'})
  const apply=core.apply
  function sample(p,where=url,text='版本仅在开发阶段可用。'){
    const [source]=apply(p,'_record',{rows:[row(where)]}),selection=core.excerpt('前文 '+text+' 后文',3,text.length+3)
    const quote=apply(p,'_capture',{url:where,selection})
    const id=apply(p,'revise',{text,date:'2026-01-01',links:[{quote,version:1,relation:'支持'}]})
    apply(p,'confirm',{id,rev:1,human:true})
    return {source,quote,id,text}
  }
  const stats={merge:0,distinct:0,relations:0,reordered:0,detected:0,noise:0,failures:0,paused:0,facts:0,traps:0,exchange:0}
  for(let i=0;i<20;i++){
    const a='https://github.com/Example-'+i,b='https://github.com/example-'+i+'/',base='https://example.org/Post-'+i
    const [x,y]=i%2?[a,b]:[base+'?article='+i,base+'?article='+i+'&utm_source=web#part']
    const candidates=[[a,a+'a'],[base,base.toLowerCase()],[base+'?article=1',base+'?article=2'],[a+'/main',a+'/fork']][i%4]
    if(core.identity(x)&&core.identity(x)===core.identity(y))stats.merge++
    if(core.identity(candidates[0])!==core.identity(candidates[1]))stats.distinct++
  }
  assert(stats.merge===20&&stats.distinct===20,'URL identity')
  for(let i=0;i<10;i++){
    const p=project(),{source}=sample(p)
    const id=apply(p,'relate',{fromType:'仓库',toType:'组织',from:'demo'+i+'/sample',to:'demo'+i+'-fork',kind:'可能分叉',basis:'相似名称',source})
    if(p.relations[0].status==='候选')stats.relations++
    apply(p,'undoRelation',{id})
    rejected(()=>apply(p,'reviewRelation',{id}),'revoked')
    const q={exact:'A'+i,prefix:'©',suffix:'。'},one='©A'+i+'。'
    const sampleText=i%3===0?one+one:i%3===1?'其他文本':'B'+i
    if(core.locate(q,sampleText).state!=='same'&&core.locate(q,'菜单变化 '+one).state==='same')stats.reordered++
  }
  assert(stats.relations===10&&stats.reordered===10,'ambiguous matching')
  for(let i=0;i<10;i++){
    const p=project(),target=sample(p),other=sample(p,'https://example.org/b','内容独立。')
    const id=apply(p,'watch',{source:target.source,type:'web',quote:target.quote,consent:true,frequency:'day'})
    const job=core.due(p)[0],text='前文 '+target.text+' 后文'
    const check=(status,data={})=>apply(p,'_check',{...job,status,...data})
    assert(check('ok',{text,etag:'test'}).state==='baseline','first')
    const good=p.subscriptions[0].lastSuccess
    assert(!core.due(p).length,'no duplicate startup')
    const status=['network','timeout','format','limited','verify'][i%5]
    for(let j=0;j<4;j++)check(status)
    if(p.changes.length===1&&p.changes[0].failure&&p.subscriptions[0].lastSuccess===good&&p.quotes[0].checkFailed)stats.failures++
    check('notModified')
    check('ok',{text:'菜单 '+i+'\n前文 \n'+target.text+'  后文 \n'+i})
    if(p.changes.length===1&&!p.quotes[0].checkFailed&&core.buildReport(p).accepted.length===2)stats.noise++
    const changed='前文 改动 '+i+' 后文'
    check('ok',{text:changed});check('ok',{text:changed})
    if(p.changes.length===2&&p.changes[1].affected.join()===target.id&&core.buildReport(p).accepted[0].id===other.id)stats.detected++
    apply(p,'adjust',{id,action:'pause'})
    if(!core.due(p,Date.now()+999999999,id).length&&check('ok',{text}).state==='ignored')stats.paused++
    apply(p,'adjust',{id,action:'resume',consent:true})
    const newJob=core.due(p,Date.now(),id)[0]
    apply(p,'_check',{...newJob,status:'redirect'})
    assert(!core.due(p,Date.now(),id).length,'no redirection')
    apply(p,'adjust',{id,action:'cancel'});core.validate(p)
  }
  assert(['detected','noise','failures','paused'].every(key=>stats[key]===10),'web monitoring')
  {
    const p=project(),{source}=sample(p,repo,'版本 1.0 已发布。')
    const id=apply(p,'watch',{type:'github',source,consent:true,frequency:'manual'})
    assert(!core.due(p).length,'manual startup')
    const item=core.due(p,0,id)[0],one={id:34,tag_name:'1.0',body:'Initial',prerelease:false,draft:false}
    const check=releases=>apply(p,'_check',{...item,status:'ok',releases})
    check([one]);check([one,{...one,id:35,prerelease:true},{...one,id:36,draft:true}])
    assert(p.changes.length===0,'prerelease')
    check([{...one,body:'Revised'},{...one,id:37,tag_name:'2.0'}])
    assert(p.changes.length===2&&p.changes[0].reason.includes('修改'),'GitHub changes')
    check([{...one,body:'Revised'},{...one,id:37,tag_name:'2.0'}])
    assert(p.changes.length===2,'GitHub duplicate')
  }
  for(let i=0;i<12;i++){
    const p=project(),a=sample(p,url,'测试项目 '+i+' 宣布进入预览阶段。'),b=sample(p,repo,'测试仓库 '+i+' 归档。')
    const items=core.prepare(p,[a.quote,b.quote],[])
    const answer=[a,b].map((v,n)=>({text:v.text,date:'2026-01-01',reason:'与原文一致',links:[{id:n+1,relation:'支持'}]}))
    answer.push({text:'所有仓库均迁移完成。',date:'未知',reason:'无依据',links:[]})
    const ids=apply(p,'_draft',{items,answer:JSON.stringify(answer)})
    assert(core.buildReport(p).accepted.length===2,'no auto-confirm')
    for(const [index,cid] of ids.slice(0,2).entries()){
      const c=p.claims.find(x=>x.id===cid),v=c.versions[0]
      if(v.text===[a,b][index].text&&v.date==='2026-01-01'&&v.links[0].quote===[a,b][index].quote)stats.facts++
      apply(p,'confirm',{id:cid,rev:1,human:true})
    }
    rejected(()=>apply(p,'confirm',{id:ids[2],rev:1,human:true}),'trap')
    const report=apply(p,'_archive',{pending:true})
    if(report.accepted.length===4&&report.questions.length===1)stats.traps++
    const old=JSON.stringify(report)
    apply(p,'_capture',{url,selection:core.excerpt('替换版。',0,4),replaces:a.quote})
    assert(core.buildReport(p).accepted.length===2&&JSON.stringify(p.reports[0])===old,'immutable history')
    if(i<10){
      const restored=core.restore(JSON.parse(JSON.stringify(p)),true)
      if(restored.quotes.length===p.quotes.length&&!restored.id&&restored.claims.every(c=>!c.confirmed)&&!core.due(restored).length&&restored.reports[0].accepted.length===4)stats.exchange++
      rejected(()=>core.prepare(restored,[b.quote],[]),'imported quote to AI')
      rejected(()=>core.restore({...restored,schema:999}),'schema version')
    }
  }
  {
    const p=project()
    sample(p)
    apply(p,'_archive',{pending:true})
    const fromDisk=()=>JSON.parse(JSON.stringify(p))
    const restored=core.restore(fromDisk(),true)
    assert(!restored.claims[0].confirmed&&restored.claims[0].decisions[0].rev===1,'decision history')
    for(const invalid of [0,-1,1.5,2,'1','invalid id',null,{},[]]){
      const altered=fromDisk()
      altered.claims[0].decisions.push({...altered.claims[0].decisions[0],rev:invalid})
      rejected(()=>core.restore(altered,true),'nonexistent revision')
      rejected(()=>core.validate(altered),'stored revision')
    }
    for(const name of ['refs','materials']){
      const altered=fromDisk()
      altered.reports[0][name]=''
      rejected(()=>core.restore(altered,true),'invalid report collection')
    }
    for(const invalid of [0,2,'1',null]){
      const altered=fromDisk()
      altered.reports[0].accepted[0].numbers=[invalid]
      rejected(()=>core.restore(altered,true),'report reference')
    }
    assert(core.restore(fromDisk(),true).reports[0].accepted[0].numbers[0]===1,'valid archived report')
  }
  assert(stats.facts===24&&stats.traps===12&&stats.exchange===10,'claims and import')
  return stats
}
if(typeof module!=='undefined')module.exports=quality
