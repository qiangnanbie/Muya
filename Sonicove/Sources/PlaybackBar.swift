//
//  PlaybackBar.swift
//  Sonicove
//
//  底部常驻迷你播放条：封面 + 标题 + 播放/下一首 + 进度细线。
//

import SwiftUI

struct PlaybackBar: View {
    @EnvironmentObject private var player: PlayerManager

    var body: some View {
        if let song = player.currentSong {
            VStack(spacing: 0) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(Color.white.opacity(0.08))
                        Rectangle()
                            .fill(Theme.accent)
                            .frame(width: max(0, geo.size.width * player.progress))
                    }
                }
                .frame(height: 2)

                HStack(spacing: 12) {
                    ArtworkView(url: song.artworkURL, seed: song.id, corner: 4)
                        .frame(width: 40, height: 40)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(song.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.primaryText)
                            .lineLimit(1)
                        Text(song.artist)
                            .font(.system(size: 11))
                            .foregroundColor(Theme.secondaryText)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Button {
                        player.togglePlayPause()
                    } label: {
                        if player.isLoading {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .tint(Theme.secondaryText)
                                .frame(width: 30, height: 30)
                        } else {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(Theme.primaryText)
                                .frame(width: 30, height: 30)
                        }
                    }
                    .buttonStyle(PlainButtonStyle())

                    Button {
                        player.next()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(Theme.primaryText)
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
            }
            .background(
                Theme.card
                    .overlay(
                        Rectangle()
                            .fill(Theme.hairline)
                            .frame(height: 0.5),
                        alignment: .top
                    )
            )
            .gesture(
                TapGesture().onEnded {
                    player.isShowingFullPlayer = true
                }
            )
        }
    }
}