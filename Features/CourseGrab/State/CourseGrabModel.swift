import Foundation
import Combine

/// Composition root. Session, log and worker are intentionally in-memory only.
@MainActor
final class CourseGrabModel: ObservableObject {
    let session: AppSession
    let logs: LogStore
    let engine: AutoGrabEngine

    nonisolated init() {
        let session = AppSession()
        let logs = LogStore()
        self.session = session
        self.logs = logs
        self.engine = AutoGrabEngine(session: session, logs: logs)
    }
}
