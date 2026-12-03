import SwiftUI

struct ContentView: View {
    // 应用启动后加载的站点地址
    private let url = URL(string: "https://tv.19lab.top")!

    var body: some View {
        WebView(url: url)
            .ignoresSafeArea()
            .background(Color.black)
    }
}

#Preview {
    ContentView()
}
