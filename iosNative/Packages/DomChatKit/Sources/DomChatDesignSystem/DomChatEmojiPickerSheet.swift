import SwiftUI

/// Searchable emoji & SF Symbol icon picker (`MaterialIconPickerDialog` / `EmojiPicker`)
/// for Lorebooks, Groups, Avatars, and Skills.
public struct DomChatEmojiPickerSheet: View {
    public enum PickedIcon: Sendable, Equatable {
        case emoji(String)
        case symbol(String)
    }

    private let onPick: (PickedIcon) -> Void
    private let onClose: () -> Void

    @Environment(\.domChatPalette) private var palette
    @State private var search = ""
    @State private var tab: PickerTab = .emojis

    private enum PickerTab: String, CaseIterable, Identifiable {
        case emojis = "Emojis"
        case symbols = "Icons"
        var id: String { rawValue }
    }

    private let emojis: [(String, String)] = [
        ("📚", "book lore library"), ("⚔️", "sword combat fantasy"), ("🔮", "magic crystal arcane"),
        ("🌙", "moon night dark"), ("⭐", "star space favorite"), ("🔥", "fire hot action"),
        ("💬", "chat bubble talk"), ("🎭", "roleplay drama mask"), ("👑", "crown royal king queen"),
        ("🐉", "dragon beast fantasy"), ("🚀", "rocket sci-fi space"), ("🤖", "robot ai mecha"),
        ("💌", "love heart romance"), ("🖤", "black heart dark"), ("☕", "coffee cafe cozy"),
        ("🌧️", "rain storm weather"), ("🏛️", "temple archive city"), ("🗺️", "map world travel"),
        ("🧪", "potion alchemy lab"), ("🗝️", "key secret vault"), ("⚡", "spark lightning fast"),
        ("🌿", "nature forest plant"), ("🩸", "blood vampire gothic"), ("🎵", "music song bard"),
    ]

    private let symbols: [(String, String)] = [
        ("book.closed.fill", "book lore"), ("sparkles", "magic sparkles"), ("flame.fill", "fire flame"),
        ("moon.stars.fill", "moon night"), ("heart.fill", "heart romance"), ("crown.fill", "crown"),
        ("shield.fill", "shield armor"), ("bolt.fill", "bolt fast"), ("globe", "world globe"),
        ("folder.fill", "folder group"), ("star.fill", "star"), ("cpu", "cpu ai"),
        ("wand.and.stars", "wand magic"), ("leaf.fill", "leaf nature"), ("theatermasks.fill", "drama"),
        ("map.fill", "map"), ("lock.fill", "lock secret"), ("person.2.fill", "people"),
    ]

    public init(onPick: @escaping (PickedIcon) -> Void, onClose: @escaping () -> Void) {
        self.onPick = onPick
        self.onClose = onClose
    }

    public var body: some View {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        VStack(spacing: 12) {
            DomChatSheetHeader(title: "Choose Icon", subtitle: "Pick an emoji or symbol", onClose: onClose)

            DomChatSegmentedTabs(tabs: PickerTab.allCases, selection: $tab, label: \.rawValue)
                .padding(.horizontal, 16)

            DomChatSearchBar(text: $search, placeholder: "Filter icons...")
                .padding(.horizontal, 16)

            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                    if tab == .emojis {
                        ForEach(emojis.filter { q.isEmpty || $0.1.contains(q) }, id: \.0) { item in
                            Button {
                                onPick(.emoji(item.0))
                                onClose()
                            } label: {
                                Text(item.0)
                                    .font(.title2)
                                    .frame(height: 46)
                                    .frame(maxWidth: .infinity)
                                    .background(palette.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    } else {
                        ForEach(symbols.filter { q.isEmpty || $0.1.contains(q) || $0.0.contains(q) }, id: \.0) { item in
                            Button {
                                onPick(.symbol(item.0))
                                onClose()
                            } label: {
                                Image(systemName: item.0)
                                    .font(.title3)
                                    .foregroundStyle(palette.onSurface)
                                    .frame(height: 46)
                                    .frame(maxWidth: .infinity)
                                    .background(palette.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 20)
            }
        }
        .background(palette.background.ignoresSafeArea())
    }
}
