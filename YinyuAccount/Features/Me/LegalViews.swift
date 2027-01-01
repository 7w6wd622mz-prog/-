import SwiftUI

// MARK: - AI 版权与数据声明

struct AICopyrightStatementView: View {
    var body: some View {
        LegalDocumentView(
            title: LegalContent.aiCopyrightTitle,
            subtitle: LegalContent.aiCopyrightSubtitle,
            badge: "AI · 版权 · 数据",
            symbol: "checkmark.seal.fill",
            sections: LegalContent.aiCopyrightSections,
            identifierPrefix: "legal_ai"
        )
    }
}

// MARK: - 隐私介绍

struct PrivacyIntroView: View {
    var body: some View {
        LegalDocumentView(
            title: LegalContent.privacyTitle,
            subtitle: LegalContent.privacySubtitle,
            badge: "本机 · 权限 · 清除",
            symbol: "hand.raised.fill",
            sections: LegalContent.privacySections,
            identifierPrefix: "legal_privacy"
        )
    }
}

// MARK: - 通用法律文档页

private struct LegalDocumentView: View {
    let title: String
    let subtitle: String
    let badge: String
    let symbol: String
    let sections: [LegalSection]
    let identifierPrefix: String

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                headerCard
                ForEach(Array(sections.enumerated()), id: \.offset) { pair in
                    sectionCard(index: pair.offset + 1, section: pair.element)
                }
                footerCard
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .screenBackground()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var headerCard: some View {
        GlassCard(padding: 18, glow: Theme.gold) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(Theme.gold.opacity(0.14))
                            .frame(width: 38, height: 38)
                        Image(systemName: symbol)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.goldLight)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(.system(size: 19, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                            .accessibilityIdentifier("\(identifierPrefix)_doc_title")
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 6) {
                    Text(badge)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.goldLight)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Theme.gold.opacity(0.14)))
                        .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.30), lineWidth: 0.8))
                    Text(LegalContent.legalUpdatedNote)
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.textTertiary)
                }
                Text("\(LegalContent.appName) · \(LegalContent.studioName)")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func sectionCard(index: Int, section: LegalSection) -> some View {
        GlassCard(padding: 16) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .top, spacing: 8) {
                    Text(String(format: "%02d", index))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.gold)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.gold.opacity(0.12)))
                    Text(section.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.goldLight)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                ForEach(Array(section.paragraphs.enumerated()), id: \.offset) { pair in
                    HStack(alignment: .top, spacing: 7) {
                        Circle()
                            .fill(Theme.gold.opacity(0.6))
                            .frame(width: 3.5, height: 3.5)
                            .padding(.top, 6)
                        Text(pair.element)
                            .font(.system(size: 12.5, weight: .regular))
                            .lineSpacing(3)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var footerCard: some View {
        GlassCard(padding: 16) {
            VStack(spacing: 6) {
                Text(LegalContent.licenseLine)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(LegalContent.rightsLine)
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                Text(LegalContent.studioName + " · " + LegalContent.internalUse)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.textTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}
