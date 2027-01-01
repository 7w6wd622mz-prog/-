import SwiftUI

struct MainTabView: View {
    @EnvironmentObject private var app: AppState

    init() {
        let appearance = UITabBarAppearance()
        appearance.configureWithDefaultBackground()
        appearance.backgroundColor = UIColor(red: 0.012, green: 0.012, blue: 0.014, alpha: 0.92)
        appearance.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        appearance.shadowColor = UIColor(white: 1.0, alpha: 0.07)
        let itemAppearance = UITabBarItemAppearance()
        itemAppearance.normal.iconColor = UIColor(red: 0.50, green: 0.50, blue: 0.52, alpha: 1)
        itemAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor(red: 0.50, green: 0.50, blue: 0.52, alpha: 1)]
        itemAppearance.selected.iconColor = UIColor(red: 0.88, green: 0.76, blue: 0.52, alpha: 1)
        itemAppearance.selected.titleTextAttributes = [.foregroundColor: UIColor(red: 0.88, green: 0.76, blue: 0.52, alpha: 1)]
        appearance.stackedLayoutAppearance = itemAppearance
        appearance.inlineLayoutAppearance = itemAppearance
        appearance.compactInlineLayoutAppearance = itemAppearance
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance

        let titleColor = UIColor(red: 0.95, green: 0.95, blue: 0.94, alpha: 1)
        let scrollEdge = UINavigationBarAppearance()
        scrollEdge.configureWithTransparentBackground()
        scrollEdge.titleTextAttributes = [.foregroundColor: titleColor]
        scrollEdge.largeTitleTextAttributes = [.foregroundColor: titleColor]

        // 滚动后进入标准外观：半透明毛玻璃底，避免内容与返回按钮、标题重叠
        let standard = UINavigationBarAppearance()
        standard.configureWithDefaultBackground()
        standard.backgroundColor = UIColor(red: 0.012, green: 0.012, blue: 0.014, alpha: 0.90)
        standard.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        standard.shadowColor = UIColor(white: 1.0, alpha: 0.06)
        standard.titleTextAttributes = [.foregroundColor: titleColor]
        standard.largeTitleTextAttributes = [.foregroundColor: titleColor]

        UINavigationBar.appearance().scrollEdgeAppearance = scrollEdge
        UINavigationBar.appearance().compactScrollEdgeAppearance = scrollEdge
        UINavigationBar.appearance().standardAppearance = standard
        UINavigationBar.appearance().compactAppearance = standard
        UINavigationBar.appearance().tintColor = UIColor(red: 0.88, green: 0.76, blue: 0.52, alpha: 1)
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
        .tint(Theme.gold)
    }
}
