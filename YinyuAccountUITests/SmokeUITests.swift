import XCTest

final class SmokeUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        // 模拟器软件渲染大量毛玻璃卡片时，分段切换后等待界面空闲可能耗时数十秒；
        // 默认 300 秒上限会让已全部通过的用例被判定失败，这里放宽到 15 分钟。
        executionTimeAllowance = 900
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
        // 关闭持续重绘的装饰性粒子/循环动画，避免 XCTest 等待界面空闲超时
        app.launchEnvironment["YINYU_DISABLE_PARTICLES"] = "1"
        // 仅 UI 测试使用的演示数据种子（正常启动不会生效）
        app.launchEnvironment["YINYU_UI_TEST_SEED"] = "1"
        // UI 测试机型启动较慢，保持开屏直到点击「跳过」，确保能断言开屏元素与跳过行为
        app.launchEnvironment["YINYU_SPLASH_HOLD"] = "1"
        app.launch()

        // 0. 开屏界面：品牌文字、欢迎语、水印与跳过按钮
        let splashSkip = app.buttons["splash_skip"]
        XCTAssertTrue(splashSkip.waitForExistence(timeout: 15), "开屏界面未出现：找不到跳过按钮")
        XCTAssertTrue(app.staticTexts["splash_brand"].waitForExistence(timeout: 3), "开屏缺少「音羽陪跑」文字元素")
        XCTAssertTrue(app.staticTexts["splash_welcome"].exists, "开屏缺少欢迎语")
        XCTAssertTrue(app.staticTexts["splash_watermark"].exists, "开屏缺少「本软件由然羽工作室独家授权」水印")
        let percent = app.staticTexts["splash_percent"]
        XCTAssertTrue(percent.waitForExistence(timeout: 3), "开屏缺少百分比进度")
        XCTAssertTrue(percent.label.hasSuffix("%"), "开屏进度应为百分比，实际：\(percent.label)")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "00:")).firstMatch.exists, "开屏仍显示读秒时间码")
        attach("00_splash")
        sleep(1)
        splashSkip.tap()

        // 1. 登录页（点击跳过后应立即进入，不再等待 9.45 秒）
        let secure = app.secureTextFields.firstMatch
        XCTAssertTrue(secure.waitForExistence(timeout: 10), "点击跳过后登录页未出现：找不到密码输入框")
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
        sleep(2)
        // 净涨粉与粉丝数应由「粉丝分析截图」补齐（演示种子：粉丝指数 18500、30日净增 6）
        XCTAssertTrue(app.staticTexts["净涨粉 +6"].waitForExistence(timeout: 8), "总览净涨粉未从粉丝分析截图补齐")
        attach("02_dashboard")

        // 2.1 增长引擎（演示数据下验证四个分段 + 滚动后的深度内容）
        let growthEntry = app.descendants(matching: .any).matching(identifier: "growth_entry").firstMatch
        if growthEntry.waitForExistence(timeout: 8) {
            var scrollTries = 0
            while !growthEntry.isHittable && scrollTries < 5 {
                app.swipeUp()
                sleep(1)
                scrollTries += 1
            }
            growthEntry.tap()
            sleep(2)
            XCTAssertTrue(app.navigationBars["增长引擎"].waitForExistence(timeout: 8), "未进入增长引擎页")
            attach("02_growth_1_funnel")
            app.swipeUp()
            sleep(1)
            attach("02_growth_1_funnel_more")
            app.swipeDown()
            sleep(1)

            // 2.1 高低作品对比（自动挑选高/低质量作品并给归因）
            let compareEntry = app.descendants(matching: .any).matching(identifier: "comparison_entry").firstMatch
            if compareEntry.waitForExistence(timeout: 8) {
                if !compareEntry.isHittable {
                    app.swipeDown()
                    sleep(1)
                }
                compareEntry.tap()
                XCTAssertTrue(app.navigationBars["高低作品对比"].waitForExistence(timeout: 10), "未进入高低作品对比页")
                let compareMarker = app.staticTexts["自动对比结论"].firstMatch
                if !compareMarker.waitForExistence(timeout: 120) {
                    app.swipeUp()
                    _ = compareMarker.waitForExistence(timeout: 20)
                }
                XCTAssertTrue(compareMarker.exists, "高低作品对比未加载出结论")
                sleep(1)
                attach("02_compare_1")
                app.swipeUp()
                sleep(1)
                attach("02_compare_2")
                app.swipeUp()
                sleep(1)
                attach("02_compare_3")
                let compareBack = app.navigationBars["高低作品对比"].buttons.element(boundBy: 0)
                if compareBack.exists {
                    compareBack.tap()
                    sleep(1)
                }
            } else {
                attach("02_compare_entry_missing")
            }

            let growthTabs: [(name: String, marker: String)] = [
                ("爆款基因", "分析指标"),
                ("选题矩阵", "选题机会四象限"),
                ("增长策略", "本地增长方案")
            ]
            for (idx, item) in growthTabs.enumerated() {
                let btn = app.buttons[item.name]
                XCTAssertTrue(btn.waitForExistence(timeout: 5), "缺少增长分段：\(item.name)")
                btn.tap()
                // 以分段内稳定出现的标题作为切换完成的信号，避免偶发延迟导致截到上一个分段
                let marker = app.staticTexts[item.marker].firstMatch
                if !marker.waitForExistence(timeout: 90) {
                    if btn.isHittable { btn.tap() }
                    _ = marker.waitForExistence(timeout: 20)
                }
                XCTAssertTrue(marker.exists, "分段「\(item.name)」未切换到对应内容")
                sleep(1)
                attach("02_growth_\(idx + 2)_\(item.name)")
                app.swipeUp()
                sleep(1)
                attach("02_growth_\(idx + 2)_\(item.name)_more")
                app.swipeDown()
                sleep(1)
            }

            // 返回总览
            let back = app.navigationBars["增长引擎"].buttons.element(boundBy: 0)
            if back.exists {
                back.tap()
                sleep(1)
            }
        } else {
            attach("02_growth_entry_missing")
        }

        // 3. 五个 Tab 依次切换并截图
        let tabs = ["作品", "体检", "文案", "我的"]
        for (idx, name) in tabs.enumerated() {
            let btn = tabBar.buttons[name]
            XCTAssertTrue(btn.exists, "缺少 Tab：\(name)")
            btn.tap()
            sleep(1)
            attach("0\(idx + 3)_tab_\(name)")
            // 体检页额外查看「粉丝画像」分段（演示种子会写入粉丝分析 / 粉丝画像 / 粉丝兴趣数据）
            if name == "文案" {
                let libraryTab = app.buttons["文案库"].firstMatch
                if libraryTab.waitForExistence(timeout: 8) {
                    libraryTab.tap()
                    let generateBtn = app.descendants(matching: .any).matching(identifier: "copy_generate").firstMatch
                    if !generateBtn.waitForExistence(timeout: 8) {
                        var tries = 0
                        while !generateBtn.exists && tries < 4 {
                            app.swipeDown()
                            sleep(1)
                            tries += 1
                        }
                    }
                    XCTAssertTrue(generateBtn.exists, "文案库缺少 AI 生成按钮")
                    sleep(1)
                    attach("05_tab_文案_1_library")
                    var editBtn = app.buttons.matching(identifier: "copy_draft_edit").firstMatch
                    var tries = 0
                    while !editBtn.isHittable && tries < 8 {
                        app.swipeUp()
                        sleep(1)
                        tries += 1
                    }
                    XCTAssertTrue(editBtn.exists, "文案库缺少可改写的参考文案")
                    attach("05_tab_文案_2_drafts")
                    editBtn.tap()
                    XCTAssertTrue(app.navigationBars["改写参考文案"].waitForExistence(timeout: 8), "未进入改写参考文案页")
                    sleep(1)
                    attach("05_tab_文案_3_edit")
                    let readyBtn = app.buttons["可用"].firstMatch
                    XCTAssertTrue(readyBtn.waitForExistence(timeout: 5), "改写页缺少可用状态")
                    if !readyBtn.isHittable {
                        app.swipeUp()
                        sleep(1)
                    }
                    readyBtn.tap()
                    let saveBtn = app.buttons["copy_draft_save"].firstMatch
                    var saveTries = 0
                    while !saveBtn.isHittable && saveTries < 5 {
                        app.swipeUp()
                        sleep(1)
                        saveTries += 1
                    }
                    saveBtn.tap()
                    XCTAssertTrue(app.navigationBars["文案工坊"].waitForExistence(timeout: 8), "保存改写后未返回文案工坊")
                    let readyLabel = app.staticTexts["可用"].firstMatch
                    var statusTries = 0
                    while !readyLabel.isHittable && statusTries < 6 {
                        app.swipeUp()
                        sleep(1)
                        statusTries += 1
                    }
                    XCTAssertTrue(readyLabel.exists, "改写保存后状态未变为可用")
                    attach("05_tab_文案_4_edited")
                } else {
                    XCTFail("文案页缺少「文案库」分段")
                }
            }
            if name == "体检" {
                let personaBtn = app.buttons["粉丝画像"].firstMatch
                if personaBtn.waitForExistence(timeout: 8) {
                    personaBtn.tap()
                    let marker = app.staticTexts["粉丝分析（截图识别）"].firstMatch
                    _ = marker.waitForExistence(timeout: 90)
                    XCTAssertTrue(app.staticTexts["置信 92%"].waitForExistence(timeout: 8), "粉丝分析卡片未显示识别置信度")
                    sleep(1)
                    attach("04_tab_体检_粉丝画像")
                    app.swipeUp()
                    sleep(1)
                    attach("04_tab_体检_粉丝画像_more")
                }
            }
        }

        // 3.1 作品编辑：更新数据应带入当前数据，保存后不清空已有指标
        tabBar.buttons["作品"].tap()
        sleep(1)
        let firstWork = app.staticTexts["姐姐今天只许想我"].firstMatch
        if firstWork.waitForExistence(timeout: 8) {
            firstWork.tap()
            XCTAssertTrue(app.navigationBars["作品详情"].waitForExistence(timeout: 8), "未进入作品详情页")
            let editBtn = app.buttons["更新数据 / 编辑"].firstMatch
            var editTries = 0
            while !editBtn.isHittable && editTries < 6 {
                app.swipeUp()
                sleep(1)
                editTries += 1
            }
            XCTAssertTrue(editBtn.exists, "作品详情缺少「更新数据 / 编辑」按钮")
            editBtn.tap()
            XCTAssertTrue(app.navigationBars["编辑作品"].waitForExistence(timeout: 8), "未进入编辑作品页")
            let playsField = app.textFields["editor_plays"].firstMatch
            var fieldTries = 0
            while !playsField.isHittable && fieldTries < 6 {
                app.swipeUp()
                sleep(1)
                fieldTries += 1
            }
            XCTAssertTrue(playsField.exists, "编辑作品页缺少播放量输入框")
            XCTAssertEqual((playsField.value as? String) ?? "", "59200", "编辑页未带入原有播放数据（截图/历史数据变空）")
            sleep(1)
            attach("08_edit_prefilled")
            let saveEdit = app.buttons["editor_save"].firstMatch
            var saveTries = 0
            while !saveEdit.isHittable && saveTries < 8 {
                app.swipeUp()
                sleep(1)
                saveTries += 1
            }
            saveEdit.tap()
            XCTAssertTrue(app.navigationBars["作品详情"].waitForExistence(timeout: 8), "保存修改后未回到作品详情页")
            var downTries = 0
            while downTries < 3 {
                app.swipeDown()
                downTries += 1
            }
            XCTAssertTrue(app.staticTexts["5.9万"].firstMatch.waitForExistence(timeout: 8), "编辑保存后原有播放数据被清空")
            sleep(1)
            attach("08_edit_saved_detail")
        } else {
            XCTFail("作品列表找不到演示作品")
        }
        tabBar.buttons["我的"].tap()
        sleep(1)

        // 4. 我的页应出现版本信息，确认页面内容已加载
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "音羽陪跑账号分析")).firstMatch.waitForExistence(timeout: 5), "我的页内容未加载")
        attach("06_tab_我的")

        // 4.1 AI 版权与数据声明
        let aiEntry = app.descendants(matching: .any).matching(identifier: "legal_ai_entry").firstMatch
        var aiTries = 0
        while !(aiEntry.exists && aiEntry.isHittable) && aiTries < 6 {
            app.swipeUp()
            sleep(1)
            aiTries += 1
        }
        XCTAssertTrue(aiEntry.exists, "我的页找不到 AI 版权与数据声明入口")
        aiEntry.tap()
        XCTAssertTrue(app.navigationBars["AI 版权与数据声明"].waitForExistence(timeout: 10), "未进入 AI 版权与数据声明页")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "生成式人工智能")).firstMatch.waitForExistence(timeout: 5), "AI 声明缺少生成式人工智能条款")
        sleep(1)
        attach("06_legal_ai")
        app.navigationBars["AI 版权与数据声明"].buttons.element(boundBy: 0).tap()
        sleep(1)

        // 4.2 隐私介绍
        let privacyEntry = app.descendants(matching: .any).matching(identifier: "legal_privacy_entry").firstMatch
        if !(privacyEntry.exists && privacyEntry.isHittable) {
            app.swipeUp()
            sleep(1)
        }
        XCTAssertTrue(privacyEntry.exists, "我的页找不到隐私介绍入口")
        privacyEntry.tap()
        XCTAssertTrue(app.navigationBars["隐私介绍"].waitForExistence(timeout: 10), "未进入隐私介绍页")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "不发送截图原图")).firstMatch.waitForExistence(timeout: 5), "隐私介绍缺少联网发送边界说明")
        sleep(1)
        attach("06_legal_privacy")
        app.navigationBars["隐私介绍"].buttons.element(boundBy: 0).tap()
        sleep(1)

        // 4.3 关于卡片：仅保留品牌、版本号、内部使用、授权与解释权
        let aboutLicense = app.staticTexts["about_license"]
        var aboutTries = 0
        while !(aboutLicense.exists && aboutLicense.isHittable) && aboutTries < 6 {
            app.swipeUp()
            sleep(1)
            aboutTries += 1
        }
        XCTAssertTrue(app.staticTexts["about_title"].waitForExistence(timeout: 5), "关于卡片缺少「音羽陪跑账号分析」")
        XCTAssertEqual(app.staticTexts["about_title"].label, "音羽陪跑账号分析")
        XCTAssertTrue(app.staticTexts["about_version"].label.contains("2.4"), "关于卡片版本号未更新：\(app.staticTexts["about_version"].label)")
        XCTAssertEqual(app.staticTexts["about_internal"].label, "仅供内部使用")
        XCTAssertTrue(aboutLicense.exists, "关于卡片缺少授权声明")
        XCTAssertEqual(aboutLicense.label, "本软件由然羽工作室独家授权")
        XCTAssertEqual(app.staticTexts["about_rights"].label, "最终解释权归然羽工作室所有")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "主题：曜石黑")).firstMatch.exists, "关于卡片仍保留已删除的功能长说明")
        attach("06_about")
        for _ in 0..<4 {
            app.swipeDown()
            sleep(1)
        }

        // 5. 作品数据预测：顶部待回填入口 → 回填页填写实际播放 → 返回后记录变为已回填
        let predEntry = app.descendants(matching: .any).matching(identifier: "prediction_entry").firstMatch
        if predEntry.waitForExistence(timeout: 5) {
            var entryTries = 0
            while !predEntry.isHittable && entryTries < 5 {
                app.swipeUp()
                sleep(1)
                entryTries += 1
            }
            predEntry.tap()
            XCTAssertTrue(app.navigationBars["作品数据预测"].waitForExistence(timeout: 10), "未进入作品数据预测页")
            sleep(1)
            attach("07_predict_1_form")
            XCTAssertTrue(app.staticTexts["有 1 条预测待回填"].waitForExistence(timeout: 8), "预测页顶部缺少待回填入口")
            let pendingFill = app.descendants(matching: .any).matching(identifier: "prediction_pending_backfill").firstMatch
            XCTAssertTrue(pendingFill.waitForExistence(timeout: 8), "找不到待回填填写按钮")
            if !pendingFill.isHittable {
                app.swipeUp()
                sleep(1)
            }
            pendingFill.tap()
            XCTAssertTrue(app.navigationBars["填写回填数据"].waitForExistence(timeout: 8), "未进入填写回填数据页")
            sleep(1)
            attach("07_predict_2_backfill")
            let playsField = app.textFields.firstMatch
            XCTAssertTrue(playsField.waitForExistence(timeout: 5), "回填页缺少实际播放输入框")
            playsField.tap()
            playsField.typeText("42000")
            sleep(1)
            attach("07_predict_3_backfill_filled")
            let saveBtn = app.descendants(matching: .any).matching(identifier: "backfill_save").firstMatch
            var saveTries = 0
            while !saveBtn.isHittable && saveTries < 4 {
                app.swipeUp()
                sleep(1)
                saveTries += 1
            }
            saveBtn.tap()
            XCTAssertTrue(app.navigationBars["作品数据预测"].waitForExistence(timeout: 8), "保存回填后未返回预测页")
            // 回填后待回填提示应消失
            let pendingStillVisible = app.staticTexts["有 1 条预测待回填"].waitForExistence(timeout: 2)
            XCTAssertFalse(pendingStillVisible, "回填后顶部待回填提示应消失")
            // 滚动到预测记录，确认新回填的实际播放（42000 → 4.2万）已显示在屏内再截图
            let actualText = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "实际播放 4.2万")).firstMatch
            var recordTries = 0
            while !actualText.isHittable && recordTries < 12 {
                app.swipeUp()
                sleep(1)
                recordTries += 1
            }
            XCTAssertTrue(actualText.exists, "回填记录未显示实际播放")
            attach("07_predict_4_settled")
        } else {
            attach("07_predict_entry_missing")
            XCTFail("我的页找不到作品数据预测入口")
        }
    }
}
