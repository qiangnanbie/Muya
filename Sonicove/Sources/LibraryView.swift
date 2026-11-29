//
//  LibraryView.swift
//  Sonicove
//
//  资料库：最近播放 / 喜欢的歌曲 / 我的歌单 / 本地文件 / 音乐平台开关。
//

import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var providers: ProviderRegistry
    @EnvironmentObject private var player: PlayerManager

    @State private var localSongs: [Song] = []
    @State private var showsCreateSheet = false
    @State private var activeSheet: LibrarySheet?
    @State private var showsIntegrations = false

    enum LibrarySheet: Identifiable {
        case liked
        case recent
        case local
        case playlist(String)

        var id: String {
            switch self {
            case .liked: return "liked"
            case .recent: return "recent"
            case .local: return "local"
            case .playlist(let id): return id
            }
        }
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("资料库")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundColor(Theme.primaryText)
                        .padding(.top, 8)

                    topRow

                    if !library.playlists.isEmpty {
                        playlistsSection
                    }

                    platformsSection

                    integrationsEntry

                    Color.clear.frame(height: 100)
                }
                .padding(.horizontal, 18)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(item: $activeSheet) { sheet in
            NavigationView {
                Group {
                    switch sheet {
                    case .liked:
                        SongCollectionView(title: "喜欢的歌曲", songs: library.likedSongs)
                    case .recent:
                        SongCollectionView(title: "最近播放", songs: library.recentlyPlayed)
                    case .local:
                        SongCollectionView(title: "本地文件", songs: localSongs)
                    case .playlist(let id):
                        if let playlist = library.playlist(id) {
                            PlaylistDetailView(playlist: playlist)
                        } else {
                            Text("歌单已删除").foregroundColor(Theme.secondaryText)
                        }
                    }
                }
                .background(Theme.background.ignoresSafeArea())
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("完成") { activeSheet = nil }
                    }
                }
            }
        }
        .sheet(isPresented: $showsIntegrations) {
            IntegrationsView()
        }
        .sheet(isPresented: $showsCreateSheet) {
            CreatePlaylistSheet { name in
                library.createPlaylist(title: name)
            }
        }
        .onAppear {
            localSongs = LocalLibrary.scan()
        }
    }

    // MARK: - 顶部三卡

    private var topRow: some View {
        HStack(spacing: 12) {
            entryCard(
                title: "最近播放",
                count: library.recentlyPlayed.count,
                icon: "clock.fill",
                tint: Color(red: 0.36, green: 0.56, blue: 0.98)
            ) { activeSheet = .recent }

            entryCard(
                title: "喜欢",
                count: library.likedSongs.count,
                icon: "heart.fill",
                tint: Theme.accent
            ) { activeSheet = .liked }

            entryCard(
                title: "本地",
                count: localSongs.count,
                icon: "arrow.down.circle.fill",
                tint: Color(red: 0.20, green: 0.78, blue: 0.62)
            ) { activeSheet = .local }
        }
    }

    private func entryCard(title: String, count: Int, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 34, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(tint)
                    )
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(count)")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(Theme.primaryText)
                    Text(title)
                        .font(.system(size: 11))
                        .foregroundColor(Theme.secondaryText)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: Theme.cornerMedium, style: .continuous)
                    .fill(Theme.card)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }

    // MARK: - 歌单

    private var playlistsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "我的歌单", subtitle: nil, actionTitle: "新建") {
                showsCreateSheet = true
            }

            VStack(spacing: 0) {
                ForEach(library.playlists) { playlist in
                    HStack(spacing: 12) {
                        ArtworkView(url: playlist.artworkURL, seed: playlist.id, corner: 6)
                            .frame(width: 52, height: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(playlist.title)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(Theme.primaryText)
                                .lineLimit(1)
                            Text("\(playlist.songs.count) 首歌曲")
                                .font(.system(size: 12))
                                .foregroundColor(Theme.secondaryText)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.tertiaryText)
                    }
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                    .onTapGesture { activeSheet = .playlist(playlist.id) }
                    .contextMenu {
                        Button(role: .destructive) {
                            library.deletePlaylist(playlist.id)
                        } label: {
                            Label("删除歌单", systemImage: "trash")
                        }
                    }
                    if playlist.id != library.playlists.last?.id {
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

    // MARK: - 接入入口

    private var integrationsEntry: some View {
        Button {
            showsIntegrations = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.accent))
                VStack(alignment: .leading, spacing: 1) {
                    Text("接入与音源")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(Theme.primaryText)
                    Text("账号、洛雪脚本、汽水解析、更新")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.tertiaryText)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.tertiaryText)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: Theme.cornerMedium, style: .continuous).fill(Theme.card))
        }
        .buttonStyle(PlainButtonStyle())
    }

    // MARK: - 平台

    private var platformsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "音乐平台", subtitle: "同一次搜索会并发查询所有已启用平台", actionTitle: nil, action: nil)

            VStack(spacing: 0) {
                ForEach(MusicSource.allCases.filter { $0 != .local }, id: \.self) { source in
                    let enabled = providers.enabledSources.contains(source)
                    HStack(spacing: 12) {
                        Image(systemName: source.iconName)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(source.tint))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(source.displayName)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(Theme.primaryText)
                            Text("首页推荐 + 聚合搜索")
                                .font(.system(size: 11))
                                .foregroundColor(Theme.tertiaryText)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { enabled },
                            set: { newValue in providers.toggle(source, enabled: newValue) }
                        ))
                        .labelsHidden()
                        .toggleStyle(SwitchToggleStyle(tint: Theme.accent))
                    }
                    .padding(.vertical, 9)

                    if source != MusicSource.allCases.filter({ $0 != .local }).last {
                        Divider().overlay(Theme.hairline)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: Theme.cornerMedium, style: .continuous)
                    .fill(Theme.card)
            )
        }
    }
}

// MARK: - 通用歌曲集合页

struct SongCollectionView: View {
    @EnvironmentObject private var player: PlayerManager
    let title: String
    let songs: [Song]

    var body: some View {
        Group {
            if songs.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 30))
                        .foregroundColor(Theme.tertiaryText)
                    Text("还没有内容")
                        .font(.system(size: 15))
                        .foregroundColor(Theme.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(songs.indices, id: \.self) { index in
                            let song = songs[index]
                            SongRow(song: song, showsArtwork: true, showsSource: true, context: songs)
                            if index != songs.count - 1 {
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
                    .padding(.horizontal, 18)
                    .padding(.bottom, 120)
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 新建歌单

struct CreatePlaylistSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @FocusState private var focused: Bool
    var onCreate: (String) -> Void

    var body: some View {
        NavigationView {
            VStack(spacing: 18) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Theme.gradient(for: name.isEmpty ? "new" : name))
                        Image(systemName: "music.note.list")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.white.opacity(0.9))
                    }
                    .frame(width: 56, height: 56)

                    TextField("歌单名称", text: $name)
                        .font(.system(size: 16))
                        .foregroundColor(Theme.primaryText)
                        .accentColor(Theme.accent)
                        .focused($focused)
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: Theme.cornerMedium, style: .continuous)
                        .fill(Theme.card)
                )

                Text("新歌单只存在本机，长按任意歌曲即可加入。")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer()
            }
            .padding(18)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("新建歌单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("创建") {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty { onCreate(trimmed) }
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { focused = true }
    }
}
