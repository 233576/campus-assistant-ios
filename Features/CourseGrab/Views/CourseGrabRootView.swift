import SwiftUI

/// 抢课入口。教务会话、自动任务和日志都只在本次运行的内存中，不写入磁盘。
struct CourseGrabRootView: View {
    @StateObject private var model = CourseGrabModel()

    var body: some View {
        CourseGrabRootContent()
            .environmentObject(model.session)
            .environmentObject(model.logs)
            .environmentObject(model.engine)
    }
}

private struct CourseGrabRootContent: View {
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var engine: AutoGrabEngine

    var body: some View {
        NavigationStack {
            Group {
                if session.isLoggedIn {
                    CourseGrabHomeView()
                        .transition(.opacity.combined(with: .scale(scale: 0.985)))
                } else {
                    CourseGrabLoginView()
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                AppBackground()
            }
            .navigationTitle("抢课")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .tint(AppPalette.accent)
        .animation(.easeInOut(duration: 0.22), value: session.isLoggedIn)
        .onChange(of: session.isLoggedIn) { loggedIn in
            // Covers a logout triggered from the manual view (expired session).
            if !loggedIn && engine.running {
                engine.cancel()
            }
        }
    }
}
