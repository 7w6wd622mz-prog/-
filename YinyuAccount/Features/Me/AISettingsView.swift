import SwiftUI

struct AISettingsView: View {
    @EnvironmentObject private var app: AppState

    @State private var baseURL = ""
    @State private var apiKey = ""
    @State private var model = ""
    @State private var timeout = 60.0
    @State private var maxTokens = 4096
    @State private var temperature = 0.8
    @State private var testing = false
    @State private var testResult: String?
    @State private var testFailed = false
    @State private var logs: [AIRequestLog] = []
    @State private var loaded = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                GlassCard {
                    VStack(spacing: 14) {
                        SectionTitle(title: "DeepSeek 接口", subtitle: "只接入 DeepSeek，Base URL 不写死，可随时修改")
                        LabeledField(label: "Base URL", text: $baseURL, placeholder: "https://api.deepseek.com", keyboard: .URL)
                        LabeledField(label: "API Key（存入 Keychain）", text: $apiKey, placeholder: "sk-...", secure: true)
                        LabeledField(label: "模型名称", text: $model, placeholder: "deepseek-chat")
                        HStack {
                            Text("超时（秒）").font(.caption).foregroundStyle(Theme.textSecondary)
                            Slider(value: $timeout, in: 15...120, step: 5).tint(Theme.purple)
                            Text("\(Int(timeout))").font(.caption.weight(.semibold)).foregroundStyle(Theme.textPrimary).frame(width: 32)
                        }
                        HStack {
                            Text("温度").font(.caption).foregroundStyle(Theme.textSecondary)
                            Slider(value: $temperature, in: 0...1.5, step: 0.1).tint(Theme.purple)
                            Text(String(format: "%.1f", temperature)).font(.caption.weight(.semibold)).foregroundStyle(Theme.textPrimary).frame(width: 32)
                        }
                        HStack {
                            Text("Token 上限").font(.caption).foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Picker("Token 上限", selection: $maxTokens) {
                                ForEach([1024, 2048, 4096, 8192], id: \.self) { Text("\($0)").tag($0) }
                            }
                            .pickerStyle(.menu)
                            .tint(Theme.purpleLight)
                        }
                        Text("发送给接口的内容：截图 OCR 文字、统计摘要、创作提示与账号记忆摘要。不会上传截图原图与完整数据库。")
                            .font(.caption2)
                            .foregroundStyle(Theme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                HStack(spacing: 10) {
                    Button {
                        saveSettings()
                    } label: {
                        Text("保存设置").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button {
                        testConnection()
                    } label: {
                        if testing {
                            ProgressView().tint(Theme.textPrimary)
                        } else {
                            Text("测试连接").frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(testing)
                }

                if let testResult = testResult {
                    GlassCard {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: testFailed ? "xmark.circle.fill" : "checkmark.circle.fill")
                                .foregroundStyle(testFailed ? Theme.red : Theme.green)
                            Text(testResult)
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            SectionTitle(title: "最近请求记录", subtitle: "记录每次 AI 调用的用途、耗时与状态")
                            Spacer()
                            Button {
                                try? LogRepo(db: app.db).clear()
                                loadLogs()
                                app.showToast("已清空请求记录")
                            } label: {
                                Text("清空")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textTertiary)
                            }
                        }
                        if logs.isEmpty {
                            Text("暂无请求记录")
                                .font(.caption)
                                .foregroundStyle(Theme.textTertiary)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 16)
                        } else {
                            ForEach(logs) { log in
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(log.purpose)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(Theme.textPrimary)
                                        Spacer()
                                        Text(log.status == "success" ? "成功" : "失败")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(log.status == "success" ? Theme.green : Theme.red)
                                    }
                                    HStack(spacing: 10) {
                                        Text(formatDate(log.createdAt, format: "MM-dd HH:mm:ss"))
                                        Text("\(log.latencyMs)ms")
                                        Text(log.model ?? "")
                                        Spacer()
                                    }
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textTertiary)
                                    if let err = log.errorMessage, !err.isEmpty {
                                        Text(String(err.prefix(120)))
                                            .font(.caption2)
                                            .foregroundStyle(Theme.red)
                                            .lineLimit(2)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .screenBackground()
        .navigationTitle("AI 接口设置")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard !loaded else { return }
            loaded = true
            let s = app.settings
            baseURL = s.baseURL
            apiKey = s.apiKey
            model = s.model
            timeout = s.timeout
            maxTokens = s.maxTokens
            temperature = s.temperature
            loadLogs()
        }
        .onReceive(app.$dataVersion) { _ in loadLogs() }
    }

    private func currentSettings() -> AISettings {
        AISettings(
            baseURL: baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
            model: model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "deepseek-chat" : model.trimmingCharacters(in: .whitespacesAndNewlines),
            timeout: timeout,
            maxTokens: maxTokens,
            temperature: temperature,
            apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    private func saveSettings() {
        let s = currentSettings()
        guard URL(string: s.baseURL) != nil else {
            testResult = "Base URL 格式不正确"
            testFailed = true
            return
        }
        app.saveSettings(s)
        app.showToast("AI 设置已保存（Key 已存入 Keychain）")
    }

    private func testConnection() {
        guard !testing else { return }
        let s = currentSettings()
        if s.apiKey.isEmpty {
            testResult = "请先填写 API Key"
            testFailed = true
            return
        }
        saveSettings()
        testing = true
        testResult = nil
        Task {
            let service = AIService(db: app.db, settings: s)
            do {
                let message = try await service.testConnection()
                testResult = message
                testFailed = false
            } catch {
                testResult = error.localizedDescription
                testFailed = true
            }
            testing = false
            loadLogs()
        }
    }

    private func loadLogs() {
        logs = (try? LogRepo(db: app.db).fetchRecent(limit: 30)) ?? []
    }
}
