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
                statsRow
                menuCard
                aboutCard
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
        GlassCard(padding: 18) {
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(Theme.purpleGradient).frame(width: 58, height: 58)
                    Text("羽")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(AuthService.defaultUsername)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text("内部账号 · 数据全部保存在本机")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Button {
                    app.logout()
                } label: {
                    Text("退出")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.red)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Theme.red.opacity(0.14)))
                }
            }
        }
    }

    private var statsRow: some View {
        HStack(spacing: 10) {
            smallStat("作品", "\(workCount)")
            smallStat("文案", "\(scriptCount)")
            smallStat("经验", "\(knowledgeCount)")
            smallStat("预测", "\(predictionCount)")
        }
    }

    private func smallStat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.cardStroke, lineWidth: 1))
    }

    private var menuCard: some View {
        GlassCard(padding: 6) {
            VStack(spacing: 0) {
                menuRow(icon: "brain.head.profile", title: "账号知识库", subtitle: "查看 AI 记住的账号经验与证据", destination: AnyView(KnowledgeBaseView()))
                divider
                menuRow(icon: "chart.line.uptrend.xyaxis", title: "作品数据预测", subtitle: "区间预测、回填对比与误差校准", destination: AnyView(PredictionView()))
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

    private func menuRow(icon: String, title: String, subtitle: String, destination: AnyView) -> some View {
        NavigationLink {
            destination
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.purpleLight)
                    .frame(width: 30)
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
            .padding(.vertical, 13)
        }
        .buttonStyle(.plain)
    }

    private var aboutCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("关于")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text("音羽陪跑账号分析 v1.0 · 仅供内部使用\n截图识别：本地 Vision OCR + DeepSeek 结构化\nAI 接口：DeepSeek（兼容 /chat/completions 协议）\n所有作品、文案与知识库数据只保存在本机 SQLite，可在「备份与导出」中自行清除")
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func load() {
        workCount = ((try? WorkRepo(db: app.db).fetchAll()) ?? []).count
        scriptCount = ((try? ScriptRepo(db: app.db).fetchAll()) ?? []).count
        knowledgeCount = ((try? KnowledgeRepo(db: app.db).fetchAll()) ?? []).filter { $0.status != "archived" }.count
        predictionCount = ((try? PredictionRepo(db: app.db).fetchAll()) ?? []).count
    }
}
