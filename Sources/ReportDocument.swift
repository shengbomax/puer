import Foundation

/// A standalone Word file with named paragraph styles. Only source URLs drawn
/// from the original result set become links. Model-supplied text is always escaped.
enum ReportDocument {
    static func line(_ raw: String) -> String {
        String(raw.drop(while:{$0 == "#" || $0 == " "})).replacingOccurrences(of:"**",with:"")
    }
    static func xml(_ value:String)->String {
        String(value.unicodeScalars.filter {
            $0.value >= 32 && $0.value != 0xFFFE && $0.value != 0xFFFF
        }).replacingOccurrences(of:"&",with:"&amp;").replacingOccurrences(of:"<",with:"&lt;")
            .replacingOccurrences(of:">",with:"&gt;").replacingOccurrences(of:"\"",with:"&quot;")
            .replacingOccurrences(of:"'",with:"&apos;")
    }
    private static let header = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"#
    private static let word = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
    private static let rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    private static let types = "http://schemas.openxmlformats.org/package/2006/relationships"
    static func parts(_ report: AnalysisReport) -> [String:String] {
        let styles:[(String,String,Int,String,Bool,Int,Int)]=[
            ("Normal","Normal",22,"192729",false,0,125),
            ("Title","Title",37,"000000",true,0,130),
            ("Heading1","heading 1",27,"065E5A",true,190,85),
            ("Meta","Scope",19,"505E60",false,0,65),
            ("Source","Source",20,"202F31",true,65,40),
            ("URL","Source address",18,"055C61",false,0,75)]
        var defs="<w:styles xmlns:w=\"\(word)\">"
        for (id,name,size,color,bold,before,after) in styles {
            let normal = id == "Normal"
            let def = normal ? " w:default=\"1\"":""
            let base = normal ? "" : "<w:basedOn w:val=\"Normal\"/>"
            let together = bold ? "<w:keepNext/><w:keepLines/>":""
            let weight = bold ? "<w:b/><w:bCs/>":""
            defs += """
            <w:style w:type="paragraph" w:styleId="\(id)"\(def)><w:name w:val="\(name)"/>\(base)<w:qFormat/>
            <w:pPr>\(together)<w:widowControl/><w:spacing w:before="\(before)" w:after="\(after)" w:line="315" w:lineRule="auto"/></w:pPr>
            <w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:eastAsia="Heiti SC"/>\(weight)<w:color w:val="\(color)"/><w:sz w:val="\(size)"/><w:lang w:val="en-US" w:eastAsia="zh-CN"/></w:rPr></w:style>
            """
        }
        defs += "</w:styles>"
        var body=""
        var links="<Relationships xmlns=\"\(types)\"><Relationship Id=\"rIdStyles\" Type=\"\(rel)/styles\" Target=\"styles.xml\"/>"
        func paragraph(_ raw:String, _ style:String, reference:Int?=nil) {
            var run="<w:r><w:t xml:space=\"preserve\">\(xml(raw))</w:t></w:r>"
            if let n=reference,let url=URL(string:raw),PreviewURL.permits(url) {
                links += "<Relationship Id=\"src\(n)\" Type=\"\(rel)/hyperlink\" Target=\"\(xml(raw))\" TargetMode=\"External\"/>"
                run="<w:hyperlink r:id=\"src\(n)\">\(run)</w:hyperlink>"
            }
            body += "<w:p><w:pPr><w:pStyle w:val=\"\(style)\"/></w:pPr>\(run)</w:p>"
        }
        paragraph(report.title,"Title")
        for value in report.scope.split(whereSeparator:\.isNewline) {paragraph(String(value),"Meta")}
        if let issue=report.warning {paragraph(issue,"Meta")}
        for value in report.body.split(whereSeparator:\.isNewline) {
            let raw=String(value).trimmingCharacters(in:.whitespaces)
            if !raw.isEmpty {paragraph(line(raw),raw.hasPrefix("#") ? "Heading1":"Normal")}
        }
        paragraph("来源","Heading1")
        for item in report.evidence.items {
            paragraph("[\(item.number)]  \(item.title)    ·    \(item.source)","Source")
            paragraph(item.url,"URL",reference:item.number)
        }
        let doc="""
        <w:document xmlns:w="\(word)" xmlns:r="\(rel)"><w:body>\(body)
        <w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1190" w:bottom="1190" w:left="1240" w:right="1240" w:header="600" w:footer="600" w:gutter="0"/></w:sectPr>
        </w:body></w:document>
        """
        let content="""
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
        <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
        <Default Extension="xml" ContentType="application/xml"/>
        <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
        <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
        </Types>
        """
        return ["[Content_Types].xml":header+content,
                "_rels/.rels":header+"<Relationships xmlns=\"\(types)\"><Relationship Id=\"rDoc\" Type=\"\(rel)/officeDocument\" Target=\"word/document.xml\"/></Relationships>",
                "word/styles.xml":header+defs, "word/document.xml":header+doc,
                "word/_rels/document.xml.rels":header+links+"</Relationships>"]
    }
    static func save(_ report: AnalysisReport,at target:URL) throws {
        try saveParts(parts(report),at:target)
    }
    static func saveParts(_ contents:[String:String],at target:URL)throws{
        let legal:Set<String>=["[Content_Types].xml","_rels/.rels","word/styles.xml","word/document.xml","word/_rels/document.xml.rels"]
        guard Set(contents.keys)==legal else {throw AIError("Word 文档结构不完整。")}
        let files=FileManager.default
        let root=files.temporaryDirectory.appendingPathComponent("WudengchaWord-"+UUID().uuidString,isDirectory:true)
        try files.createDirectory(at:root,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer {try? files.removeItem(at:root)}
        for (name,xml) in contents {
            let path=root.appendingPathComponent(name)
            try files.createDirectory(at:path.deletingLastPathComponent(),withIntermediateDirectories:true)
            try Data(xml.utf8).write(to:path)
        }
        let proc=Process()
        proc.executableURL=URL(fileURLWithPath:"/usr/bin/zip")
        proc.currentDirectoryURL=root
        proc.environment=["PATH":"/usr/bin:/bin"]
        proc.arguments=["-q","-X","report.zip"]+contents.keys.sorted()
        proc.standardInput=FileHandle.nullDevice
        proc.standardError=FileHandle.nullDevice
        proc.standardOutput=FileHandle.nullDevice
        try proc.run()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else {throw AIError("无法创建 Word 文档。")}
        try Data(contentsOf:root.appendingPathComponent("report.zip")).write(to:target,options:.atomic)
    }
}
