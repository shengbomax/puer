'use strict'
const {test}=require('node:test')
const assert=require('node:assert/strict')
const {promises:fs}=require('node:fs')
const os=require('node:os')
const path=require('node:path')
const update=require('../updater.cjs')
const name='Wudengcha-0.10-Windows-x64.exe'
const url=update.releases+'/download/0.10/'+name
const asset={name,browser_download_url:url,state:'uploaded',size:3,digest:'sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'}
const feed={tag_name:'0.10',draft:false,prerelease:false,assets:[asset]}
test('Stable release metadata fixed to Windows x64',async()=>{
  const version=await update.latest('0.9.0',undefined,async target=>{assert.equal(target,'https://api.github.com/repos/shengbomax/wudengcha/releases/latest');return JSON.stringify(feed)})
  assert.ok(version.available);assert.ok(!update.newer('0.10','0.10.0'))
  assert.ok(!update.parseRelease(feed,'0.11.0').available)
  for (const diff of [{prerelease:true},{draft:true},{tag_name:'0.2-rc1'},{assets:[]},{assets:[asset,asset]}]) {
    assert.throws(()=>update.parseRelease({...feed,...diff},'0.2'))
  }
  for (const invalid of [{size:0},{size:1e10},{digest:null},{name:'unrelated.dmg'},{browser_download_url:url+'?foo'}]){
    assert.throws(()=>update.parseRelease({...feed,assets:[{...asset,...invalid}]},'0.2'))
  }
})
test('Fail closed on untrusted redirect targets',()=>{
  assert.ok(update.allowedRedirect(new URL('https://release-assets.githubusercontent.com/example')))
  for(const value of ['file:///tmp/example','https://objects.githubusercontent.com.example.org/file','https://me@objects.githubusercontent.com/file']){
    assert.ok(!update.allowedRedirect(new URL(value)))
  }
})
// All file and installer-path tests run on Windows only. Their payload is three synthetic text bytes.
test('Windows staging rejects corrupt, short, long and redirected bodies', {skip:process.platform!=='win32'},async()=>{
  const root=await fs.mkdtemp(path.join(os.tmpdir(),'wdc-test-'))
  const info=update.parseRelease(feed,'0.2')
  const run=fn=>update.download(info,root,new AbortController().signal,()=>{},fn)
  try{
    for(const sample of ['a','abd','abcd'])await assert.rejects(run(async()=>new Response(sample)))
    await assert.rejects(run(async()=>new Response(null,{status:302,headers:{location:'https://example.org'}})))
    assert.deepEqual(await fs.readdir(root),[])
    const file=await run(async()=>new Response('abc'))
    assert.ok(await update.verifyFile(file.file,info))
    await fs.writeFile(file.file,'xyz')
    assert.ok(!await update.verifyFile(file.file,info))
  }finally{await fs.rm(root,{force:true,recursive:true})}
})
