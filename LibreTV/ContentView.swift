import SwiftUI

struct ContentView: View {
    @StateObject private var store = AppStore()
    @State private var selection: Int = 0

    init() {
        Theme.applyAppearance()
    }

    var body: some View {
        TabView(selection: $selection) {
            HomeView(selection: $selection)
                .tabItem {
                    Image(systemName: selection == 0 ? "house.fill" : "house")
                    Text("首页")
                }
                .tag(0)

            DiscoverView()
                .tabItem {
                    Image(systemName: selection == 1 ? "safari.fill" : "safari")
                    Text("发现")
                }
                .tag(1)

            SearchView()
                .tabItem {
                    Image(systemName: "magnifyingglass")
                    Text("搜索")
                }
                .tag(2)

            ProfileView()
                .tabItem {
                    Image(systemName: selection == 3 ? "person.fill" : "person")
                    Text("我的")
                }
                .tag(3)
        }
        .accentColor(Theme.cyan)
        .environmentObject(store)
        .preferredColorScheme(.dark)
        .background(Theme.bg.ignoresSafeArea())
    }
}
