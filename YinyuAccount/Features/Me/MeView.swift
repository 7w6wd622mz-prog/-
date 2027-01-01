import SwiftUI

struct MeView: View {
    @EnvironmentObject private var app: AppState
    @State private var workCount = 0
    @State private var scriptCount = 0
    @State private var knowledgeCount = 0
    @State private var predictionCount = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                profileCard
                    .appear()
                statsRow
                    .appear(delay: 0.05)
                menuCard
                    .appear(delay: 0.1)
                legalCard
                    .appear(delay: 0.12)
                aboutCard
                    .appear(delay: 0.15)
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .screenBackground()
        .navigationTitle("我的")
        .navigationBarTitleDisplayMode(.large)
        .task(id: app.dataVersion) { load() }
    }

    private var profileCard: some View {
        GlassCard(padding: 18, glow: Theme.pink) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(Color(white: 0.07))
                        .frame(width: 60, height: 60)
                        .overlay(Circle().fill(Theme.purpleGradient).opacity(0.9))
                        .overlay(Circle().stroke(Theme.gold.opacity(0.48), lineWidth: 1))
                        .shadow(color: Color.black.opacity(0.4), radius: 10, x: 0, y: 5)
                    Text("羽")
                        .font(.system(size: 25, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.goldLight)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(AuthService.defaultUsername)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    HStack(spacing: 5) {
                        PulseDot(color: Theme.green, size: 5)
                        Text("内部账号 · 数据全部保存在本机")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer(minLength: 0)
                Button {
                    app.logout()
                } label: {
                    Text("退出")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.red)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Theme.red.opacity(0.14)))
                        .overlay(Capsule().stroke(Theme.red.opacity(0.28), lineWidth: 1))
                }
            }
            .background(alignment: .topTrailing) {
                GlowOrb(color: Theme.pink, size: 130, opacity: 0.14)
                    .offset(x: 46, y: -56)
                    .allowsHitTesting(false)
            }
        }
    }

    private var statsRow: some View {
        HStack(spacing: 10) {
            smallStat("作品", Double(workCount), icon: "square.stack.3d.up.fill", color: Theme.sky)
            smallStat("文案", Double(scriptCount), icon: "text.bubble.fill", color: Theme.pink)
            smallStat("经验", Double(knowledgeCount), icon: "brain.head.profile", color: Theme.purpleLight)
            smallStat("预测", Double(predictionCount), icon: "chart.line.uptrend.xyaxis", color: Theme.gold)
        }
    }

    private func smallStat(_ label: String, _ value: Double, icon: String, color: Color) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(color)
            RollingNumber(value: value, decimals: 0, size: 20, weight: .bold, color: Theme.textPrimary)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card)
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [color.opacity(0.09), Color.clear], startPoint: .top, endPoint: .bottom))
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.glassStroke, lineWidth: 1))
    }

    private var menuCard: some View {
        GlassCard(padding: 6) {
            VStack(spacing: 0) {
                menuRow(icon: "bolt.fill", title: "增长引擎", subtitle: "涨粉漏斗、爆款基因、选题矩阵与 AI 增长策略", destination: AnyView(GrowthView()))
                divider
                menuRow(icon: "brain.head.profile", title: "账号知识库", subtitle: "查看 AI 记住的账号经验与证据", destination: AnyView(KnowledgeBaseView()))
                divider
                menuRow(icon: "chart.line.uptrend.xyaxis", title: "作品数据预测", subtitle: "文案综合预测、直接填写回填与误差校准", destination: AnyView(PredictionView()), identifier: "prediction_entry")
                divider
                menuRow(icon: "key.horizontal.fill", title: "AI 接口设置", subtitle: "DeepSeek Base URL、Key、模型与请求日志", destination: AnyView(AISettingsView()))
                divider
                menuRow(icon: "externaldrive.fill", title: "备份与导出", subtitle: "本地备份、JSON 导出、恢复与清空", destination: AnyView(BackupView()))
            }
        }
    }

    private var divider: some View {
        Divider().overlay(Theme.cardStroke.opacity(0.6))
    }

    private func menuRow(icon: String, title: String, subtitle: String, destination: AnyView, identifier: String? = nil) -> some View {
        NavigationLink {
            destination
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.purpleLight)
                    .frame(width: 32, height: 32)
                    .background(Color.white.opacity(0.055), in: Circle())
                    .overlay(Circle().stroke(Theme.gold.opacity(0.22), lineWidth: 1))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                    Text(subtitle).font(.caption2).foregroundStyle(Theme.textTertiary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier ?? "me_menu_\(title)")
    }

    private var legalCard: some View {
        GlassCard(padding: 6) {
            VStack(spacing: 0) {
                menuRow(icon: "checkmark.seal.fill", title: LegalContent.aiCopyrightTitle,
                        subtitle: LegalContent.aiCopyrightSubtitle,
                        destination: AnyView(AICopyrightStatementView()), identifier: "legal_ai_entry")
                divider
                menuRow(icon: "hand.raised.fill", title: LegalContent.privacyTitle,
                        subtitle: LegalContent.privacySubtitle,
                        destination: AnyView(PrivacyIntroView()), identifier: "legal_privacy_entry")
            }
        }
    }

    private var aboutCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("关于")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                Text(LegalContent.appName)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityIdentifier("about_title")
                Text(LegalContent.versionText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.goldLight)
                    .accessibilityIdentifier("about_version")
                Divider()
                    .overlay(Theme.cardStroke.opacity(0.6))
                    .padding(.vertical, 2)
                aboutLine(icon: "lock.fill", text: LegalContent.internalUse, identifier: "about_internal")
                aboutLine(icon: "checkmark.seal.fill", text: LegalContent.licenseLine, identifier: "about_license")
                aboutLine(icon: "text.badge.checkmark", text: LegalContent.rightsLine, identifier: "about_rights")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func aboutLine(icon: String, text: String, identifier: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.gold.opacity(0.9))
                .frame(width: 14)
            Text(text)
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(identifier)
            Spacer(minLength: 0)
        }
    }

    private func load() {
        workCount = ((try? WorkRepo(db: app.db).fetchAll()) ?? []).count
        scriptCount = ((try? ScriptRepo(db: app.db).fetchAll()) ?? []).count
        knowledgeCount = ((try? KnowledgeRepo(db: app.db).fetchAll()) ?? []).filter { $0.status != "archived" }.count
        predictionCount = ((try? PredictionRepo(db: app.db).fetchAll()) ?? []).count
    }
}
