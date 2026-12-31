import SwiftUI
import Charts

struct DashboardView: View {
    @EnvironmentObject private var app: AppState
    @State private var periodDays: Int = 30     // 0 = 全部
    @State private var stats: AccountStats?
    @State private var trend: [TrendPoint] = []
    @State private var followersInput: String = ""
    @State private var showFollowersAlert = false
    @State private var loadError: String?

    private var periodOptions: [(label: String, value: Int)] {
        [("近7天", 7), ("近30天", 30), ("近90天", 90), ("全部", 0)]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                periodPicker
                if let loadError = loadError {
                    GlassCard {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.red)
                            Text(loadError).font(.caption).foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                if let stats = stats {
                    if stats.workCount == 0 {
                        emptyCard
                    } else {
                        statsGrid(stats)
                        trendCard
                        if !stats.missingFields.isEmpty {
                            missingCard(stats)
                        }
                    }
                } else {
                    LoadBanner(text: "正在读取本地数据…")
                }
                aiNoticeCard
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .screenBackground()
        .navigationTitle("运营总览")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                NavigationLink {
                    PredictionView()
                } label: {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                }
            }
        }
        .task(id: app.dataVersion) { load() }
        .onChange(of: periodDays) { _ in load() }
        .alert("录入当前粉丝数", isPresented: $showFollowersAlert) {
            TextField("粉丝数", text: $followersInput).keyboardType(.numberPad)
            Button("保存") {
                let v = Int(followersInput.trimmingCharacters(in: .whitespaces))
                try? StatsService(db: app.db).setAccountFollowers(v)
                app.showToast(v != nil ? "粉丝数已保存" : "已清除粉丝数")
                load()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("粉丝数只保存在本机，可从账号主页截图导入或手动填写")
        }
    }

    private var periodPicker: some View {
        HStack(spacing: 8) {
            ForEach(periodOptions.indices, id: \.self) { idx in
                let option = periodOptions[idx]
                Button {
                    periodDays = option.value
                } label: {
                    Text(option.label)
                        .font(.caption.weight(periodDays == option.value ? .semibold : .regular))
                        .foregroundStyle(periodDays == option.value ? .white : Theme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            Capsule().fill(periodDays == option.value ? Theme.purple : Theme.purple.opacity(0.14))
                        )
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
    }

    private var emptyCard: some View {
        GlassCard(padding: 24) {
            VStack(spacing: 14) {
                Image(systemName: "tray.and.arrow.down.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(Theme.purpleLight)
                Text("还没有作品数据")
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                Text("导入抖音截图或手动录入后，这里会展示真实的播放、互动与涨粉统计。没有录入的数据会显示「待录入」，不会编造。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                Button {
                    app.selectedTab = 1
                } label: {
                    Text("去导入作品截图")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    private func statsGrid(_ stats: AccountStats) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            StatTile(title: "作品总数", value: "\(stats.workCount)", hint: periodLabel)
            StatTile(title: "总播放", value: formatNumber(stats.totalPlays))
            StatTile(title: "总点赞", value: formatNumber(stats.totalLikes))
            StatTile(title: "总评论", value: formatNumber(stats.totalComments))
            StatTile(title: "总分享", value: formatNumber(stats.totalShares))
            StatTile(title: "总收藏", value: formatNumber(stats.totalCollects))
            StatTile(title: "粉丝数", value: stats.followers.map { formatNumber($0) } ?? "待录入", hint: stats.followers == nil ? "点击下方录入" : nil)
            StatTile(title: "净涨粉", value: stats.netFollowers == 0 ? "待录入" : (stats.netFollowers > 0 ? "+\(stats.netFollowers)" : "\(stats.netFollowers)"))
            StatTile(title: "平均完播率", value: formatPercent(stats.avgCompletionRate))
            StatTile(title: "平均互动率", value: formatPercent(stats.avgEngageRate))
        }
    }

    private var periodLabel: String {
        periodOptions.first { $0.value == periodDays }?.label ?? "全部"
    }

    private var trendCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "播放趋势", subtitle: "按作品发布日期聚合（\(periodLabel)）")
                if trend.isEmpty {
                    Text("所选时间范围内没有带发布时间的作品，暂时无法绘制趋势。")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 24)
                } else {
                    Chart(trend) { point in
                        AreaMark(
                            x: .value("日期", point.date),
                            y: .value("播放", point.plays)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(
                            LinearGradient(colors: [Theme.purple.opacity(0.5), Theme.purple.opacity(0.02)],
                                           startPoint: .top, endPoint: .bottom)
                        )
                        LineMark(
                            x: .value("日期", point.date),
                            y: .value("播放", point.plays)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(Theme.purpleLight)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .symbol(.circle)
                        .symbolSize(36)
                    }
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                            AxisGridLine().foregroundStyle(Theme.cardStroke)
                            AxisValueLabel().foregroundStyle(Theme.textTertiary)
                        }
                    }
                    .chartYAxis {
                        AxisMarks { _ in
                            AxisGridLine().foregroundStyle(Theme.cardStroke)
                            AxisValueLabel().foregroundStyle(Theme.textTertiary)
                        }
                    }
                    .frame(height: 190)
                }
            }
        }
    }

    private func missingCard(_ stats: AccountStats) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Theme.amber)
                    Text("以下数据尚未录入：\(stats.missingFields.joined(separator: "、"))")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                HStack(spacing: 10) {
                    Button {
                        app.selectedTab = 1
                    } label: {
                        Text("导入截图")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    Button {
                        followersInput = stats.followers.map { String($0) } ?? ""
                        showFollowersAlert = true
                    } label: {
                        Text(stats.followers == nil ? "录入粉丝数" : "修改粉丝数")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
        }
    }

    private var aiNoticeCard: some View {
        GlassCard {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "info.circle.fill")
                    .foregroundStyle(Theme.purpleLight)
                VStack(alignment: .leading, spacing: 4) {
                    Text("数据说明")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("总览所有数字都来自本机已录入的作品快照与统计，未录入的指标显示「待录入」。预测与 AI 点评在对应页面单独展示并标注依据。")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    private func load() {
        let service = StatsService(db: app.db)
        do {
            let period: Int? = periodDays == 0 ? nil : periodDays
            stats = try service.stats(periodDays: period)
            let trendDays = periodDays == 0 ? 3650 : periodDays
            trend = try service.trend(periodDays: trendDays)
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }
}
