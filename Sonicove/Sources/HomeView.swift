//
//  HomeView.swift
//  Sonicove
//
//  Apple Music 首页：大标题 + 横滑卡片流 + 最近播放。
//

import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var providers: ProviderRegistry
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerManager

    @State private var sections: [HomeSection] = []
    @State private var isLoading = true
    @State private var greeting: String = HomeView.greetingText()

    var body: some View {
        NavigationView {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 26) {
                    header

                    if isLoading && sections.isEmpty {
                        skeleton
                    } else {
                        if !library.recentlyPlayed.isEmpty {
                            recentSection
                        }

                        ForEach(sections) { section in
                            sectionView(section)
                        }

                        if sections.isEmpty {
                            emptyState
                        }
                    }

                    footer
                        .padding(.bottom, 100)
                }
                .padding(.horizontal, 18)
                .padding(.top, 4)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationBarHidden(true)
            .refreshableIfAvailable {
                await reload()
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .task {
            if sections.isEmpty { await reload() }
        }
    }

    // MARK: - 顶部

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(greeting)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Theme.accent)
            Text("马上聆听")
                .font(.system(size: 34, weight: .bold))
                .foregroundColor(Theme.primaryText)
            Text(subtitleText)
                .font(.system(size: 12))
                .foregroundColor(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }

    private var subtitleText: String {
        let names = providers.providers
            .filter { $0.isEnabled && $0.source != .local }
            .map { $0.source.shortName }
        if names.isEmpty { return "所有平台均已关闭，可在资料库中打开" }
        return "聚合 " + names.joined(separator: " · ")
    }

    // MARK: - 最近播放

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "继续聆听") {
                openFullPlayer()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(library.recentlyPlayed.prefix(10)) { song in
                        Button {
                            player.play(song: song, in: Array(library.recentlyPlayed))
                        } label: {
                            MediaCard(
                                title: song.title,
                                subtitle: song.artist,
                                artworkURL: song.artworkURL,
                                seed: song.id
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.horizontal, 18)
            }
            .padding(.horizontal, -18)
        }
    }

    // MARK: - 分区

    @ViewBuilder
    private func sectionView(_ section: HomeSection) -> some View {
        switch section.kind {
        case .coverRow, .featureRow:
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: section.title, subtitle: section.subtitle) {
                    // 目前直接播放该分区第一张歌单
                    if let first = section.playlists.first {
                        player.play(playlist: first)
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(section.playlists) { playlist in
                            NavigationLink(destination: PlaylistDetailView(playlist: playlist)) {
                                MediaCard(
                                    title: playlist.title,
                                    subtitle: playlist.subtitle,
                                    artworkURL: playlist.artworkURL,
                                    seed: playlist.id,
                                    tint: playlist.artworkURL == nil ? playlist.gradient : nil
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                    .padding(.horizontal, 18)
                }
                .padding(.horizontal, -18)
            }

        case .songList:
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: section.title, subtitle: section.subtitle) {
                    if let first = section.songs.first {
                        player.play(song: first, in: section.songs)
                    }
                }
                VStack(spacing: 0) {
                    ForEach(section.songs.indices, id: \.self) { index in
                        let song = section.songs[index]
                        SongRow(song: song, index: index + 1, showsArtwork: true, showsSource: true, context: section.songs)
                        if index != section.songs.count - 1 {
                            Divider().overlay(Theme.hairline)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: Theme.cornerMedium, style: .continuous)
                        .fill(Theme.card)
                )
            }
        }
    }

    // MARK: - 占位 / 空态

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 16) {
            RoundedRectangle(cornerRadius: 10).fill(Theme.card).frame(width: 160, height: 18)
            HStack(spacing: 14) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 10).fill(Theme.card).frame(width: 148, height: 148)
                }
            }
            RoundedRectangle(cornerRadius: 10).fill(Theme.card).frame(height: 72)
            RoundedRectangle(cornerRadius: 10).fill(Theme.card).frame(height: 72)
        }
        .redacted(reason: .placeholder)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "antenna.radiowaves.left.and.right.slash")
                .font(.system(size: 34, weight: .regular))
                .foregroundColor(Theme.tertiaryText)
            Text("没有启用任何平台")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Theme.primaryText)
            Text("到「资料库 → 音乐平台」打开想聚合的来源")
                .font(.system(size: 13))
                .foregroundColor(Theme.secondaryText)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 50)
    }

    private var footer: some View {
        VStack(spacing: 6) {
            Image(systemName: "waveform")
                .font(.system(size: 18))
                .foregroundColor(Theme.tertiaryText)
            Text("Muya 聚合音乐 · UI 演示版")
                .font(.system(size: 11))
                .foregroundColor(Theme.tertiaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 18)
    }

    // MARK: - 动作

    private func reload() async {
        isLoading = true
        let loaded = await providers.homeSections()
        await MainActor.run {
            sections = loaded
            isLoading = false
        }
    }

    private func openFullPlayer() {
        guard player.currentSong != nil, let first = library.recentlyPlayed.first else { return }
        if player.currentSong == nil {
            player.play(song: first, in: library.recentlyPlayed)
        }
        player.isShowingFullPlayer = true
    }

    private static func greetingText() -> String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<11: return "早上好"
        case 11..<14: return "中午好"
        case 14..<18: return "下午好"
        case 18..<23: return "晚上好"
        default: return "夜深了"
        }
    }
}

// MARK: - iOS 15 下拉刷新兼容

extension View {
    @ViewBuilder
    func refreshableIfAvailable(action: @escaping () async -> Void) -> some View {
        if #available(iOS 15.0, *) {
            self.refreshable { await action() }
        } else {
            self
        }
    }
}