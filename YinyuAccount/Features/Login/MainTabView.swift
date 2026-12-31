import SwiftUI

struct MainTabView: View {
    @EnvironmentObject private var app: AppState

    init() {
        let appearance = UITabBarAppearance()
        appearance.configureWithDefaultBackground()
        appearance.backgroundColor = UIColor(red: 0.047, green: 0.031, blue: 0.094, alpha: 0.86)
        appearance.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        appearance.shadowColor = UIColor(red: 0.75, green: 0.52, blue: 0.99, alpha: 0.26)
        let itemAppearance = UITabBarItemAppearance()
        itemAppearance.normal.iconColor = UIColor(red: 0.47, green: 0.44, blue: 0.59, alpha: 1)
        itemAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor(red: 0.47, green: 0.44, blue: 0.59, alpha: 1)]
        itemAppearance.selected.iconColor = UIColor(red: 1.0, green: 0.62, blue: 0.84, alpha: 1)
        itemAppearance.selected.titleTextAttributes = [.foregroundColor: UIColor(red: 1.0, green: 0.62, blue: 0.84, alpha: 1)]
        appearance.stackedLayoutAppearance = itemAppearance
        appearance.inlineLayoutAppearance = itemAppearance
        appearance.compactInlineLayoutAppearance = itemAppearance
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance

        let titleColor = UIColor(red: 0.94, green: 0.92, blue: 0.99, alpha: 1)
        let scrollEdge = UINavigationBarAppearance()
        scrollEdge.configureWithTransparentBackground()
        scrollEdge.titleTextAttributes = [.foregroundColor: titleColor]
        scrollEdge.largeTitleTextAttributes = [.foregroundColor: titleColor]

        // 滚动后进入标准外观：半透明毛玻璃底，避免内容与返回按钮、标题重叠
        let standard = UINavigationBarAppearance()
        standard.configureWithDefaultBackground()
        standard.backgroundColor = UIColor(red: 0.055, green: 0.035, blue: 0.11, alpha: 0.82)
        standard.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        standard.shadowColor = UIColor(red: 0.75, green: 0.52, blue: 0.99, alpha: 0.22)
        standard.titleTextAttributes = [.foregroundColor: titleColor]
        standard.largeTitleTextAttributes = [.foregroundColor: titleColor]

        UINavigationBar.appearance().scrollEdgeAppearance = scrollEdge
        UINavigationBar.appearance().compactScrollEdgeAppearance = scrollEdge
        UINavigationBar.appearance().standardAppearance = standard
        UINavigationBar.appearance().compactAppearance = standard
        UINavigationBar.appearance().tintColor = UIColor(red: 0.85, green: 0.58, blue: 1.0, alpha: 1)
    }

    var body: some View {
        TabView(selection: $app.selectedTab) {
            NavigationStack { DashboardView() }
                .tabItem { Label("总览", systemImage: "chart.bar.fill") }
                .tag(0)
            NavigationStack { WorksView() }
                .tabItem { Label("作品", systemImage: "square.stack.fill") }
                .tag(1)
            NavigationStack { CheckupView() }
                .tabItem { Label("体检", systemImage: "waveform.path.ecg") }
                .tag(2)
            NavigationStack { StudioView() }
                .tabItem { Label("文案", systemImage: "text.bubble.fill") }
                .tag(3)
            NavigationStack { MeView() }
                .tabItem { Label("我的", systemImage: "person.crop.circle.fill") }
                .tag(4)
        }
        .tint(Theme.pink)
    }
}
