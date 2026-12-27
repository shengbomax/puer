'use strict'
const {contextBridge,ipcRenderer}=require('electron')
contextBridge.exposeInMainWorld('studio',Object.freeze({call:request=>ipcRenderer.invoke('wudengcha:studio',request)}))
