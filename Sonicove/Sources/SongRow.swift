//
//  SongRow.swift
//  Sonicove
//
//  Apple Music 风格曲目行：小封面 + 标题/艺人 + 右侧时长 + 更多按钮。
//

import SwiftUI

struct SongRow: View {
    @EnvironmentObject private var player: PlayerManager
    @EnvironmentObject private var library: LibraryStore
    let song: Song
    var index: Int? = nil
    var showsArtwork: Bool = true
    var showsSource: Bool = false
    /// 点击播放时使用的上下文列表（决定队列），留空则只播这一首。
    var context: [Song] = []

    @State private var showsActions = false

    private var isCurrent: Bool { player.currentSong?.id == song.id }

    var body: some View {
        HStack(spacing: 12) {
            if let index, !showsArtwork {
                Text("\(index)")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundColor(Theme.secondaryText)
                    .frame(width: 22, alignment: .trailing)
            }

            if showsArtwork {
                ArtworkView(url: song.artworkURL, seed: song.id, corner: 6)
                    .frame(width: 46, height: 46)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(isCurrent ? Theme.accent : Theme.primaryText)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Text(song.artist)
                        .font(.system(size: 13))
                        .foregroundColor(Theme.secondaryText)
                        .lineLimit(1)
                    if showsSource {
                        SourceBadge(source: song.source, compact: true)
                    }
                }
            }

            Spacer(minLength: 8)

            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(Theme.tertiaryText)
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
                .onTapGesture { showsActions = true }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture {
            library.markPlayed(song)
            let queue = context.isEmpty ? (player.queue.contains(where: { $0.id == song.id }) ? player.queue : [song]) : context
            player.play(song: song, in: queue)
        }
        .contextMenu {
            Button {
                library.markPlayed(song)
                player.playNext(song)
            } label: {
                Label("下一首播放", systemImage: "text.line.first.and.arrowtriangle.forward")
            }
            Button {
                library.toggleLike(song)
            } label: {
                Label(library.isLiked(song) ? "取消喜欢" : "喜欢", systemImage: library.isLiked(song) ? "heart.slash" : "heart")
            }
        }
        .confirmationDialog(song.title, isPresented: $showsActions, titleVisibility: .visible) {
            Button("下一首播放") { player.playNext(song) }
            Button(library.isLiked(song) ? "取消喜欢" : "喜欢") { library.toggleLike(song) }
            ForEach(library.playlists) { playlist in
                Button("加入「\(playlist.title)」") { library.add(song, to: playlist.id) }
            }
            Button("取消", role: .cancel) {}
        }
    }
}

/// 紧凑的「最近播放」横滑卡片（大封面 + 标题）。
struct MediaCard: View {
    let title: String
    let subtitle: String?
    let artworkURL: URL?
    let seed: String
    var width: CGFloat = 148
    var tint: LinearGradient? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Group {
                if let tint {
                    ZStack {
                        tint
                        Image(systemName: "music.quarternote.3")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundColor(.white.opacity(0.85))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    ArtworkView(url: artworkURL, seed: seed, corner: 10, showsShadow: true)
                }
            }
            .frame(width: width, height: width)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Theme.primaryText)
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundColor(Theme.secondaryText)
                        .lineLimit(1)
                }
            }
            .frame(width: width, alignment: .leading)
        }
    }
}

/// 分区标题 + 「查看全部」
struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var actionTitle: String? = "查看全部"
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundColor(Theme.primaryText)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundColor(Theme.secondaryText)
                }
            }
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Theme.accent)
            }
        }
    }
}