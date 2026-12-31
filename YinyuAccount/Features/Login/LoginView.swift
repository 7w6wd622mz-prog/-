import SwiftUI

struct LoginView: View {
    @EnvironmentObject private var app: AppState
    @State private var username = AuthService.defaultUsername
    @State private var password = ""
    @State private var errorText: String?
    @State private var appeared = false
    @State private var shake = false

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 24) {
                    Spacer(minLength: 60)

                    logoSection

                    GlassCard(padding: 20) {
                        VStack(spacing: 16) {
                            LabeledField(label: "账号", text: $username, placeholder: "然羽的声音")
                            LabeledField(label: "密码", text: $password, placeholder: "请输入密码", secure: true)

                            if let errorText = errorText {
                                HStack(spacing: 6) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                    Text(errorText)
                                }
                                .font(.caption)
                                .foregroundStyle(Theme.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }

                            Button {
                                login()
                            } label: {
                                Text("进入工作台")
                            }
                            .buttonStyle(PrimaryButtonStyle())
                        }
                    }
                    .offset(x: shake ? 6 : 0)
                    .animation(.default, value: shake)

                    VStack(spacing: 6) {
                        Text("仅限内部使用 · 不开放注册")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                        Text("作品、截图与文案数据保存在本机；仅 AI 分析会调用 DeepSeek 接口")
                            .font(.caption2)
                            .foregroundStyle(Theme.textTertiary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 24)
                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 22)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 18)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.6)) { appeared = true }
        }
    }

    private var logoSection: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Theme.purpleGradient)
                    .frame(width: 86, height: 86)
                    .shadow(color: Theme.purple.opacity(0.6), radius: 22)
                Image(systemName: "waveform")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(.white)
            }
            Text("音羽陪跑账号分析")
                .font(.system(size: 25, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
            Text("然羽的声音 · 长期运营分析助手")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func login() {
        errorText = nil
        guard !password.isEmpty else {
            errorText = "请输入密码"
            return
        }
        if app.login(username: username, password: password) {
            password = ""
        } else {
            errorText = "账号或密码不正确"
            shake = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { shake = false }
        }
    }
}
