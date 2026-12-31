import SwiftUI
import UniformTypeIdentifiers

struct BackupView: View {
    @EnvironmentObject private var app: AppState

    @State private var backupURL: URL?
    @State private var exportURL: URL?
    @State private var message: String?
    @State private var errorText: String?
    @State private var showImporter = false
    @State private var showClearConfirm = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                backupCard
                exportCard
                importCard
                clearCard
                if let message = message {
                    Text(message).font(.caption).foregroundStyle(Theme.green)
                }
                if let errorText = errorText {
                    Text(errorText).font(.caption).foregroundStyle(Theme.red)
                }
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .screenBackground()
        .navigationTitle("备份与导出")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [UTType.data], allowsMultipleSelection: false) { result in
            handleImport(result)
        }
        .confirmationDialog("确认清空全部业务数据？", isPresented: $showClearConfirm, titleVisibility: .visible) {
            Button("清空全部作品、文案、知识库与预测", role: .destructive) { clearAll() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("此操作不可恢复，建议先导出备份。登录账号与 AI 设置会保留。")
        }
    }

    private var backupCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "本地备份", subtitle: "生成完整的 SQLite 数据库副本，包含全部作品、截图、文案、知识库与预测")
                HStack(spacing: 10) {
                    Button {
                        makeBackup()
                    } label: {
                        Text("生成数据库备份").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    if let url = backupURL {
                        ShareLink(item: url) {
                            Text("分享")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 13)
                                .background(RoundedRectangle(cornerRadius: 14).fill(Theme.purple.opacity(0.2)))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.cardStroke, lineWidth: 1))
                        }
                    }
                }
                if let url = backupURL {
                    Text("已生成：\(url.lastPathComponent)")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    private var exportCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "JSON 导出", subtitle: "可读格式：作品、当前快照、文案库、知识库与预测记录")
                HStack(spacing: 10) {
                    Button {
                        makeExport()
                    } label: {
                        Text("导出 JSON").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    if let url = exportURL {
                        ShareLink(item: url) {
                            Text("分享")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 9)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.purple.opacity(0.2)))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cardStroke, lineWidth: 1))
                        }
                    }
                }
            }
        }
    }

    private var importCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "从备份恢复", subtitle: "选择之前导出的 .sqlite 备份文件，会覆盖当前业务数据（保留登录账号）")
                Button {
                    showImporter = true
                } label: {
                    Text("选择备份文件").frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private var clearCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "清空业务数据", subtitle: "作品、截图记录、文案、知识库、预测与请求日志")
                Button(role: .destructive) {
                    showClearConfirm = true
                } label: {
                    Text("清空全部业务数据")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.red)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.red.opacity(0.12)))
                }
            }
        }
    }

    private func makeBackup() {
        errorText = nil
        message = nil
        do {
            backupURL = try BackupService(db: app.db).exportBackup()
            message = "备份已生成"
        } catch {
            errorText = "备份失败：\(error.localizedDescription)"
        }
    }

    private func makeExport() {
        errorText = nil
        message = nil
        do {
            exportURL = try BackupService(db: app.db).exportJSON()
            message = "JSON 已导出"
        } catch {
            errorText = "导出失败：\(error.localizedDescription)"
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        errorText = nil
        message = nil
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("yinyu-restore-\(Int(Date().timeIntervalSince1970)).sqlite")
            do {
                if FileManager.default.fileExists(atPath: tmp.path) {
                    try FileManager.default.removeItem(at: tmp)
                }
                try FileManager.default.copyItem(at: url, to: tmp)
                try BackupService(db: app.db).importBackup(from: tmp)
                message = "备份已恢复"
                app.showToast("备份已恢复")
            } catch {
                errorText = "恢复失败：\(error.localizedDescription)"
            }
        case .failure(let error):
            errorText = "选择文件失败：\(error.localizedDescription)"
        }
    }

    private func clearAll() {
        errorText = nil
        message = nil
        do {
            try BackupService(db: app.db).clearBusinessData()
            app.showToast("已清空全部业务数据")
            message = "已清空全部业务数据"
        } catch {
            errorText = "清空失败：\(error.localizedDescription)"
        }
    }
}
