import SwiftUI
import SwiftData
import CoreData
import Combine
import StoreKit

enum AppTab: Hashable { case home, pantry }

// only one sheet open at a time, changing the case swaps what's inside
enum ActiveSheet: Identifiable {
    case add(scanning: Bool)   // scanning: the camera opens right away (Home's scan button)
    case picker
    case recipes([FoodItem])
    case profile

    var id: String {
        switch self {
        case .add: "add"
        case .picker: "picker"
        case .recipes: "recipes"
        case .profile: "profile"
        }
    }
}

// MARK: - Tabs
struct ContentView: View {
    @State private var selectedTab: AppTab = .home
    @State private var activeSheet: ActiveSheet?
    @State private var justAdded = false   // the add sheet is closing because a product was saved
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview

    // each tab keeps its own screens: switching tabs and coming back you find
    // them where you left them (that's how tab bars work on iOS)
    @State private var homePath: [Route] = []
    @State private var pantryPath: [Route] = []
    // Home's "Did you use these?" sheet, here so a tapped notification can open it
    @State private var reviewingExpired = false
    @State private var reviewStart: UUID?
    private let router = NotificationRouter.shared
    // the first-launch guide, over everything until Skip or Get started
    @AppStorage(AppSettings.Key.hasSeenOnboarding) private var hasSeenOnboarding = false
    @State private var showsOnboarding = false

    // only to notice when a product is deleted (Pantry, iCloud, the review sheet)
    @Query private var items: [FoodItem]

    // tapping the tab you're already on brings it back to its first screen
    private var tabSelection: Binding<AppTab> {
        Binding(get: { selectedTab }, set: { tab in
            if tab == selectedTab { popToRoot(tab) }
            selectedTab = tab
        })
    }

    var body: some View {
        TabView(selection: tabSelection) {
            Tab("Home", systemImage: "house", value: AppTab.home) {
                HomeView(
                    path: $homePath,
                    reviewingExpired: $reviewingExpired,
                    reviewStart: reviewStart,
                    onAdd: { activeSheet = .add(scanning: true) },
                    onRecipes: { activeSheet = .recipes($0) },
                    onChoose: { activeSheet = .picker },
                    onProfile: { activeSheet = .profile }
                )
            }
            Tab("Pantry", systemImage: "refrigerator", value: AppTab.pantry) {
                PantryView(
                    path: $pantryPath,
                    onAdd: { activeSheet = .add(scanning: false) },
                    onChoose: { activeSheet = .picker }
                )
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .sheet(item: $activeSheet, onDismiss: {
            // a product was just added: a good moment for the rating.
            // closing the sheet without saving isn't
            guard justAdded else { return }
            justAdded = false
            askForRatingIfNeeded()
        }) { sheet in
            switch sheet {
            case .add(let scanning):
                AddItemView(startScanning: scanning) { justAdded = true }
            case .picker:
                IngredientPickerSheet { chosen in activeSheet = .recipes(chosen) }
            case .recipes(let items):
                RecipeSheet(items: items)
            case .profile:
                ProfileView()
            }
        }
        .fullScreenCover(isPresented: $showsOnboarding, onDismiss: {
            // what had to wait for the guide to close
            refreshNotifications()
            openTappedNotification()
        }) {
            OnboardingView {
                hasSeenOnboarding = true
                showsOnboarding = false
            }
        }
        .onAppear {
            guard !hasSeenOnboarding else { return }
            // no slide up: it showed Home for a moment first, and the guide should be
            // the first thing people see
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { showsOnboarding = true }
        }
        // a product that was open in a tab got deleted somewhere else:
        // close its screen quietly, otherwise you'd come back to a product that doesn't exist
        .onChange(of: items.count) {
            let alive = Set(items.map(\.persistentModelID))
            homePath.removeAll { !$0.isAlive(in: alive) }
            pantryPath.removeAll { !$0.isAlive(in: alive) }
        }
        // a notification was tapped: go to what it's about
        .onChange(of: router.destination, initial: true) { openTappedNotification() }
        // every time the app is opened, rebuild the notifications from what's in the pantry
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active {
                AppSettings.appOpened(pantryCount: items.count)
                refreshNotifications()
                // "Used it" on a notification counts in the background, where the
                // rating prompt can't show: ask when the app is open again.
                // just opening the app is never a reason to ask
                askForRatingIfUsed()
            }
        }
        // the "Did you use these?" sheet closed: a natural pause after marking products as used
        .onChange(of: reviewingExpired) { _, open in
            if !open { askForRatingIfUsed() }
        }
        // a change arrived from iCloud (another device added or removed something)
        .onReceive(NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange)
                    .receive(on: DispatchQueue.main)) { _ in
            refreshNotifications()
        }
    }

    // not while the first-launch guide is open: on a new iPhone the pantry can arrive from iCloud
    // right away, and the notification permission would pop up on top of the guide
    private func refreshNotifications() {
        guard hasSeenOnboarding else { return }
        NotificationManager.refresh()
    }

    // someone updating from an older build can tap a notification and get the guide first:
    // a sheet can't open under it, so the destination waits until the guide has closed
    private func openTappedNotification() {
        guard hasSeenOnboarding, !showsOnboarding, let destination = router.destination else { return }
        router.destination = nil
        open(destination)
    }

    private func open(_ destination: NotificationRouter.Destination) {
        selectedTab = .home
        let sheetWasOpen = activeSheet != nil || reviewingExpired
        activeSheet = nil
        switch destination {
        case .product(let uid):
            if let item = items.first(where: { $0.uid == uid }) {
                homePath = [.item(item.persistentModelID)]
            } else {
                homePath = []   // already removed: Home is the closest thing
            }
        case .expiringList:
            homePath = [.allExpiring]
        case .review(let uid):
            homePath = []
            reviewStart = uid
            reviewingExpired = false
            Task {
                // a sheet that was open has to finish closing before a new one can open
                if sheetWasOpen { try? await Task.sleep(for: .milliseconds(500)) }
                reviewingExpired = true
            }
        }
    }

    // only if there was a "Used it" since the last check. with a sheet open the answer
    // waits for the next check instead of being lost
    private func askForRatingIfUsed() {
        guard hasSeenOnboarding, activeSheet == nil, !reviewingExpired,
              AppSettings.takeUsedSinceRatingCheck() else { return }
        askForRatingIfNeeded()
    }

    // never on top of a sheet or in the middle of a scan: wait for the sheet to finish
    // closing, then check again that nothing else opened in the meantime
    private func askForRatingIfNeeded() {
        guard AppSettings.shouldAskForRating(pantryCount: items.count) else { return }
        Task {
            try? await Task.sleep(for: .seconds(1))
            guard AppSettings.shouldAskForRating(pantryCount: items.count), scenePhase == .active,
                  hasSeenOnboarding, activeSheet == nil, !reviewingExpired else { return }
            AppSettings.didAskForRating()
            requestReview()
        }
    }

    private func popToRoot(_ tab: AppTab) {
        switch tab {
        case .home: homePath.removeAll()
        case .pantry: pantryPath.removeAll()
        }
    }
}

// MARK: - Navigation
// everything a tab can open. Home and Pantry share it, so ContentView can fix both paths.
// products travel as their id and not as the object: if one gets deleted
// we can still compare ids without touching a deleted object (that crashes)
enum Route: Hashable {
    case item(PersistentIdentifier)
    case allExpiring

    func isAlive(in alive: Set<PersistentIdentifier>) -> Bool {
        if case .item(let id) = self { return alive.contains(id) }
        return true
    }

    @ViewBuilder
    var destination: some View {
        switch self {
        case .item(let id): ItemDestination(id: id)
        case .allExpiring: ExpiringListView()
        }
    }
}

extension Binding where Value == [Route] {
    // a quick double tap on a product pushed it twice, so Back showed the same
    // product again and it felt like a loop. the same screen twice in a row is kept once
    var withoutRepeats: Binding<[Route]> {
        Binding(get: { wrappedValue }, set: { newPath in
            var clean: [Route] = []
            for route in newPath where clean.last != route { clean.append(route) }
            wrappedValue = clean
        })
    }
}

// finds the product from its id. if it's gone, it shows a short message
// for the split second before ContentView closes the screen
struct ItemDestination: View {
    @Query private var match: [FoodItem]

    init(id: PersistentIdentifier) {
        _match = Query(filter: #Predicate<FoodItem> { $0.persistentModelID == id })
    }

    var body: some View {
        if let item = match.first {
            ItemDetailView(item: item)
        } else {
            ContentUnavailableView("Product removed", systemImage: "trash")
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: FoodItem.self, inMemory: true)
}
