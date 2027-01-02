import Foundation
import Combine

enum LogLevel: String, Sendable {
    case info = "INFO"
    case error = "ERROR"
}

struct LogEntry: Identifiable, Equatable, Sendable {
    let id = UUID()
    let timestamp: Date
    let level: LogLevel
    let message: String
}

/// In-memory application log. Nothing is persisted to disk; the oldest entries
/// are dropped once the cap is reached so a long polling run cannot grow
/// memory without bound.
@MainActor
final class LogStore: ObservableObject {
    @Published private(set) var entries: [LogEntry] = []
    let capacity: Int

    nonisolated init(capacity: Int = 1_000) {
        self.capacity = max(capacity, 1)
    }

    func info(_ message: String, at date: Date = Date()) {
        append(level: .info, message: message, at: date)
    }

    func error(_ message: String, at date: Date = Date()) {
        append(level: .error, message: message, at: date)
    }

    func clear() {
        entries.removeAll()
    }

    private func append(level: LogLevel, message: String, at date: Date) {
        entries.append(LogEntry(timestamp: date, level: level, message: message))
        if entries.count > capacity {
            entries.removeFirst(entries.count - capacity)
        }
    }
}
