//
//  QQLibraryView.swift
//  Sonicove
//
//  QQ 音乐库：我的收藏、我的歌单、会员身份；收藏支持直接播放与取消。
//

import SwiftUI

struct QQLibraryView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var player: PlayerManager
    @ObservedObject private var account = AccountStore.shared

    @State private var favorites: [Song] = []
    @State private var playlists: [QQPlaylistItem] = []
    @State private var vipLabel: String?
    @State private var isLoading = false
    @State private var openedPlaylist: QQLibraryPlaylist?

    private var api: QQWebAPI { QQWebAPI(cookie: account.qqCookie) }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let vipLabel {
                        HStack(spacing: 8) {
                            LucideIcon(name: "user", size: 16, color: Theme.accent)
                            Text(vipLabel)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(Theme.primaryText)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.card))
                    }

                    if !playlists.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("我的歌单")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundColor(Theme.primaryText)
                            ForEach(playlists) { item in
                                Button {
                                    openedPlaylist = QQLibraryPlaylist(id: item.id, name: item.name)
                                } label: {
                                    HStack(spacing: 10) {
                                        ArtworkView(url: item.cover.flatMap { URL(string: $0) }, seed: item.id, corner: 6)
                                            .frame(width: 44, height: 44)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.name)
                                                .font(.system(size: 14, weight: .medium))
                                                .foregroundColor(Theme.primaryText)
                                                .lineLimit(1)
                                            Text("\(item.count) 首")
                                                .font(.system(size: 11))
                                                .foregroundColor(Theme.tertiaryText)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(Theme.tertiaryText)
                                    }
                                    .padding(.vertical, 4)
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("我的收藏")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundColor(Theme.primaryText)
                            Spacer()
                            if !favorites.isEmpty {
                                Button("播放全部") {
                                    if let first = favorites.first {
                                        player.play(song: first, in: favorites)
                                    }
                                }
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(Theme.accent)
                            }
                        }

                        if isLoading {
                            ProgressView().tint(.white).frame(maxWidth: .infinity).padding(.vertical, 30)
                        } else if favorites.isEmpty {
                            Text(account.hasQQ ? "收藏为空，或接口需要更完整的登录态" : "先填入 QQ Cookie")
                                .font(.system(size: 12))
                                .foregroundColor(Theme.tertiaryText)
                                .padding(.vertical, 20)
                        } else {
                            ForEach(favorites) { song in
                                SongRow(song: song, showsArtwork: true, context: favorites)
                            }
                        }
                    }
                }
                .padding(18)
                .padding(.bottom, 80)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("QQ 音乐库")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        Task { await reload() }
                    } label: {
                        LucideIcon(name: "download", size: 16, color: Theme.accent)
                    }
                }
            }
            .sheet(item: $openedPlaylist) { item in
                QQPlaylistSongsView(playlistID: item.id, title: item.name)
            }
        }
        .preferredColorScheme(.dark)
        .task { await reload() }
    }

    private func reload() async {
        isLoading = true
        let loadedFavorites = await api.fetchFavorites()
        let loadedPlaylists = await api.fetchPlaylists()
        let vip = await api.vipStatus()
        await MainActor.run {
            favorites = loadedFavorites
            playlists = loadedPlaylists
            vipLabel = vip
            isLoading = false
        }
    }
}

struct QQPlaylistItem: Identifiable {
    let id: String
    let name: String
    let cover: String?
    let count: Int
}

struct QQLibraryPlaylist: Identifiable {
    let id: String
    let name: String
}

struct QQPlaylistSongsView: View {
    @Environment(\.dismiss) private var dismiss
    let playlistID: String
    let title: String
    @State private var songs: [Song] = []
    @ObservedObject private var account = AccountStore.shared

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(songs) { song in
                        SongRow(song: song, showsArtwork: true, context: songs)
                        Divider().overlay(Theme.hairline)
                    }
                    if songs.isEmpty {
                        Text("没有拉到歌曲，可能需要更完整的登录态")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.tertiaryText)
                            .padding(.vertical, 40)
                    }
                }
                .padding(18)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .task {
                songs = await QQWebAPI(cookie: account.qqCookie).playlistSongs(id: playlistID)
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - 酷狗资料库区块

struct KugouLibrarySection: View {
    @ObservedObject private var service = KugouLibraryService.shared
    @EnvironmentObject private var player: PlayerManager

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let vip = service.vipLabel {
                Label(vip, systemImage: "checkmark.seal.fill")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.accent)
            }

            HStack(spacing: 8) {
                ForEach(service.playlists.prefix(4)) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        ArtworkView(url: item.cover.flatMap { URL(string: $0) }, seed: item.id, corner: 6)
                            .frame(width: 64, height: 64)
                        Text(item.name)
                            .font(.system(size: 11))
                            .foregroundColor(Theme.primaryText)
                            .lineLimit(1)
                    }
                    .frame(width: 64)
                }
                if service.playlists.isEmpty {
                    Text("填入酷狗 token 后显示歌单")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.tertiaryText)
                }
            }

            HStack(spacing: 8) {
                statBadge(title: "云盘", value: service.cloudSongs.count)
                statBadge(title: "历史", value: service.history.count)
                Button {
                    Task { await service.refresh() }
                } label: {
                    Text(service.isLoading ? "刷新中…" : "刷新")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Theme.primaryText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Theme.cardElevated))
                }
                .buttonStyle(PlainButtonStyle())
            }

            if !service.history.isEmpty {
                Button {
                    if let first = service.history.first {
                        player.play(song: first, in: service.history)
                    }
                } label: {
                    Text("播放最近听的")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.accent)
                }
            }
        }
    }

    private func statBadge(title: String, value: Int) -> some View {
        HStack(spacing: 4) {
            LucideIcon(name: "cloud", size: 13, color: Theme.secondaryText)
            Text("\(title) \(value)")
                .font(.system(size: 12))
                .foregroundColor(Theme.secondaryText)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Theme.cardElevated))
    }
}
