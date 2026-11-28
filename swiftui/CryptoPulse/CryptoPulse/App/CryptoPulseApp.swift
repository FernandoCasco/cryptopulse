import SwiftUI

@main
struct CryptoPulseApp: App {
    @StateObject private var repository: DataRepository
    @StateObject private var market: MarketService
    @StateObject private var performance = PerformanceMonitor()

    init() {
        let context = PersistenceController.shared.container.viewContext
        let repository = DataRepository(context: context)
        _repository = StateObject(wrappedValue: repository)
        _market = StateObject(wrappedValue: MarketService(repository: repository))
        NotificationManager.shared.configure()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.managedObjectContext, PersistenceController.shared.container.viewContext)
                .environmentObject(repository)
                .environmentObject(market)
                .environmentObject(performance)
                .preferredColorScheme(repository.colorScheme)
        }
    }
}
