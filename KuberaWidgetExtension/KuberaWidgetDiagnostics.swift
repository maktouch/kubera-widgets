import Foundation

enum KuberaWidgetDiagnostics {
    static func log(_ message: String) {
        let line = "\(Date().formatted(date: .numeric, time: .standard)) \(message)\n"
        let directory = FileManager.default.temporaryDirectory
        let url = directory.appendingPathComponent("kubera-widget.log")
        guard let data = line.data(using: .utf8) else {
            return
        }

        if FileManager.default.fileExists(atPath: url.path),
           let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: url)
        }
    }
}
