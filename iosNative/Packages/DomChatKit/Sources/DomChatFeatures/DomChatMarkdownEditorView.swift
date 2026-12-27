import SwiftUI
import DomChatContracts
import DomChatDesignSystem

/// Fullscreen Markdown & macro editor matching Android `DomChatMarkdownEditor` /
/// `FullScreenSystemPromptEditor`: Write / Live Preview toggle, macro chip bar,
/// live word & token count pill, and Save / Discard dirty guard.
public struct DomChatMarkdownEditorView: View {
    private let title: String
    private let subtitle: String?
    private let originalText: String
    private let display: DisplaySetting
    private let onSave: (String) -> Void
    private let onClose: () -> Void

    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @State private var draft: String
    @State private var mode: EditorMode = .write
    @State private var confirmDiscard = false

    private enum EditorMode: String, CaseIterable, Identifiable {
        case write = "Write"
        case preview = "Preview"
        var id: String { rawValue }
    }

    private let macroChips = [
        "{{char}}", "{{user}}", "{{time}}", "{{date}}",
        "{{random::yes::no}}", "{{roll::1d20}}", "{{scenario}}", "{{persona}}",
    ]

    public init(
        title: String,
        subtitle: String? = nil,
        text: String,
        display: DisplaySetting = DisplaySetting(),
        onSave: @escaping (String) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.originalText = text
        self.display = display
        self.onSave = onSave
        self.onClose = onClose
        self._draft = State(initialValue: text)
    }

    private var isDirty: Bool { draft != originalText }
    private var wordCount: Int { draft.split { $0.isWhitespace || $0.isNewline }.count }
    private var tokenCount: Int {
        guard !draft.isEmpty else { return 0 }
        var total = 0.0
        for scalar in draft.unicodeScalars {
            let v = scalar.value
            if (0x4E00...0x9FFF).contains(v) || (0x3040...0x30FF).contains(v) || (0xAC00...0xD7AF).contains(v) {
                total += 1.0
            } else if v > 0xFFFF {
                total += 2.0
            } else {
                total += 0.27
            }
        }
        return max(1, Int(ceil(total)))
    }

    public var body: some View {
        let dark = colorScheme == .dark
        VStack(spacing: 0) {
            DomChatSheetHeader(
                title: title,
                subtitle: subtitle,
                badge: isDirty ? "Unsaved" : nil,
                onClose: {
                    if isDirty { confirmDiscard = true } else { onClose() }
                }
            ) {
                Button("Save") {
                    DomChatKeyboard.dismiss()
                    onSave(draft)
                    onClose()
                }
                .domChatOledButtonStyle(emphasized: true)
            }

            HStack(spacing: 10) {
                DomChatSegmentedTabs(tabs: EditorMode.allCases, selection: $mode, height: 36, label: \.rawValue)
                Text("\(wordCount)w · ~\(tokenCount)t")
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(palette.onSurfaceVariant)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(dark ? Color.black : palette.surfaceContainerHigh, in: Capsule())
                    .overlay(Capsule().strokeBorder(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder, lineWidth: 0.5))
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)

            if mode == .write {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(macroChips, id: \.self) { chip in
                            Button(chip) {
                                draft.append(draft.isEmpty || draft.hasSuffix(" ") || draft.hasSuffix("\n") ? chip : " \(chip)")
                            }
                            .font(.caption2.monospaced().weight(.semibold))
                            .foregroundStyle(palette.onSurface)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(dark ? Color.black : palette.surfaceContainerHigh, in: Capsule())
                            .overlay(Capsule().strokeBorder(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder, lineWidth: 0.5))
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.vertical, 8)

                TextEditor(text: $draft)
                    .font(.system(size: 14.5, design: .monospaced))
                    .foregroundStyle(palette.onSurface)
                    .scrollContentBackground(.hidden)
                    .padding(12)
                    .background(dark ? palette.surfaceContainer : palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder, lineWidth: 0.5)
                    )
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
            } else {
                ScrollView {
                    if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        DomChatEmptyStateCard(
                            icon: "doc.text",
                            title: "Nothing to Preview",
                            message: "Switch back to Write to compose Markdown or insert macros."
                        )
                        .padding(20)
                    } else {
                        RoleplayRichTextView(text: draft, display: display, palette: palette)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background(dark ? palette.surfaceContainer : palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder, lineWidth: 0.5)
                            )
                            .padding(16)
                    }
                }
            }
        }
        .background(palette.background.ignoresSafeArea())
        .domChatDestructiveConfirm(
            isPresented: $confirmDiscard,
            title: "Discard Changes?",
            message: "You have unsaved edits in \(title).",
            confirmLabel: "Discard",
            onConfirm: onClose
        )
    }
}
