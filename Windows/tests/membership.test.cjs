'use strict'
const {test}=require('node:test')
const assert=require('node:assert/strict')
const path=require('node:path'),os=require('node:os'),fs=require('node:fs')
const {randomBytes}=require('node:crypto')
const {permission,sessionStore,localeStore,restrictedGuestQuery}=require('../membership.cjs')
const {offerLegacy}=require('../legacy.cjs')
function folder(ctx){
  const dir=fs.mkdtempSync(path.join(os.tmpdir(),'puer-win-check-'))
  ctx.after(()=>fs.rmSync(dir,{recursive:true,force:true}))
  return dir
}
test('guest IPC refuses tools, clues, encoded identifiers, URLs, phones and IPs',()=>{
  for(const command of ['report','studio','verify','plan','retry','library','install','configure','save','importList','agree','select'])assert.throws(()=>permission(command,{},false))
  for(const text of ['https://example.org','192.0.2.1','192%252e0%252e2%252e1','查手机号码','查询 IP','IP geolocation','my iP','What is my IP','phone number lookup','２００１：ＤＢ８：：１','::1','+1 202 555-0123','２０２－５５５－０１２３','202\u200b5550123'])assert.ok(restrictedGuestQuery(text),text)
  assert.throws(()=>permission('search',{words:['192.0.','2.1']},false,['bing']))
  assert.throws(()=>permission('search',{words:['Open science'],clues:{phone:'2025550123'}},false,['bing']))
  const value=permission('search',{words:['Open science'],engines:['github'],url:'hidden'},false,['bing'])
  assert.deepEqual(value,{words:['Open science'],engines:['bing'],task:'general',clues:{}})
})
for(const host of ['win32','linux']) test(host+' encrypted vault persists, supports restart and invalidates on sign-out',ctx=>{
  const dir=folder(ctx)
  const secure={isEncryptionAvailable:()=>true,getSelectedStorageBackend:()=>'gnome_libsecret',encryptString:s=>Buffer.from('sealed:'+Buffer.from(s).toString('base64')),decryptString:b=>Buffer.from(b.toString().slice(7),'base64').toString()}
  const token=randomBytes(32).toString('hex')
  const store=sessionStore(dir,secure,host)
  assert.equal(store.read(),null)
  const unavailable=sessionStore(dir,{isEncryptionAvailable:()=>false},host)
  if(host==='win32')assert.throws(()=>unavailable.save(token))
  else{
    unavailable.save(token)
    assert.ok(unavailable.temporary)
    assert.equal(fs.existsSync(path.join(dir,'desktop.bin')),false)
    unavailable.save(null)
  }
  store.save(token)
  assert.equal(fs.readFileSync(path.join(dir,'desktop.bin')).includes(token),false)
  assert.equal(sessionStore(dir,secure,host).read(),token)
  store.save(null)
  assert.equal(store.read(),null)
  store.save(token)
  fs.writeFileSync(path.join(dir,'signed-out'),'1')
  assert.equal(store.read(),null)
  assert.equal(fs.existsSync(path.join(dir,'desktop.bin')),false)
  assert.throws(()=>store.save('untrusted'))
})
test('language selected on one surface is restored in another process',ctx=>{
  const dir=folder(ctx)
  const store=localeStore(dir)
  assert.equal(store.code,'zh')
  store.set('en')
  assert.deepEqual(localeStore(dir).arguments,['--puer-language=en'])
  assert.throws(()=>store.set('bad'))
})
test('legacy project import requires consent, keeps original, never reassigns or overwrites',async ctx=>{
  const dir=folder(ctx),source=path.join(dir,'legacy.sqlite'),target=path.join(dir,'one','research.sqlite')
  const {DatabaseSync}=require('node:sqlite')
  const db=new DatabaseSync(source)
  db.exec("CREATE TABLE projects(id TEXT PRIMARY KEY,body TEXT); INSERT INTO projects values('fixture','synthetic')")
  db.close()
  const original=fs.readFileSync(source)
  const test=(yes,dest=target)=>offerLegacy({source,target:dest,folder:dir,ask:()=>yes})
  assert.equal(await test(false),false)
  assert(!fs.existsSync(target))
  assert.equal(await test(true),true)
  assert.deepEqual(original,fs.readFileSync(source))
  const check=new DatabaseSync(target,{readOnly:true})
  assert.equal(check.prepare('select body from projects').get().body,'synthetic')
  check.close()
  assert.equal(await test(true),false)
  assert.equal(await test(true,path.join(dir,'other.sqlite')),false)
})

test('members use the consent and record flow for phone and IP data, including split or encoded terms',()=>{
  for(const words of [['192.0.','2.1'],['192%252e0%252e2%252e1'],['号码 ２０２ ５５５ ０１２３'],['IP 查询'],['2001:db8::1']]){
    assert.throws(()=>permission('search',{words},true),/个人隐私查询/)
  }
  assert.throws(()=>permission('plan',{words:['news'],clues:{phoneConsent:true}},true))
  for(const text of ['Open science','IP law history','https://example.org/paper/12345678']){
    assert.equal(permission('search',{words:[text]},true).words[0],text)
  }
})
test('session monitor skips guests and transient errors, rejects stale replies and locks only the revoked workspace',async t=>{
  const {monitorSessions}=require('../membership.cjs')
  let owner=null,called=0,revoked=0,unread=0,result,resolve
  const monitor=monitorSessions(()=>owner,async (op,data,id)=>{
    called++
    assert.equal(id,'owner')
    assert.equal(op,'inbox')
    return result
  },()=>revoked++,n=>unread=n)
  t.after(()=>monitor.close())
  await monitor.check()
  assert.equal(called,0)
  owner={id:'owner'}
  result={ok:false,code:'offline'}
  await monitor.check()
  assert.equal(revoked,0)
  result={ok:true,value:{unread:2}}
  await monitor.check()
  assert.equal(unread,2)
  result=new Promise(done=>resolve=done)
  const inflight=monitor.check()
  await monitor.check()
  owner={id:'owner'}
  resolve({code:'expired'})
  await inflight
  assert.equal(called,3)
  assert.equal(revoked,0)
  result={code:'expired'}
  await monitor.check()
  assert.equal(revoked,1)
  monitor.close()
  await monitor.check()
  assert.equal(revoked,1)
})

test('Linux never persists a ticket using the basic_text backend',ctx=>{
  const dir=folder(ctx),token=randomBytes(32).toString('hex')
  const basic={isEncryptionAvailable:()=>true,getSelectedStorageBackend:()=>'basic_text',
    encryptString(){throw Error('Must not use hard-coded fallback')}}
  const store=sessionStore(dir,basic,'linux')
  store.save(token);assert.equal(store.temporary,true);assert.equal(store.read(),token)
  assert.equal(fs.existsSync(path.join(dir,'desktop.bin')),false)
  assert.equal(sessionStore(dir,basic,'linux').read(),null)
  store.save(null);assert.equal(store.read(),null)
  fs.writeFileSync(path.join(dir,'desktop.bin'),'pre-existing sealed session')
  assert.throws(()=>store.read());assert.throws(()=>store.save(token))
  assert.equal(fs.readFileSync(path.join(dir,'desktop.bin'),'utf8'),'pre-existing sealed session')
})

test('Shared desktop translations match the active computer and the IP disclosure',()=>{
  const read=rel=>require('node:fs').readFileSync(require('node:path').resolve(__dirname,'../..',rel),'utf8')
  for (const name of ['Client','Account','Study','Windows']){
    const strings=read('Localization/'+name+'.pairs')
    assert.doesNotMatch(strings,/this Mac\b|on Mac and Windows|Optional analysis uses ipwho|另行确认后由 ipwho/)
  }
  for (const file of ['Accounts/Cloud/Account.js','Sources/Guide.swift','Localization/Client.pairs'])
    assert.match(read(file),/Mac、Windows 和 Linux/)
  assert.match(read('Localization/Study.pairs'),/Project saved on this computer/)
  assert.match(read('Windows/index.html'),/自动发给 ipwho[.]is/)
  assert.match(read('Localization/Windows.pairs'),/automatically sends this address/)
})
