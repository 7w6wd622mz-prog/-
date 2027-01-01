import SwiftUI

struct LoginView: View {
    @EnvironmentObject private var app: AppState
    @State private var username = AuthService.defaultUsername
    @State private var password = ""
    @State private var errorText: String?
    @State private var appeared = false
    @State private var float = false
    @State private var shake = false

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 24) {
                    Spacer(minLength: 50)

                    logoSection

                    GlassCard(padding: 20, glow: Theme.pink) {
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
                    .appear(delay: 0.12)

                    VStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "lock.shield.fill").font(.caption2).foregroundStyle(Theme.purpleLight)
                            Text("仅限内部使用 · 不开放注册")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Text("作品、截图与文案数据保存在本机；仅 AI 分析会调用 DeepSeek 接口")
                            .font(.caption2)
                            .foregroundStyle(Theme.textTertiary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 24)
                    .appear(delay: 0.2)
                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 22)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 18)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.6)) { appeared = true }
            if Theme.motionEnabled && !float {
                withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) { float = true }
            }
        }
    }

    private var logoSection: some View {
        VStack(spacing: 14) {
            ZStack {
                if Theme.motionEnabled {
                    PulseRings(color: Theme.pink)
                        .frame(width: 118, height: 118)
                }
                Circle()
                    .fill(Color(white: 0.065))
                    .frame(width: 94, height: 94)
                    .overlay(Circle().fill(Theme.purpleGradient).opacity(0.85))
                    .overlay(
                        Circle().stroke(
                            LinearGradient(colors: [Theme.goldLight.opacity(0.72), Theme.gold.opacity(0.24)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 1.2
                        )
                    )
                    .shadow(color: Color.black.opacity(0.55), radius: 18, x: 0, y: 10)
                    .shadow(color: Theme.gold.opacity(0.14), radius: 22, x: 0, y: 4)
                EqualizerBars(color: Theme.goldLight, barCount: 5, maxHeight: 38)

                // 环绕的小装饰（黑金主题，不使用音符）
                Image(systemName: "sparkles")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.gold)
                    .offset(x: 66, y: float ? -8 : -2)
                Image(systemName: "heart.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.pink)
                    .offset(x: 56, y: float ? 44 : 50)
                Image(systemName: "waveform")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.mint)
                    .offset(x: -58, y: float ? 38 : 32)
                Image(systemName: "sparkle")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.goldDeep)
                    .offset(x: -66, y: float ? -22 : -28)
            }
            .frame(width: 160, height: 150)

            Text("音羽陪跑账号分析")
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundStyle(
                    LinearGradient(colors: [Theme.textPrimary, Theme.goldLight, Theme.silver], startPoint: .leading, endPoint: .trailing)
                )
            Text("然羽的声音 · 长期运营分析助手")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
        .appear(delay: 0.02)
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
