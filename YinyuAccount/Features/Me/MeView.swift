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

    private var aboutCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("关于")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text("音羽陪跑账号分析 v2.3 · 仅供内部使用\n主题：曜石黑 × 香槟金（黑色与银白为主，金色只做点睛）\n流畅度：开启 ProMotion 120Hz（CADisableMinimumFrameDurationOnPhone），背景光斑改为原生帧率渲染\n开屏界面：黑金科技感开屏（HUD 圆环 / 雷达扫掠 / 真实音频波形 / 欢迎语打字机 / 进度弧），背景音乐与 9.45 秒动画严格同步，右上角可跳过并立即停止音频；底部水印「本软件由然羽工作室独家授权」\n截图识别：本地 Vision OCR + 规则解析，支持单作品数据 / 作品分析 / 粉丝分析 / 粉丝画像 / 粉丝兴趣；总览净涨粉与粉丝数自动取「粉丝分析截图」的 30 日/7 日净增与粉丝指数\n单作品三张分屏：标题与流量、平均播放时长与涨粉、脱粉等分屏自动合并为同一条作品并补齐 9 项指标；粉丝分析 / 画像 / 兴趣同类型多张截图也会合并互补\n置信度与 AI 校准：每张截图与合并结果都显示综合置信度，可再次点击「AI 校准置信度」让 DeepSeek 只依据 OCR 文字复核数值并优化结果\nAI 文案库：根据历史作品、历史话题与内容方向批量生成参考文案，可逐条自行改写、复制或转为脚本\nAI 接口：DeepSeek（兼容 /chat/completions 协议）\n作品预测：标题 + 完整文案 + 话题 + 场景/情绪 + 时长综合预测；预测记录可直接「填写回填」实际数据并自动校准\n作品编辑与合并：编辑作品会带入当前数据、留空字段保留原值；多张作品截图（单作品数据 / 作品分析列表）可一次合并为同一作品并补齐空缺指标\n增长引擎：涨粉漏斗 / 爆款基因 / 时段热力 / 选题矩阵 / 目标追踪 / 高低作品对比（自动挑选最高与最低分作品对比原因）\n所有作品、文案与知识库数据只保存在本机 SQLite，可在「备份与导出」中自行清除")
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
