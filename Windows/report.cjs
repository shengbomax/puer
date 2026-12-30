'use strict'
const {Document,Paragraph,TextRun,HeadingLevel,Packer}=require('docx')
function doc(report) {
  const blocks=[]
  const text=(s,size=22,bold=false,color='203638')=>new TextRun({text:s,size,bold,color,font:'Microsoft YaHei'})
  const paragraph=(content,style={})=>new Paragraph({children:[content],spacing:{line:348,after:130},...style})
  blocks.push(paragraph(text('普尔查 · 检索报告',40,true),{heading:HeadingLevel.TITLE}))
  blocks.push(paragraph(text(report.provider+'   /   '+new Date(report.created).toLocaleDateString('zh-CN'),19,false,'647779')))
  if (report.warning)blocks.push(paragraph(text(report.warning,21,true,'99571C')))
  for(const line of report.body.split(/\r?\n/)) {
    if(!line.trim())continue
    const heading=/^#{1,4}\s/.test(line)
    const value=line.replace(/^#{1,4}\s*/,'').replace(/\*\*/g,'').replace(/[\u0000-\u0008\u000b-\u001f]/g,'')
    blocks.push(paragraph(text(value,heading?28:22,heading),heading?{heading:HeadingLevel.HEADING_2,keepNext:true}:{}))
  }
  blocks.push(paragraph(text('可核对的公开来源',28,true),{heading:HeadingLevel.HEADING_2,keepNext:true}))
  for(const row of report.items){
    blocks.push(paragraph(text('['+row.number+'] '+row.title+'  ·  '+row.source,21,true),{keepNext:true}))
    blocks.push(paragraph(text(row.url,19,false,'316769')))
    if(row.snippet)blocks.push(paragraph(text(row.snippet,20,false,'4C6064')))
  }
  blocks.push(paragraph(text('依据检索摘要生成，未读取原网页全文。请按编号核查，不应据同名判断身份。',18,false,'647779')))
  return Packer.toBuffer(new Document({creator:'普尔查',title:'公开检索报告',sections:[{children:blocks}]}))
}
module.exports={doc}
