'use strict'
const {contextBridge,ipcRenderer}=require('electron')
contextBridge.exposeInMainWorld('puerAccount',Object.freeze({
  call:request=>ipcRenderer.invoke('puer:account',request)
}))

contextBridge.exposeInMainWorld('puerHost',Object.freeze({language:process.argv.includes('--puer-language=en')?'en':'zh'}))
