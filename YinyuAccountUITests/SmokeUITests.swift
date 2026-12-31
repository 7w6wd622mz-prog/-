import XCTest

final class SmokeUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func attach(_ name: String) {
        let shot = XCUIScreen.main.screenshot()
        let att = XCTAttachment(screenshot: shot)
        att.name = name
        att.lifetime = .keepAlways
        add(att)
    }

    func testLoginAndAllTabs() {
        let app = XCUIApplication()
        app.launchArguments = ["-session_valid", "NO"]
        // 关闭持续重绘的装饰性粒子动画，避免 XCTest 等待界面空闲超时
        app.launchEnvironment["YINYU_DISABLE_PARTICLES"] = "1"
        app.launch()

        // 1. 登录页
        let secure = app.secureTextFields.firstMatch
        XCTAssertTrue(secure.waitForExistence(timeout: 30), "登录页未出现：找不到密码输入框")
        XCTAssertTrue(app.staticTexts["音羽陪跑账号分析"].waitForExistence(timeout: 5), "登录页标题缺失")
        attach("01_login")

        secure.tap()
        secure.typeText("1219962997\n")

        let loginBtn = app.buttons["进入工作台"]
        XCTAssertTrue(loginBtn.waitForExistence(timeout: 5), "找不到登录按钮")
        if !loginBtn.isHittable {
            app.swipeUp()
        }
        loginBtn.tap()

        // 2. 登录后进入主界面
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 30), "登录后未进入主界面（TabBar 未出现）")
        sleep(1)
        attach("02_dashboard")

        // 3. 五个 Tab 依次切换并截图
        let tabs = ["作品", "体检", "文案", "我的"]
        for (idx, name) in tabs.enumerated() {
            let btn = tabBar.buttons[name]
            XCTAssertTrue(btn.exists, "缺少 Tab：\(name)")
            btn.tap()
            sleep(1)
            attach("0\(idx + 3)_tab_\(name)")
        }

        // 4. 我的页应出现版本信息，确认页面内容已加载
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "音羽陪跑账号分析")).firstMatch.waitForExistence(timeout: 5), "我的页内容未加载")
    }
}
