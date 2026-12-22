import SwiftUI

struct RootView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            Tab("Schedule", systemImage: "calendar.day.timeline.left") {
                ScheduleView()
            }
            Tab("Find", systemImage: "clock") {
                FindView()
            }
            Tab("Rinks", systemImage: "hockey.puck") {
                RinksView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .task { await store.start() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            store.refreshToday()
            Task { await store.refreshAlerts() }
        }
    }
}

#Preview("Schedule") {
    RootView()
        .environment(AppStore())
        .preferredColorScheme(.dark)
        .tint(.white)
}
