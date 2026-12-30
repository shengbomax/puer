/* WordprocessingML. All paths and link targets originate in the trusted host. */
'use strict'
function ResearchWord(report){
  const word='http://schemas.openxmlformats.org/wordprocessingml/2006/main'
  const rel='http://schemas.openxmlformats.org/officeDocument/2006/relationships'
  const pkg='http://schemas.openxmlformats.org/package/2006/relationships'
  const header='<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
  const escape=value=>String(value??'').replace(/[\x00-\x08\x0b-\x1f\ufffe\uffff]/g,' ').replace(/&/g,'&amp;')
    .replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;').replace(/'/g,'&apos;')
  const date=v=>v?v.slice(0,10):'未注明'
  const run=(s,link=false)=>'<w:r>'+(link?'<w:rPr><w:color w:val="096253"/><w:u w:val="single"/></w:rPr>':'')+
    '<w:t xml:space="preserve">'+escape(s)+'</w:t></w:r>'
  const anchor=(name,text)=>'<w:hyperlink w:anchor="'+name+'">'+run(text,true)+'</w:hyperlink>'
  let body='',number=0
  function line(style,content,mark=''){
    const seq=number++
    body+='<w:p><w:pPr><w:pStyle w:val="'+style+'"/></w:pPr>'+
      (mark?'<w:bookmarkStart w:id="'+seq+'" w:name="'+mark+'"/>':'')+content+
      (mark?'<w:bookmarkEnd w:id="'+seq+'"/>':'')+'</w:p>'
  }
  function paragraph(style,text){line(style,run(text))}
  function relationship(id,type,target,external=false){
    return '<Relationship Id="'+id+'" Type="'+rel+'/'+type+'" Target="'+escape(target)+'"'+(external?' TargetMode="External"':'')+'/>'
  }
  let links=relationship('rStyles','styles','styles.xml')
  if(report.personal){
    const info=report.personal
    paragraph('Title','个人隐私查询报告')
    paragraph('Source','免责声明')
    paragraph('Normal',info.notice)
    paragraph('Meta','普尔查　·　'+info.when.slice(0,19).replace('T',' ')+' UTC　·　'+
      (info.provider?'AI 辅助分析 · '+info.provider:'本机整理，未使用 AI'))
    for(const [heading,lines] of info.details){
      paragraph('Section',heading)
      for(const text of lines)paragraph('Normal',text)
    }
    if(info.advice.length){
      paragraph('Section','AI 解读与防护建议')
      paragraph('Meta','由脱敏摘要生成。请按本机查询结果核实，不能据此认定资料已泄露。')
      for(const [heading,[text]] of info.advice){
        paragraph('Source',heading)
        paragraph('Normal',text)
      }
    }
    paragraph('Section','个人复查清单')
    for(const item of info.tips)paragraph('Normal','□　'+item)
    paragraph('Meta','资料来源　ipify 和 ipwho.is 仅用于本人出口查询。电话号段由本机 phonenumbers 数据匹配。查询流程参考 GhostTrack。')
  } else {
  const accepted=report.accepted.length
  paragraph('Label','雾 灯 查     /     公开信息研究                                   '+date(report.when))
  paragraph('Title',report.name)
  if(report.objective)paragraph('Normal',report.objective)
  paragraph('Meta',accepted?'已人工确认 '+accepted+' 条结论    ·    '+report.refs.length+' 段原文    ·    引用编号可跳转至短引':'资料清单    ·    目前没有可采用的结论    ·    网页标题仅供回查')
  if(accepted){
    paragraph('Section',report.accepted.some(a=>a.unavailable)?'确认记录与检查状态':'已核对的结论')
    report.accepted.forEach((a,i)=>{
      line('Normal',run((a.unavailable?'【历史结论，最近检查受阻】 ':'')+(i+1)+'    '+a.text+'  ')+a.numbers.map(n=>anchor('Source'+n,'['+n+'] ')).join(''),'Claim'+(i+1))
      paragraph('Meta','适用时间  '+(a.date||'未注明')+'    ·    '+a.id+' / 第 '+a.rev+' 版    ·    人工确认于 '+date(a.confirmed))
    })
    paragraph('Section','来源与原文')
  }else paragraph('Section','待查资料')
  const list=accepted?report.refs:report.materials
  list.forEach((r,i)=>{
    const n=i+1
    line('Source',run('['+n+']    '+r.title),'Source'+n)
    if(r.bibliography)paragraph('Meta','索引书目（请核对原文）    '+r.bibliography)
    if(accepted)paragraph('Quote','“'+r.exact+'”')
    const info=accepted?
      r.quote+' / 第 '+r.version+' 版    ·    摘于 '+date(r.when)+(r.lastCheck?'    ·    上次检查成功 '+date(r.lastCheck):'')+
      (r.unavailable?'    ·    最近检查受阻，未验证当前版本':''):'收录于 '+date(r.when)+'    ·    '+r.review
    line('Meta',run(info+'    ')+(accepted?anchor('Claim'+r.first,'返回结论 '+r.first):''))
    links+=relationship('rLink'+n,'hyperlink',r.url,true)
    line('Address','<w:hyperlink r:id="rLink'+n+'">'+run(r.url,true)+'</w:hyperlink>')
  })
  if(report.questions.length){
    paragraph('Section','附录  ·  未决问题')
    paragraph('Meta','以下内容尚未采用，请逐条复核。')
    report.questions.forEach(q=>paragraph('Normal',q.id+'    '+q.status+'    '+q.text+(q.reason?'  （'+q.reason+'）':'')))
  }
  }
  const defs=[
    ['Normal',22,'1C302D',false,0,110],
    ['Title',40,'183C35',true,0,175],
    ['Section',28,'155948',true,300,130],
    ['Meta',18,'516762',false,5,105],
    ['Label',19,'836125',true,0,150],
    ['Quote',21,'283C39',false,30,100],
    ['Source',22,'1E4941',true,150,65],
    ['Address',18,'135449',false,5,165]
  ].map(([key,size,color,bold,before,after])=>'<w:style w:type="paragraph" w:styleId="'+key+'"'+(key==='Normal'?' w:default="1"':'')+'>'+
    '<w:name w:val="'+(key==='Section'?'heading 1':key)+'"/>'+(key==='Normal'?'':'<w:basedOn w:val="Normal"/>')+'<w:qFormat/>'+
    '<w:pPr>'+(bold?'<w:keepNext/><w:keepLines/>':'')+'<w:widowControl/>'+
    (key==='Quote'?'<w:pBdr><w:left w:val="single" w:sz="16" w:space="9" w:color="B69E64"/></w:pBdr>':'')+
    '<w:spacing w:before="'+before+'" w:after="'+after+'" w:line="330" w:lineRule="auto"/>'+
    (key==='Quote'?'<w:ind w:left="260" w:right="160"/>':'')+'</w:pPr>'+
    '<w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:eastAsia="Microsoft YaHei"/>'+(bold?'<w:b/>':'')+
    '<w:color w:val="'+color+'"/><w:sz w:val="'+size+'"/><w:lang w:val="en-US" w:eastAsia="zh-CN"/></w:rPr></w:style>').join('')
  const rels=content=>header+'<Relationships xmlns="'+pkg+'">'+content+'</Relationships>'
  return {
    '[Content_Types].xml':header+'<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'+
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>'+
      '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'+
      '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/></Types>',
    '_rels/.rels':rels(relationship('rDoc','officeDocument','word/document.xml')),
    'word/styles.xml':header+'<w:styles xmlns:w="'+word+'">'+defs+'</w:styles>',
    'word/document.xml':header+'<w:document xmlns:w="'+word+'" xmlns:r="'+rel+'"><w:body>'+body+
      '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1210" w:bottom="1180" w:left="1290" w:right="1290" w:header="540" w:footer="540" w:gutter="0"/></w:sectPr></w:body></w:document>',
    'word/_rels/document.xml.rels':rels(links)
  }
}
if(typeof module!=='undefined')module.exports=ResearchWord
