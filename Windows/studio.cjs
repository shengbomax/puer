'use strict'
const {app,BrowserWindow,dialog,ipcMain,shell}=require('electron')
const path=require('node:path')
const fs=require('node:fs')
const {randomUUID}=require('node:crypto')
const {pathToFileURL}=require('node:url')
const {clean,publicUrl}=require('./core.cjs')
const {core,codes}=require('./resources.cjs')
const {openDesk,checker,zipWord,captureScript}=require('./research.cjs')
const {redact,scholarResponse}=require('./network.cjs')
function createStudio({parent,cloud,settings,preview,testing,notify,revisit}){
  const session=openDesk(path.join(app.getPath('userData'),'research-v3.sqlite'))
  const monitor=checker(session),{handle,desktop}=session
  const file=path.join(__dirname,'assets','Research.html'),entry=pathToFileURL(file).href
  const clues=new Set(),phones=new Set()
  const protectedClues=()=>[...clues,...phones]
  let win=null,route='',controller=null,provider=null,captured=null,scholarJob=null
  let exitCheck=null
  function stopExit(){
    exitCheck?.abort()
    exitCheck=null
  }
  async function checkExit(confirmed){
    if(testing||confirmed!==true||exitCheck)throw Error('请先确认本次出口检测。')
    const task=new AbortController()
    exitCheck=task
    const signal=AbortSignal.any([AbortSignal.timeout(10000),task.signal])
    try{
      const isolated=require('electron').session.fromPartition('wudengcha-exit',{cache:false})
      const reply=await isolated.fetch('https://api64.ipify.org/',{method:'GET',redirect:'error',
        credentials:'omit',cache:'no-store',signal,headers:{Accept:'text/plain'}})
      if(reply.status!==200||reply.redirected){await reply.body?.cancel();throw Error()}
      let answer=''
      for await(const part of reply.body){
        if(answer.length+part.length>64)throw Error()
        answer+=Buffer.from(part).toString('latin1')
      }
      const ip=answer.trim()
      if(signal.aborted||task!==exitCheck||!/^[0-9a-f:.]{2,45}$/i.test(ip)||!require('node:net').isIP(ip))throw Error()
      return ip
    }catch{throw Error('无法检测本次出口。')}
    finally{if(exitCheck===task)exitCheck=null}
  }
  const alert=()=>{
    const {projects,summary}=desktop('view')
    notify({type:'research',name:summary.id?summary.name:'',alerts:projects.reduce((sum,x)=>sum+(x.alerts||0),0)})
  }
  const schedule=async()=>{
    if(!testing&&!win)try{await monitor.tick();alert()}catch{notify({type:'projectError'})}
  }
  const timer=setInterval(schedule,90000)
  timer.unref()
  function record(query,results,supplement=false){
    for(const x of [query.clues.place,query.clues.organization,query.clues.exclude])if(x)clues.add(x)
    if(query.clues.phoneConsent&&query.clues.phone)phones.add(query.clues.phone.normalize('NFKC').replace(/\D/g,''))
    const rows=results.rows.filter(r=>!r.private&&!r.direct&&!r.browserOnly&&
      !/^https:\/\/(?:www\.)?(?:baidu|so)\.com\/link[?]/i.test(r.url))
    if(query.engines.length)handle('record',{words:query.words,task:query.task,scope:query.scope,rows,attempts:results.attempts||[],started:results.started,supplement})
  }
  function guard(state){
    const info=preview()
    if(!info||info!==state||!state.public||state.contents.isDestroyed())throw Error('请从公开检索结果中重新选取原文。')
    const wc=state.contents,current=wc.getURL(),google=state.row.browserOnly
    const approved=google&&state.followed&&publicUrl(current)&&new URL(current).hostname!=='www.google.com'
    return {public:!!(!google||approved),top:true,html:state.html,loading:wc.isLoadingMainFrame()||!state.complete,
      opened:approved?current:state.row.url,current,capturedNav:state.nav,currentNav:state.nav,
      kind:state.row.trustedWork?'alex':state.row.trustedDoi?'doi':'web'}
  }
  async function extract(mode){
    const state=preview(),before=guard(state)
    if(!core.captureAllowed(before))throw Error('请等待公开 HTML 结果载入。若页面发生跳转，请返回原页重选。')
    const value=await state.contents.executeJavaScriptInIsolatedWorld(1001,[{code:captureScript(mode)}])
    const after={...guard(state),capturedNav:before.capturedNav}
    if(!core.captureAllowed(after)||before.current!==after.current)throw Error('原网页已变化，请重新选择。')
    if(value?.error)throw Error(value.error)
    if(!value?.selection&&!value?.text)throw Error('未读取到可用原文。')
    if(state.row.browserOnly){
      handle('record',{words:state.row.words,rows:[{url:after.current,title:state.contents.getTitle(),word:state.row.words[0],engine:'google'}]})
    }
    handle('capture',{...value,url:after.current,guard:after})
    captured=state
  }
  function cancel(){
    controller?.abort()
    controller=null;provider=null
    handle('dismiss')
  }
  function cancelScholar(){
    scholarJob?.abort()
    scholarJob=null
    handle('scholarClear')
    return true
  }
  async function scholarStep(action,data){
    if(action==='scholarBegin'){
      cancelScholar()
      if(testing&&data.query!=='Offline study')throw Error('离线自检不访问学术来源。')
      const token=randomUUID()
      scholarJob=Object.assign(new AbortController(),{token})
      return handle('scholarBegin',{token,query:data.query})
    }
    const task=scholarJob
    if(!task||task.token!==data.token||task.signal.aborted)throw Error('本次检索已停止。')
    const token=task.token
    if(action==='scholarStop'){
      task.abort()
      return handle('scholarSnapshot',{token,stop:true})
    }
    const item=handle('scholarTake',{token,engine:data.engine,retry:data.retry===true})
    if(!item)return handle('scholarSnapshot',{token})
    if(testing){
      const doi='10.1234/example'
      const fast=item.engine==='crossref'
      if(!fast&&!data.retry)await new Promise(resolve=>setTimeout(resolve,1050))
      task.signal.throwIfAborted()
      const sample=fast?{body:{message:{items:[{DOI:doi,title:['Offline test'],type:'journal-article'}]}}}:
        data.retry?{body:{results:[{title:'Offline test',doi,type:'article',id:'https://openalex.org/W123456'}]}}:{error:'连接超时'}
      return handle('scholarOne',{token,response:{engine:item.engine,elapsed:fast?800:data.retry?310:6500,...sample}})
    }
    let received
    const start=performance.now()
    const response=await scholarResponse(item,task.signal,async(...args)=>{
      const text=await require('./network.cjs').request(...args)
      received=performance.now()
      return text
    })
    const end=performance.now()
    if(task.signal.aborted||scholarJob!==task)throw Error('已取消学术检索。')
    response.elapsed=Math.round((received??end)-start)
    response.local=Math.round(end-(received??end))
    return handle('scholarOne',{token,response})
  }
  async function show(page=''){
    if(win){win.focus();return true}
    route=page
    if(page==='selection'||page==='body')await extract(page)
    const studio=new BrowserWindow({parent:parent(),modal:true,show:false,width:1290,height:824,minWidth:930,minHeight:610,
      title:'雾灯查 · 研究工作台',autoHideMenuBar:true,backgroundColor:'#0d1917',webPreferences:{sandbox:true,
        contextIsolation:true,nodeIntegration:false,webSecurity:true,webviewTag:false,disableDialogs:true,
        devTools:false,spellcheck:false,backgroundThrottling:!testing,preload:path.join(__dirname,'studio-preload.cjs')}})
    win=studio
    const wc=studio.webContents
    wc.setWindowOpenHandler(()=>({action:'deny'}))
    for(const name of ['will-navigate','will-redirect','will-attach-webview'])wc.on(name,e=>e.preventDefault())
    studio.on('closed',()=>{
      if(win===studio){win=null;stopExit();cancelScholar();cancel();captured=null;alert()}
    })
    try{await studio.loadFile(file)}
    catch{studio.destroy();throw Error('本机工作台加载失败，请重新安装。')}
    if(!testing&&!studio.isDestroyed())studio.show()
    return true
  }
  async function save(action,data){
    const word=action==='exportWord',ext=word?'docx':'json'
    const picker=await dialog.showSaveDialog(win,{defaultPath:word?'雾灯查核对报告.docx':'雾灯查研究项目.json',
      filters:[{name:ext.toUpperCase(),extensions:[ext]}]})
    if(picker.canceled||!picker.filePath)return false
    const target=picker.filePath
    if(path.extname(target).toLowerCase()!=='.'+ext)throw Error('请保留文件扩展名。')
    const report=word?handle('word',data):null
    if(word&&report.revision!==data.revision)throw Error('项目已经变化，请重新预览。')
    const content=word?zipWord(report.parts):handle('json')
    const temp=target+'.'+randomUUID()+'.tmp'
    try{
      await fs.promises.writeFile(temp,content,{flag:'wx',mode:0o600})
      await fs.promises.rename(temp,target)
    }catch(e){await fs.promises.unlink(temp).catch(()=>{});throw e}
    if(word)handle('archive',data)
    return true
  }
  async function ai(action,data){
    const {selected,config}=settings()
    const target=cloud.get(selected)
    if(action==='prepareAI'){
      cancel()
      if(config.presidio&&!data.presidio)throw Error('脱敏服务已变化，请重新选择。')
      controller=new AbortController()
      const signal=controller.signal
      provider=target
      const texts=handle('mask',{ids:data.ids,clues:protectedClues(),provider:selected})
      const masked=await redact(texts.map(title=>({title,snippet:''})),config.presidio,signal)
      if(signal.aborted||settings().selected!==selected)throw Error('本次预览已取消。')
      return handle('ready',{texts:masked.map(x=>x.title),provider:selected,clues:protectedClues(),label:target.label})
    }
    if(provider!==target||!controller)throw Error('服务已切换，请重新预览。')
    const signal=controller.signal
    try{
      const prompt=handle('send',{provider:selected,confirmed:data.confirmed})
      const answer=await cloud.call(target,prompt,signal)
      if(signal.aborted||settings().selected!==selected||target!==cloud.get(selected))throw Error('当前连接已改变，已停止本次分析。')
      return handle('answer',{provider:selected,answer})
    }finally{if(controller?.signal===signal)cancel()}
  }
  async function act(action,data){
    const {selected,config}=settings()
    if(action==='view')return {...desktop('view'),route,codes,directory:data?.directory?require('./assets/Maigret.json'):undefined,provider:selected?cloud.get(selected).label:'',
      presidio:config.presidio?new URL(config.presidio.url).host:''}
    if(action==='connections')return handle('connections')
    if(action==='runtimeStats'){
      const cpu=process.cpuUsage()
      return {time:performance.now()/1000,cpu:(cpu.user+cpu.system)/1000000,rss:process.memoryUsage.rss()}
    }
    if(action==='checkExit')return checkExit(data.confirmed)
    if(action==='diagnosticClose'){stopExit();return true}
    if(action==='exit'){stopExit();cancelScholar();setImmediate(()=>win?.close());return true}
    if(['scholarBegin','scholarOne','scholarStop'].includes(action))return scholarStep(action,data)
    if(action==='scholarCancel')return cancelScholar()
    if(action==='scholarAdd')return handle('scholarAdd',{token:data.token,index:data.index,id:data.id})
    if(action==='scholarOpen'){
      const link=handle('scholarLink',{token:data.token,index:data.index,id:data.id})
      const url=publicUrl(link)
      if(!url||!core.work.test(link)&&!(url.hostname==='doi.org'&&/^\/10\.\d{4,9}\/.+/.test(url.pathname)&&!url.search&&!url.hash))
        throw Error('无法打开该文献地址，请重新检索。')
      if(!testing)await shell.openExternal(url.href)
      return true
    }
    if(action==='keep')return handle('keep',{...data,guard:guard(captured)})
    if(action==='stopAI'||action==='cancel'){cancel();return true}
    if(action==='prepareAI'||action==='sendAI')return ai(action,data)
    if(action==='external'||action==='revisit'){
      const source=desktop('view').project.sources.find(s=>s.id===data.id)
      if(!source||!publicUrl(source.url))throw Error('请重新选择来源。')
      if(action==='revisit'){
        if(source.origin!=='public')throw Error('请重新检索这份资料。')
        revisit(source)
        setImmediate(()=>win?.close())
      }else if(!testing)await shell.openExternal(source.url)
      return true
    }
    if(action==='checkNow'){
      if(testing||!data.id)throw Error('当前无法发起订阅检查。')
      return monitor.tick(data.id)
    }
    if(action==='exportJSON'||action==='exportWord')return save(action,data)
    if(action==='pickFile'){
      const picker=await dialog.showOpenDialog(win,{properties:['openFile'],filters:[{name:'研究项目或旧清单',extensions:['json','csv']}]})
      if(picker.canceled)return null
      const location=picker.filePaths[0]
      if((await fs.promises.stat(location)).size>24000000)throw Error('请选择不超过 24 MB 的本机文件。')
      return handle('loadFile',{text:await fs.promises.readFile(location,'utf8'),csv:/\.csv$/i.test(location)})
    }
    return desktop(action,data)
  }
  ipcMain.handle('wudengcha:studio',async(event,request)=>{
    if(!win||event.sender!==win.webContents||event.senderFrame!==win.webContents.mainFrame||event.senderFrame?.url!==entry)
      return {ok:false,error:'已拒绝网页请求。'}
    try{return {ok:true,value:await act(request.action,request.data||{})}}
    catch(e){return {ok:false,error:/^[\u3400-\u9fff]|^(AI|CSV|Presidio) /.test(e.message)?clean(e.message):'操作未完成。请检查本机项目文件、可用空间和连接。'}}
  })
  return {session,record,show,schedule,forgetPhone(){phones.clear()},get protectedClues(){return protectedClues()},get window(){return win},
    close(){clearInterval(timer);stopExit();monitor.close();cancelScholar();cancel();phones.clear();session.close()}}
}
module.exports={createStudio}
