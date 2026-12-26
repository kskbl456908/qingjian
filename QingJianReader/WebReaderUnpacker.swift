import Foundation

enum WebReaderUnpacker {
    private static let folderName = "WebReader"
    private static let markerName = ".qj_unpack_done_v1"

    static func targetDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent(folderName, isDirectory: true)
    }

    static func prepareWebRoot() -> URL? {
        let fm = FileManager.default
        let targetDir = targetDirectory()
        let marker = targetDir.appendingPathComponent(markerName)
        let indexURL = targetDir.appendingPathComponent("index.html")
        let jszipURL = targetDir.appendingPathComponent("vendor/jszip.min.js")

        if fm.fileExists(atPath: marker.path)
            && fm.fileExists(atPath: indexURL.path)
            && fm.fileExists(atPath: jszipURL.path) {
            return targetDir
        }

        guard let tarURL = Bundle.main.url(forResource: "WebReader", withExtension: "tar"),
              let tarData = try? Data(contentsOf: tarURL) else {
            return nil
        }

        try? fm.removeItem(at: targetDir)
        do {
            try fm.createDirectory(at: targetDir, withIntermediateDirectories: true)
            try extractTar(data: tarData, into: targetDir)
            guard fm.fileExists(atPath: indexURL.path), fm.fileExists(atPath: jszipURL.path) else {
                return nil
            }
            try Data("1".utf8).write(to: marker)
            return targetDir
        } catch {
            return nil
        }
    }

    private static func extractTar(data: Data, into destDir: URL) throws {
        let blockSize = 512
        var offset = 0
        let total = data.count
        let fm = FileManager.default

        while offset + blockSize <= total {
            let header = data.subdata(in: offset..<(offset + blockSize))
            if header.allSatisfy({ $0 == 0 }) { break }

            let name = readAsciiField(data: data, start: offset, length: 100)
            let prefix = readAsciiField(data: data, start: offset + 345, length: 155)
            let relPathRaw = prefix.isEmpty ? name : "\(prefix)/\(name)"
            let sizeStrRaw = readAsciiField(data: data, start: offset + 124, length: 12)
            let fileSize = Int(sizeStrRaw, radix: 8) ?? 0
            let typeByte = data[offset + 156]

            let padded = ((max(0, fileSize) + blockSize - 1) / blockSize) * blockSize
            let nextOffset = offset + blockSize + padded

            let cleanRel = relPathRaw.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let safe = !cleanRel.isEmpty && !cleanRel.contains("..") && fileSize >= 0
            let dataStart = offset + blockSize
            let dataEnd = dataStart + fileSize

            if safe, dataEnd <= total {
                let destURL = destDir.appendingPathComponent(cleanRel)
                if typeByte == 53 {
                    try? fm.createDirectory(at: destURL, withIntermediateDirectories: true)
                } else if typeByte == 0 || typeByte == 48 {
                    let parent = destURL.deletingLastPathComponent()
                    try? fm.createDirectory(at: parent, withIntermediateDirectories: true)
                    let content = data.subdata(in: dataStart..<dataEnd)
                    try content.write(to: destURL, options: .atomic)
                }
            }
            if nextOffset <= offset { break }
            offset = nextOffset
        }
    }

    private static func readAsciiField(data: Data, start: Int, length: Int) -> String {
        let slice = data.subdata(in: start..<(start + length))
        guard let raw = String(data: slice, encoding: .utf8) else { return "" }
        return (raw.components(separatedBy: "\u{0}").first ?? "")
            .trimmingCharacters(in: .whitespaces)
    }
}
