import SwiftUI

@main
struct YinyuAccountApp: App {
    @StateObject private var app = AppState()

    // 注意：工程内有业务枚举 Scene，这里必须显式写 SwiftUI.Scene 避免被遮蔽。
    var body: some SwiftUI.Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .preferredColorScheme(.dark)
        }
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var isLoggedIn: Bool = false
    @Published var settings: AISettings = .default
    @Published var dataVersion: Int = 0
    @Published var selectedTab: Int = 0
    @Published var toast: String?
    @Published var errorMessage: String?

    let db: SQLiteDatabase
    let auth: AuthService

    init() {
        do {
            let url = try AppPaths.databaseURL()
            let database = try SQLiteDatabase(path: url.path)
            try Migrations.migrate(database)
            try AuthService.seedDefaultUserIfNeeded(database)
            if ProcessInfo.processInfo.environment["YINYU_UI_TEST_SEED"] == "1" {
                UISeed.seedIfNeeded(database)
            }
            self.db = database
            self.auth = AuthService(db: database)
        } catch {
            fatalError("数据库初始化失败: \(error)")
        }
        self.isLoggedIn = AuthService.hasValidSession()
        self.settings = SettingsStore.load()
        self.db.versionObserver = { [weak self] in
            DispatchQueue.main.async { self?.dataVersion += 1 }
        }
    }

    func saveSettings(_ new: AISettings) {
        settings = new
        SettingsStore.save(new)
    }

    func showToast(_ text: String) {
        toast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            if self?.toast == text { self?.toast = nil }
        }
    }

    func login(username: String, password: String) -> Bool {
        let ok = auth.login(username: username, password: password)
        if ok { isLoggedIn = true }
        return ok
    }

    func logout() {
        auth.logout()
        isLoggedIn = false
    }

    func reloadSettings() {
        settings = SettingsStore.load()
    }
}

struct RootView: View {
    @EnvironmentObject private var app: AppState
    /// 每次冷启动先展示开屏（动画与 9.45 秒背景音乐同步；右上角可跳过）
    @State private var showSplash: Bool

    init() {
        // 单元测试宿主 App 不展示开屏，避免干扰单元测试
        _showSplash = State(initialValue: !SplashPlan.isRunningUnitTests)
    }

    var body: some View {
        ZStack {
            if showSplash {
                SplashView {
                    withAnimation(.easeOut(duration: 0.35)) { showSplash = false }
                }
                .transition(.opacity)
                .zIndex(2)
            } else {
                ZStack {
                    if app.isLoggedIn {
                        MainTabView()
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    } else {
                        LoginView()
                            .transition(.opacity)
                    }
                    if let toast = app.toast {
                        VStack {
                            Spacer()
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(Theme.mint)
                                Text(toast)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Theme.textPrimary)
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 11)
                            .background(Capsule().fill(Theme.bgDeep.opacity(0.6)))
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay(Capsule().strokeBorder(Theme.glassStroke, lineWidth: 1))
                            .shadow(color: Color.black.opacity(0.4), radius: 14, x: 0, y: 6)
                            .shadow(color: Theme.gold.opacity(0.12), radius: 10)
                            .padding(.bottom, 90)
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: app.toast)
        .animation(.easeInOut(duration: 0.35), value: app.isLoggedIn)
    }
}

enum AppPaths {
    static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static func databaseURL() throws -> URL {
        try ensureDir(documents.appendingPathComponent("Database", isDirectory: true))
        return documents.appendingPathComponent("Database/yinyu.sqlite")
    }

    static func screenshotsDir() throws -> URL {
        try ensureDir(documents.appendingPathComponent("Screenshots", isDirectory: true))
    }

    static func backupsDir() throws -> URL {
        try ensureDir(documents.appendingPathComponent("Backups", isDirectory: true))
    }

    @discardableResult
    static func ensureDir(_ url: URL) throws -> URL {
        if !FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }
}
