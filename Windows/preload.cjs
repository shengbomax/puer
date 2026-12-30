'use strict'
const {contextBridge,ipcRenderer}=require('electron')
const methods=['language','account','start','search','preview','bounds','hide','openPage','portal','openHarness','antigravityStatus','verify','select','disconnect',
  'automatic','suggest','configure','approveReport','report','exportDoc','cancel','save','feedback','library','importList','remove','mark',
  'update','install','releases','agree','history','studio','plan','retry','forgetPhone']
const api={}
for (const name of methods) {
  api[name]=async data=>{
    const result=await ipcRenderer.invoke('desk:'+name,data)
    if(!result.ok) throw Error(result.note)
    return result.value
  }
}
api.listen=callback=>{ipcRenderer.on('desk:notice',(_,event)=>callback(event))}
contextBridge.exposeInMainWorld('desk',Object.freeze(api))

contextBridge.exposeInMainWorld('puerHost',Object.freeze({language:process.argv.includes('--puer-language=en')?'en':'zh'}))
