//
//  PlaylistDetailView.swift
//  Sonicove
//
//  歌单 / 专辑详情：顶部大封面（随滚动缩小成导航标题）+ 曲目列表。
//

import SwiftUI

struct PlaylistDetailView: View {
    @EnvironmentObject private var player: PlayerManager
    @EnvironmentObject private var library: LibraryStore

    let playlist: Playlist

    /// 用 library 里的最新版本（自建歌单会被增删改）
    private var current: Playlist {
        library.playlist(playlist.id) ?? playlist
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                GeometryReader { geo -> AnyView in
                    let minY = geo.frame(in: .global).minY
                    let scale = minY > 0 ? 1 + minY / 320 : 1
                    let offset = minY > 0 ? -minY : 0
                    return AnyView(
                        ZStack {
                            if current.artworkURL == nil {
                                current.gradient
                            }
                            ArtworkView(url: current.artworkURL, seed: current.id, corner: 0)
                                .opacity(current.artworkURL == nil ? 0 : 1)
                            LinearGradient(
                                gradient: Gradient(colors: [.clear, Theme.background]),
                                startPoint: .center,
                                endPoint: .bottom
                            )
                        }
                        .frame(width: geo.size.width, height: 320 + offset)
                        .scaleEffect(scale, anchor: .bottom)
                        .clipped()
                    )
                }
                .frame(height: 320)

                VStack(alignment: .leading, spacing: 14) {
                    Text(current.title)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(Theme.primaryText)
                        .lineLimit(2)

                    HStack(spacing: 6) {
                        SourceBadge(source: current.source)
                        Text(current.subtitle)
                            .font(.system(size: 12))
                            .foregroundColor(Theme.secondaryText)
                            .lineLimit(1)
                    }

                    HStack(spacing: 14) {
                        Button {
                            if let first = current.songs.first {
                                library.markPlayed(first)
                                player.play(song: first, in: current.songs)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "play.fill")
                                Text("播放")
                                    .font(.system(size: 15, weight: .semibold))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(Theme.accent))
                        }
                        .buttonStyle(PlainButtonStyle())

                        Button {
                            if let random = current.songs.randomElement() {
                                player.play(song: random, in: current.songs)
                            }
                        } label: {
                            Image(systemName: "shuffle")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(Theme.primaryText)
                                .frame(width: 36, height: 36)
                                .background(Circle().fill(Theme.cardElevated))
                        }
                        .buttonStyle(PlainButtonStyle())

                        Spacer()

                        Text("\(current.songs.count) 首 · \(totalDurationText)")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.tertiaryText)
                    }

                    Divider().overlay(Theme.hairline)

                    VStack(spacing: 0) {
                        ForEach(current.songs.indices, id: \.self) { index in
                            let song = current.songs[index]
                            SongRow(song: song, index: index + 1, showsArtwork: true, context: current.songs)
                                .contextMenu {
                                    Button(role: .destructive) {
                                        library.removeSong(song.id, from: current.id)
                                    } label: {
                                        Label("从歌单移除", systemImage: "minus.circle")
                                    }
                                }
                            if index != current.songs.count - 1 {
                                Divider().overlay(Theme.hairline)
                            }
                        }

                        if current.songs.isEmpty {
                            Text("歌单是空的，长按任意歌曲即可加入")
                                .font(.system(size: 13))
                                .foregroundColor(Theme.tertiaryText)
                                .padding(.vertical, 30)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, -24)
                .padding(.bottom, 130)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarHidden(false)
    }

    private var totalDurationText: String {
        let total = Int(current.songs.reduce(0) { $0 + $1.duration })
        let minutes = total / 60
        if minutes >= 60 {
            return "\(minutes / 60) 小时 \(minutes % 60) 分钟"
        }
        return "\(minutes) 分钟"
    }
}