'use strict'
const fs=require('node:fs')
const path=require('node:path')
const {createHash}=require('node:crypto')
const {packageName}=require('../platform.cjs')
const os=process.platform
const arch=process.env.PUER_ARCH
const formats=os==='linux'?['deb','rpm','tar.xz']:['exe']
const sha=b=>createHash('sha256').update(b).digest('hex')
for(const format of formats){
  const name=packageName(require('../package.json').version,{os,arch,format})
  const file=path.join(__dirname,'..','dist',name)
  const data=fs.readFileSync(file)
  if(data.length<10_000_000||data.length>240_000_000)throw Error('Invalid length')
  const parts=[]
  for(let start=0;start<data.length;start+=8388608){
    const b=data.subarray(start,start+8388608)
    parts.push({start,size:b.length,sha256:sha(b)})
  }
  console.log('PUER_VERIFIED '+JSON.stringify({name,size:data.length,sha256:sha(data),parts}))
}
