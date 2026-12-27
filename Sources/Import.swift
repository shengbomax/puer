import Foundation
extension Batch {
    static func files(_ urls:[URL])->Batch {
        var batch=Batch()
        var left=40000000
        for url in urls {
            do {
                let values=try url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey])
                guard values.isRegularFile==true,let size=values.fileSize,size<=10000000,size<=left else {
                    batch.failures.append(url.lastPathComponent+"（文件或批次过大）");continue
                }
                let f=try FileHandle(forReadingFrom:url)
                defer {try? f.close()}
                guard let data=try f.read(upToCount:10000001), data.count<=10000000, let str=String(data:data,encoding:.utf8) else {
                    batch.failures.append(url.lastPathComponent+"（请用 UTF-8 编码）");continue
                }
                left-=data.count
                let count=batch.rows.count
                batch.parse(str,ext:url.pathExtension.lowercased())
                if count==batch.rows.count {batch.failures.append(url.lastPathComponent+"（没有可用记录）")}
            } catch {batch.failures.append(url.lastPathComponent+"（无法读取）")}
        }
        return batch
    }
    static func sample()->[Entry] {
        let urls=["sample.csv","demo-maigret.json","demo-detectdee.txt"].compactMap{Bundle.main.url(forResource:$0,withExtension:nil)}
        return files(urls).merged(with:[]).list
    }
}
