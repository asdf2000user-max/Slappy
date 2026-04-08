import Foundation

final class AppLogger {
    var onAppend: ((String) -> Void)?

    private let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    private(set) var entries: [String] = []

    func log(_ message: String) {
        let line = "[\(formatter.string(from: Date()))] \(message)"
        entries.append(line)
        print(line)
        fflush(stdout)
        if Thread.isMainThread {
            onAppend?(line)
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.onAppend?(line)
            }
        }
    }

    func clear() {
        entries.removeAll()
    }

    func renderedText() -> String {
        entries.joined(separator: "\n")
    }
}
