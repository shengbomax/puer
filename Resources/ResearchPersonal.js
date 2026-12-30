/* Ephemeral personal lookup. Runs in the privileged app process, never in a
 * remote web page. Nothing here is part of a project, search or AI history. */
'use strict'
const ResearchPersonal=(()=>{
  const notice='我的查询功能基于GitHub开源项目，仅用于查询个人隐私数据，请勿用于非法用途'
  const ensure=(ok,message)=>{if(!ok)throw Error(message)}
  const kinds=['移动号码','固定电话','网络电话','免费电话','高资费号码','个人号码','分摊付费号码','寻呼号码','统一接入号码','语音信箱']
  const now=()=>new Date().toISOString()
  const displayTime=v=>v.slice(0,19).replace('T',' ')+' UTC'
  function label([labels,values],number){
    for(let n=Math.min(9,number.length);n>0;n--){
      const key=Number(number.slice(0,n))
      let low=0,high=values.length/2-1
      while(low<=high){
        const mid=(low+high)>>>1,value=values[mid*2]
        if(key===value)return labels[values[mid*2+1]]
        if(key<value)high=mid-1
        else low=mid+1
      }
    }
    return ''
  }
  function phone(raw,region){
    const db=typeof ResearchPhoneData!=='undefined'?ResearchPhoneData:require('./ResearchPhoneData.js')
    const text=typeof raw==='string'?raw.normalize('NFKC').trim():''
    const err='请检查本人号码和区号。国际号码请以 + 或 00 开头。'
    ensure(text.length<=44&&/^\+?[0-9 ()-]+$/.test(text)&&/^[A-Z]{2}$/.test(region)&&db.regions[region],err)
    const digits=text.replace(/\D/g,'')
    const international=text.startsWith('+')||digits.startsWith('00')
    const number=international?(text.startsWith('+')?digits:digits.slice(2)):digits
    const cc=international?[1,2,3].map(n=>number.slice(0,n)).find(k=>db.codes[k]):
      Object.keys(db.codes).find(k=>db.codes[k].includes(region))
    ensure(cc&&number.length<=18,err)
    const national=international?number.slice(cc.length):number
    const options=[]
    for(const id of db.codes[cc]){
      const [name,leading,prefix,transform,patterns]=db.regions[id]
      const candidates=new Set([national])
      if(prefix){
        const rule=new RegExp('^(?:'+prefix+')'),m=national.match(rule)
        if(m&&m[0]){
          const replacement=transform&&m.length>1&&m[m.length-1]?transform.replace(/\\(\d)/g,'$$$1'):''
          candidates.add(national.replace(rule,replacement))
        }
      }
      for(const local of candidates){
        if(local.length<4||cc.length+local.length>15)continue
        if(leading&&!new RegExp('^(?:'+leading+')').test(local))continue
        const match=patterns.map(p=>p&&new RegExp('^(?:'+p+')$').test(local))
        const index=match.findIndex(Boolean)
        if(index<0)continue
        const kind=match[0]&&match[1]?'固定或移动号码':kinds[index]
        options.push({cc,local,id,name,kind,leading:!!leading,geographic:index<2})
        break
      }
    }
    ensure(options.length,err)
    const hit=options.find(x=>x.leading)||options[0]
    const full=cc+hit.local
    const hidden=hit.local.length>=8?hit.local.slice(0,2)+'••••'+hit.local.slice(-2):'••••'
    return {masked:'+'+cc+' '+hidden,cc,id:hit.id,country:hit.name,kind:hit.kind,
      area:hit.geographic?label(db.geo,full):'',carrier:label(db.carrier,full),
      zone:label(db.zone,full),version:db.version,time:now()}
  }
  // Both hosts validate the IP with their network stack first. These additional
  // checks reject non-public and documentation addresses before the second call.
  function ip(value){
    const bad='未取得可分析的公网 IP。请检查当前网络后重试。'
    ensure(typeof value==='string'&&value.length<=45&&/^[0-9a-f:.]+$/i.test(value),bad)
    if(!value.includes(':')){
      const octets=value.split('.')
      ensure(octets.length===4&&octets.every(v=>/^(?:0|[1-9]\d{0,2})$/.test(v)&&Number(v)<=255),bad)
      const [a,b,c]=octets.map(Number)
      ensure(a>0&&a<224&&a!==10&&a!==127&&!(a===100&&b>=64&&b<128)&&!(a===169&&b===254)&&
        !(a===172&&b>=16&&b<=31)&&!(a===192&&(b===168||b===0&&(c===0||c===2)||b===88&&c===99))&&
        !(a===198&&(b===18||b===19||b===51&&c===100))&&!(a===203&&b===0&&c===113),bad)
      return {version:4,masked:a+'.'+b+'.•••.•••',key:value}
    }
    const sides=value.toLowerCase().split('::')
    ensure(sides.length<=2,bad)
    const blocks=sides.map(s=>s?s.split(':'):[])
    const all=blocks.flat()
    ensure(all.every(x=>/^[0-9a-f]{1,4}$/.test(x))&&(sides.length===1?all.length===8:all.length<8),bad)
    const words=[...blocks[0],...Array(8-all.length).fill('0'),...(blocks[1]||[])].map(x=>parseInt(x,16))
    const [a,b]=words
    ensure(a>=0x2000&&a<0x4000&&!(a===0x2001&&(b===0xdb8||b<0x200))&&a!==0x2002&&(a&0xfff0)!==0x3ff0,bad)
    return {version:6,masked:a.toString(16)+':••••:…',key:words.join('.')}
  }
  const plain=value=>typeof value==='string'&&value.length<=96&&/^[\p{L}\p{M}\p{N} .,'’&()\/_+-]+$/u.test(value)&&
    !/(?:\d{1,3}\.){3}\d{1,3}|\d{7}/.test(value)?value.trim():''
  function network(reply,source){
    const message='服务方返回的地址或网络资料不一致，已停止分析。'
    ensure(reply?.success===true&&ip(reply.ip).key===ip(source).key,message)
    const c=reply.connection||{}
    const code=typeof reply.country_code==='string'&&/^[A-Z]{2}$/.test(reply.country_code)?reply.country_code:''
    const country=plain(reply.country),region=plain(reply.region),city=plain(reply.city)
    const area=[...new Set([country,region,city].filter(Boolean))].join(' · ')
    const asn=Number.isSafeInteger(c.asn)&&c.asn>0&&c.asn<=4294967295?'AS'+c.asn:''
    const isp=plain(c.isp)||plain(c.org)
    ensure(area||isp||asn,message)
    return {area,code,asn,isp,zone:plain(reply.timezone?.id),time:now()}
  }
  function comparison(net,num){
    if(!net?.code||!num?.id)return '缺少可比较的国家或地区信息'
    return net.code===num.id?'国家或地区代码相同':'国家或地区代码不同'
  }
  // Only boolean properties, fixed labels and a family number may cross the
  // provider boundary. Never interpolate service strings or user input here.
  function prompt(family,net,num){
    const yes=v=>v?'有':'无'
    return [
      '请以中文给本人写一份个人隐私查询报告。只使用以下脱敏事实，不猜测姓名、住址、身份、泄露事件或实时位置。无需联网，不调用其他工具。',
      '出口类型为 IPv'+family+'。粗略区域记录'+yes(net.area)+'，运营商记录'+yes(net.isp)+'，自治系统记录'+yes(net.asn)+'。',
      '电话类型为'+num.kind+'。号段地区记录'+yes(num.area)+'，初始运营商记录'+yes(num.carrier)+'。',
      '两项比对结果为'+comparison(net,num)+'。考虑动态地址、代理分流、漫游、携号转网等限制。',
      '只返回一个 JSON 对象，键为 network、phone、combined、actions、review。各段用 2 至 4 句具体、易懂的话，依次解释网络可见性、号段可见性、两项同时公开的影响、优先防护步骤、怎样复查。写出能确定和无法确定的内容。不要提供网址、联系方式或要求透露私密内容。'
    ].join('\n')
  }
  const subtitles={network:'公网 IP 能透露什么',phone:'手机号能透露什么',combined:'两项信息同时公开的影响',actions:'建议先做的事',review:'怎样复查'}
  function answer(value){
    const msg='AI 回复格式异常或含不适合展示的信息。已保留本机报告，请重新预览后再试。'
    ensure(typeof value==='string'&&value.length<=14000,msg)
    let obj
    try{obj=JSON.parse(value.trim().replace(/^```(?:json)?\s*/i,'').replace(/\s*```$/,''))}catch{throw Error(msg)}
    return Object.entries(subtitles).map(([key,title])=>{
      const text=obj?.[key]
      ensure(typeof text==='string'&&text.trim().length>=6&&text.length<=1400&&
        !/https?:|www\.|<|>|\u0000|[\u202a-\u202e\u2066-\u2069]|\d{1,3}(?:\.\d{1,3}){3}|(?:[a-f0-9]{0,4}:){2,}|(?:\d[\s().+-]*){7}|[\w.+-]+@/i.test(text.normalize('NFKC')),msg)
      return [title,text.trim()]
    })
  }
  function report(s){
    const {num,exit,net,advice,provider}=s
    const details=[]
    if(exit)details.push(['我的公网 IP',[
      '本次出口　'+exit.masked+'　IPv'+exit.version+'　·　ipify　'+displayTime(exit.time),
      ...(net?['大致区域　'+(net.area||'未提供'),'网络运营商　'+(net.isp||'未提供')+'　'+net.asn,
        '参考时区　'+(net.zone||'未提供')+'　·　ipwho.is　'+displayTime(net.time)]:['未取得网络归属资料。']),
      '这是单次请求的出口。代理分流、共享网络和动态分配都可能改变它，归属区域无法定位到本人或街道。'
    ]])
    if(num)details.push(['我的手机号',[
      '本机匹配　'+num.masked+'　·　'+num.kind+'　·　'+num.country,
      '号段参考地区　'+(num.area||'无更细记录')+'　·　参考时区　'+(num.zone||'未提供'),
      '号段初始运营商　'+(num.carrier||'未收录')+'　·　phonenumbers '+num.version+'　'+displayTime(num.time),
      '号段符合编制规则不代表正在使用，携号转网可能改变运营商。无法据此判断机主身份或实时位置。'
    ]])
    if(num&&net)details.push(['本机交叉核对',[comparison(net,num)+'。这项比较不能证明身份、实际所在地或资料已经泄露。公开资料中同时出现号码和出口地址时，旁人可能更容易将两条记录关联起来。']])
    const adviceParts=advice?advice.map(([title,text])=>[title,[text]]):[]
    return {notice,when:now(),provider:advice?provider:'',details,advice:adviceParts,
      tips:[...(exit?['分享网络日志或截图前遮盖地址。更换网络后重新检测，确认需要保护的出口。']:[]),
            ...(num?['检查简历、公开主页和账号找回方式，移除不需要公开的号码，避免将验证码转交他人。']:[]),
            ...(exit&&num?['如需检查两项是否出现在同一份材料，请使用本机资料自查。保存报告后妥善保管文件。']:[])]}
  }
  function session(){
    let s=null
    const check=d=>ensure(s&&d.sid===s.sid,'本次隐私查询已清空，请重新确认。')
    const touch=()=>{s.rev++;s.preview=null;s.advice=null;s.provider=''}
    function view(){
      return {sid:s.sid,rev:s.rev,num:s.num,exit:s.exit,net:s.net,report:report(s)}
    }
    function apply(op,d={}){
      if(op==='personalClear'){if(!d.sid||s?.sid===d.sid)s=null;return true}
      if(op==='personalOpen'){
        ensure(d.consent===true&&typeof d.sid==='string'&&d.sid,'请先阅读免责声明并确认仅查询本人信息。')
        s={sid:d.sid,rev:0,exit:null,net:null,num:null,preview:null,address:'',advice:null}
        return view()
      }
      check(d)
      switch(op){
        case 'personalPhone':
          touch();s.num=null
          if(d.number)s.num=phone(d.number,d.region)
          return view()
        case 'personalStart':
          ensure(d.confirmed===true,'请确认本次 IP 查询。')
          touch();s.address='';s.exit=s.net=null;s.run=d.run
          return view()
        case 'personalFound':{
          ensure(d.run&&d.run===s.run&&!s.address,'本次出口检测已取消。')
          const {version,masked}=ip(d.address)
          touch();s.address=d.address;s.exit={version,masked,time:now()}
          return view()
        }
        case 'personalTarget':
          ensure(s.address&&d.confirmed===true&&!s.net&&d.run,'请先获取自己的公网 IP。')
          s.run=d.run
          return s.address
        case 'personalReveal':return s.address
        case 'personalMatched':
          ensure(s.address&&d.run&&s.run===d.run&&!s.net,'已停止本次归属分析。')
          s.net=network(d.result,s.address);touch()
          return view()
        case 'personalState':return view()
        case 'personalCancel':s.run='';s.preview=null;return true
        case 'personalPreview':
          ensure(d.provider&&d.rev===s.rev&&s.net&&s.num,'请先完成本人 IP 和手机号查询，再预览发送内容。')
          s.preview={key:d.key,provider:d.provider,rev:s.rev,prompt:prompt(s.exit.version,s.net,s.num)}
          return {...s.preview}
        case 'personalSend':
          ensure(d.confirmed===true&&s.preview&&s.preview.key===d.key&&s.preview.rev===s.rev&&
            d.provider===s.preview.provider&&!s.preview.sent,'请重新预览并确认本次发送。')
          s.preview.sent=true
          return s.preview.prompt
        case 'personalAnswer':
          ensure(s.preview?.sent&&s.preview.key===d.key&&d.provider===s.preview.provider&&s.preview.rev===s.rev,'已取消或已切换 AI 服务。')
          s.preview=null
          s.advice=answer(d.answer);s.provider=d.provider;s.rev++
          return view()
        case 'personalWord':
          ensure(d.rev===s.rev&&(s.exit||s.num),'查询结果已变更，请重新导出。')
          return report(s)
        default:throw Error('不支持这项隐私操作。')
      }
    }
    return {apply}
  }
  return {notice,phone,ip,network,session}
})()
if(typeof module!=='undefined')module.exports=ResearchPersonal
