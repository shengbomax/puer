'use strict'
// The signed-out window never gets the research or AI preload.
const {BrowserWindow,ipcMain,dialog}=require('electron')
const path=require('node:path')
const {pathToFileURL}=require('node:url')
const {sessionStore,monitorSessions}=require('./membership.cjs')

function localAccount({directory,parent,enter,leave,study,unsaved,notify,suspend,resume,online=false,locale,changeLanguage,legacy}) {
  const file=path.join(__dirname,'account','Account.html')
  const entry=pathToFileURL(file).href
  let active=null, member=null, expired=false, changing=false, pending=false, lockedOwner=null
  const vault=online?sessionStore(path.join(directory,'Login'),require('electron').safeStorage):null
  if(!online)throw Error('Missing account adapter')
  const api=require('./service/cloud.cjs').createCloud({
    config:require('./service/public.json'),device:process.platform==='linux'?'Linux':'Windows',directory:path.join(directory,'Subscriptions'),
    vault
  })
  const send=api.call
  const result=value=>({ok:true,value})
  const monitor=online?monitorSessions(()=>pending||changing?null:member,send,expire,
    unread=>notify({type:'account',label:'我的账号'+(unread?' · '+unread:'')})):null
  function close() {
    const win=active
    active=null
    if(win&&!win.isDestroyed()){
      // Revoke the IPC sender immediately. Allow the active IPC callback to
      // return before disposing the window that requested the transition.
      win.hide()
      setImmediate(()=>{if(!win.isDestroyed())win.destroy()})
    }
  }
  function show() {
    if(active&&!active.isDestroyed()){active.focus();return true}
    const home=lockedOwner?null:parent()
    const win=new BrowserWindow({
      ...(home?{parent:home,modal:true}:{}),
      width:home?980:1190,height:home?695:760,minWidth:850,minHeight:590,
      backgroundColor:'#101b1b',title:online?'普尔查':'普尔查 · 本机测试',autoHideMenuBar:true,show:false,
      webPreferences:{sandbox:true,nodeIntegration:false,webSecurity:true,contextIsolation:true,webviewTag:false,
        additionalArguments:locale.arguments,partition:'puer-account',devTools:false,spellcheck:false,disableDialogs:true,
        preload:path.join(__dirname,'account-preload.cjs')}
    })
    active=win
    const wc=win.webContents
    wc.setWindowOpenHandler(()=>({action:'deny'}))
    wc.session.setPermissionRequestHandler((_wc,_p,done)=>done(false))
    wc.session.setPermissionCheckHandler(()=>false)
    for(const name of ['will-navigate','will-redirect','will-attach-webview'])wc.on(name,e=>e.preventDefault())
    win.on('close',e=>{
      if(pending){e.preventDefault();return}
      if(lockedOwner&&parent()&&!changing){
        const en=locale.code==='en'
        if(unsaved()&&dialog.showMessageBoxSync(win,{type:'question',
          message:en?'Close the locked workspace?':'关闭已锁定的工作台？',
          detail:en?'Temporary results and unsaved work will be lost.':'会丢失临时检索和未保存的内容。',
          buttons:en?['Go back','Close']:['返回','关闭'],defaultId:0,cancelId:0,noLink:true})!==1){
          e.preventDefault();return
        }
        parent()?.destroy()
      }
    })
    win.on('closed',()=>{if(active===win)active=null})
    win.loadFile(file).then(()=>{if(!win.isDestroyed())win.show()}).catch(()=>{if(!win.isDestroyed())win.destroy()})
    return true
  }
  const location=()=>path.join(directory,'Projects',member?.id||'guest','research-v3.sqlite')
  async function launch(profile) {
    if(!/^[0-9a-f-]{36}$/i.test(profile?.id))throw Error('身份不可用。')
    changing=true
    try{
      if(vault?.temporary&&active){
        const en=locale.code==='en'
        dialog.showMessageBoxSync(active,{type:'info',message:en?'Signed in for this session only':'本次登录仅在应用打开时有效',
          detail:en?'No system keyring is available. Unlock a keyring to stay signed in after quitting.':'未找到可用的系统密钥环。退出后需要重新登录，可启用系统密钥环以保留登录状态。'})
      }
      if(online&&lockedOwner===profile.id&&parent()){
        close();member=profile;expired=false;lockedOwner=null
        resume()
        return
      }
      if(online&&legacy){
        const target=path.join(directory,'Projects',profile.id,'research-v3.sqlite')
        const en=locale.code==='en'
        const warn=()=>dialog.showMessageBoxSync(active,{type:'warning',message:en?'The original library is still in place. Copy failed.':'旧库仍保留在原位置，本次未能复制项目。'})
        await require('./legacy.cjs').offerLegacy({source:legacy,target,folder:directory,
          ask:()=>dialog.showMessageBoxSync(active,{type:'question',title:en?'Local project library':'本机旧版项目',
            message:en?'Copy the previous local project library to this account?':'要把旧版项目复制到本次登录的账号吗？',
            detail:en?'Only continue if the projects belong to you. Files stay on this computer and the original is preserved.':'请确认旧项目属于你。副本仅保存在此电脑，原件保留，不上传到云端。稍后可在首次保存项目前重新登录再选。',
            buttons:en?['Skip','Copy locally']:['暂不复制','仅在本机复制'],defaultId:0,cancelId:0,noLink:true})===1
        }).catch(warn)
      }
      close();await leave()
      member=profile;expired=false;lockedOwner=null;enter()
    }finally{changing=false}
  }
  function expire(){
    if(online&&member&&parent()){
      lockedOwner=member.id
      member=null;expired=true
      suspend()
      close()
      show()
    }else{
      member=null;expired=true
      notify({type:'account',label:'重新登录',guest:true})
    }
  }
  async function authorize(receipt){
    const owner=member?.id
    if(!owner||changing)throw Error('请登录后使用此功能。')
    if(!online)return
    const reply=await send(receipt?'lookup-receipt':'profile',receipt||{},owner)
    if(member?.id!==owner||changing)throw Error('当前账号已改变。')
    if(reply.code==='expired')expire()
    if(!reply.ok||receipt&&reply.value.recorded!==true)throw Error(reply.error||'未能保存云端查询备案，请重试。')
  }
  async function handle(request) {
    const {action,data={}}=request||{}
    if(action==='language')return result(changeLanguage(data.code))
    if((['register','login','close-account','logout'].includes(action)||action==='guest'&&expired)&&parent()&&unsaved()) {
      if(dialog.showMessageBoxSync(active,{type:'question',title:'切换账号',
        message:'切换会关闭未保存的清单、报告和临时研究。',detail:'请先保存需要的内容。',
        buttons:['返回','继续切换'],cancelId:0,defaultId:0,noLink:true})!==1)
        return {ok:false,error:'已取消。',code:'cancelled'}
    }
    if(action==='guest'&&!member) {
      if(parent()&&!expired)close()
      else {changing=true;try{close();await leave();expired=false;lockedOwner=null;enter()}finally{changing=false}}
      return result(true)
    }
    if(action==='back'&&lockedOwner)return {ok:false,error:'请登录后使用此功能。'}
    if(action==='back') {
      if(parent())close()
      return result(true)
    }
    if(action==='state') {
      const reply=await send(member?'profile':'state')
      if(reply.code==='offline')return result({offline:true,signedIn:!!member,hasWorkspace:!!parent()})
      if(reply.code==='expired'){expire();return result({profile:null,mode:online?'cloud':'local'})}
      if(online&&reply.ok&&!member&&reply.value.profile){
        if(parent()&&unsaved()&&dialog.showMessageBoxSync(active,{type:'question',message:'恢复登录将关闭当前临时检索。',buttons:['返回','继续'],defaultId:0,cancelId:0})!==1){close();return result({resuming:true})}
        await launch(reply.value.profile)
        return result({resuming:true})
      }
      if(reply.ok&&!member)reply.value.guest=!!parent()&&!expired
      return reply
    }
    const allowed=member?['profile','devices','revoke','change-password','close-account','recovery','logout',
      'inbox','subscribe','pause','resume','cancel','clear-watches','mark-read','check','demo','review']:
      ['registration-code','local-code','discard-code','register','login','reset']
    if(online){if(!member)allowed.push('reset-code');if(['local-code','recovery'].includes(action))return {ok:false,error:'不支持的账号操作。'}}
    if(!allowed.includes(action))return {ok:false,error:'请重新登录。'}
    let reply=await send(action==='review'?'evidence':action,data)
    if(!online&&action==='logout'&&reply.code==='offline')reply=result({loggedOut:true})
    if(reply.code==='expired'){
      expire();if(!lockedOwner){close();if(online)show()}
      return reply
    }
    if(!reply.ok)return reply
    if(action==='login'||action==='register'){
      await launch(reply.value.profile)
    }else if(action==='logout'||action==='close-account'){
      changing=true
      try{close();member=null;expired=false;await leave();show()}finally{changing=false}
    }else if(action==='review'){
      const studio=study()
      studio.session.handle('accountReview',reply.value)
      close()
      await studio.show('subscriptions')
      return result(true)
    }else if(Number.isSafeInteger(reply.value.unread)){
      notify({type:'account',label:'我的账号'+(reply.value.unread?' · '+reply.value.unread:'')})
    }
    return reply
  }
  ipcMain.handle('puer:account',async(event,request)=>{
    if(!active||pending||event.sender!==active.webContents||event.senderFrame!==active.webContents.mainFrame||
       event.senderFrame?.url!==entry)return {ok:false,error:'无法处理请求，请重试。'}
    pending=true
    try{return await handle(request)}
    catch(e){return {ok:false,error:'账号服务暂不可用，请重试。'}}
    finally{pending=false}
  })
  return {
    show,authorize,
    get accountWindow(){return active},
    get member(){return !!member},
    get locked(){return !!lockedOwner},
    get changing(){return changing},
    get label(){return member?'我的账号':expired?'重新登录':'登录 / 注册'},
    get location(){return location()},
    async shutdown(){monitor?.close();if(vault?.temporary&&member)await send('logout');await api.close()}
  }
}
module.exports={localAccount}
