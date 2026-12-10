import Foundation
import AppKit

enum OfficePDF {
    static let extensions = ["doc", "docx", "ppt", "pptx", "xls", "xlsx"]

    /// Export once using the document's print layout so text extraction and artwork share page numbers.
    static func convert(_ input: URL, to destination: URL) throws {
        let installedApp = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "org.libreoffice.script")
        let executables = [installedApp, URL(fileURLWithPath: "/Applications/LibreOffice.app")]
            .compactMap { $0?.appendingPathComponent("Contents/MacOS/soffice") }
        guard let executable = executables.first(where: { FileManager.default.isExecutableFile(atPath: $0.path) }) else {
            throw failure("导入 Word、PowerPoint 或 Excel 需要本机安装 LibreOffice。也可以在原应用中导出 PDF 后导入。")
        }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }

        let process = Process()
        process.executableURL = executable
        let profile = temp.appendingPathComponent("profile", isDirectory: true)
        process.arguments = ["-env:UserInstallation=\(profile.absoluteString)", "--headless",
                             "--convert-to", "pdf", "--outdir", temp.path, input.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        try process.run()
        if finished.wait(timeout: .now() + 180) == .timedOut {
            if process.isRunning { process.terminate() }
            throw failure("Office 文档转换超时，请检查文件或从原应用导出 PDF。")
        }
        let pdf = temp.appendingPathComponent(input.deletingPathExtension().lastPathComponent)
            .appendingPathExtension("pdf")
        guard process.terminationStatus == 0, FileManager.default.fileExists(atPath: pdf.path) else {
            throw failure("无法转换这份 Office 文档。请检查密码保护或打印区域，也可以直接导入 PDF。")
        }
        try FileManager.default.moveItem(at: pdf, to: destination)
    }

    private static func failure(_ message: String) -> NSError {
        NSError(domain: "GalEverything.Office", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
