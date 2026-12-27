'use strict'
// Manual QA only. Use anonymous public requests, an isolated project, no AI,
// no private connectors, no automated browsing of a verification page.
const {normalizedQuery,defaultSources}=require('../core.cjs')
const {search}=require('../network.cjs')
const {probe,openDesk,checker}=require('../research.cjs')
const {core}=require('../resources.cjs')
const {setTimeout:pause}=require('node:timers/promises')
const fixtures=require('../../Tests/Fixtures/Ranking.json')
const comparable=url=>url.toLowerCase().replace(/^https?:\/\/(www\.)?/,'').split(/[?#]/)[0].replace(/\/+$/,'')
const paper=s=>s.toLowerCase().replace(/[^\p{L}\p{N}]/gu,'')
async function liveSearch(targeted=false){
  const available=new Set(targeted?['github','alex']:[...defaultSources,'github'])
  const templates=require('../assets/templates.json')
  const tasks=targeted?fixtures.filter(t=>['React','PyTorch'].includes(t.word)):
    [{word:'swiftlang',task:'organization'},...fixtures.filter(t=>t.partition==='held-out')]
  for(const task of tasks){
    if(!available.size)break
    if(task.targets)await pause(7000)
    const q=normalizedQuery({words:[task.word],task:task.targets?'repository':'organization',scope:task.scope||'',engines:[...available]})
    const start=Date.now()
    let first=-1
    const response=await search(q,templates,{},AbortSignal.timeout(120000),p=>{
      if(p.rows.length&&first===-1)first=Date.now()-start
    })
    const columns=response.status.map(s=>{
      if(!s.ok&&/限流|验证|授权|额度/.test(s.message))available.delete(s.engine)
      return s.engine+'='+(s.ok?s.count+(s.partial?'*':''):s.message.split(' · ')[0])
    })
    console.log('Search',task.word,'first_ms',first,'total_ms',Date.now()-start,columns.join(' '))
    if(task.targets){
      const ranks=task.targets.map((goal,n)=>1+response.rows.findIndex(hit=>n===1&&task.category==='paper'?
        hit.trustedWork&&paper(hit.title)===paper(goal.title):comparable(hit.url)===comparable(goal.url)))
      if(targeted){
        const expected=task.category==='paper'?ranks:ranks.slice(0,1)
        console.log('Retest',task.word,'matching targets',expected.filter(n=>n>0).length,'of',expected.length)
      }else console.log('Targets',task.word,ranks)
    }
  }
}
async function subscriptions(){
  const session=openDesk(':memory:')
  const url='https://www.swift.org/blog/swiftlang-github/'
  const repo='https://github.com/apple/swift-argument-parser'
  const {handle,desktop}=session
  const monitor=checker(session)
  try{
    const values=[{url,title:'Swift',engine:'bing',word:'swiftlang'},{url:repo,title:'Swift Argument Parser',engine:'github',word:'swift-argument-parser'}]
    handle('record',{rows:values,words:values.map(x=>x.word)})
    desktop('save',{name:'Public QA'})
    const source=url=>desktop('view').project.sources.find(item=>item.url===url).id
    const article=await probe({endpoint:url,type:'web'})
    const ids=[]
    if(article.status==='ok'){
      const i=article.text.indexOf('swift-evolution')
      if(i>=0){
        const selection=core.excerpt(article.text,i,i+'swift-evolution'.length)
        const guard={top:true,public:true,html:true,current:url,opened:url,capturedNav:1,currentNav:1}
        handle('capture',{guard,url,selection})
        const quote=handle('keep',{guard})
        ids.push(desktop('watch',{consent:true,type:'web',frequency:'manual',source:source(url),quote}))
      }
    }
    console.log('Public HTML',article.status,'stored selection',ids.length)
    ids.push(desktop('watch',{consent:true,type:'github',frequency:'manual',source:source(repo)}))
    for(const id of ids){
      for(let n=1;n<=2;n++){
        const [record]=await monitor.tick(id)
        const p=desktop('view').project,s=p.subscriptions.find(r=>r.id===id)
        console.log('Live subscription',s.type,n,record.state,s.lastState,'changes',p.changes.length)
        if(record.state==='unavailable')break
      }
    }
    console.log('Unrequested automatic checks',handle('due').length)
  }finally{monitor.close();session.close()}
}
if(require.main===module && ['--public','--retest'].includes(process.argv[2]) && process.platform==='win32'){
  const targeted=process.argv[2]==='--retest'
  liveSearch(targeted).then(()=>targeted?undefined:subscriptions()).catch(()=>{console.error('Public test did not complete');process.exitCode=1})
}
