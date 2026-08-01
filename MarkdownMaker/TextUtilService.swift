import Foundation

enum TextUtilFormat: String, Sendable {
    case html
    case rtf
    case txt
}

enum TextUtilService {
    static let toolPath = "/usr/bin/textutil"

    private final class ResumeGate: @unchecked Sendable {
        private let lock = NSLock()
        private var didResume = false

        func perform(_ block: @Sendable () -> Void) {
            lock.lock()
            defer { lock.unlock() }
            guard !didResume else { return }
            didResume = true
            block()
        }
    }

    static var isAvailable: Bool {
        FileManager.default.isExecutableFile(atPath: toolPath)
    }

    static func convert(url: URL, to format: TextUtilFormat, timeout: TimeInterval = 30) async throws -> String {
        guard isAvailable else {
            throw ConversionError.conversionFailed("textutil is not available on this system.")
        }
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            let task = Process()
            task.executableURL = URL(filePath: toolPath)
            task.arguments = ["-convert", format.rawValue, "-stdout", url.path(percentEncoded: false)]

            let outPipe = Pipe()
            let errPipe = Pipe()
            task.standardOutput = outPipe
            task.standardError = errPipe

            let resumeGate = ResumeGate()

            let timeoutWork = DispatchWorkItem {
                if task.isRunning { task.terminate() }
                resumeGate.perform {
                    continuation.resume(throwing: ConversionError.timeout("textutil exceeded \(Int(timeout))s for \(url.lastPathComponent)."))
                }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: timeoutWork)

            task.terminationHandler = { proc in
                timeoutWork.cancel()
                let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                if proc.terminationStatus == 0 {
                    let output = String(data: outData, encoding: .utf8) ?? ""
                    resumeGate.perform { continuation.resume(returning: output) }
                } else {
                    let errString = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let detail = errString.isEmpty ? "exit code \(proc.terminationStatus)" : errString
                    resumeGate.perform {
                        continuation.resume(throwing: ConversionError.conversionFailed("textutil failed: \(detail)"))
                    }
                }
            }

            do {
                try task.run()
            } catch {
                timeoutWork.cancel()
                resumeGate.perform {
                    continuation.resume(throwing: ConversionError.conversionFailed(error.localizedDescription))
                }
            }
        }
    }
}
