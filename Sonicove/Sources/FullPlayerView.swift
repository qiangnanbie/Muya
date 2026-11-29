//
//  FullPlayerView.swift
//  Sonicove
//
//  全屏播放页：大封面 + 进度条 + 控制按钮 + 音量 + 更多操作（Apple Music 布局）。
//

import SwiftUI

struct FullPlayerView: View {
    @EnvironmentObject private var player: PlayerManager
    @EnvironmentObject private var library: LibraryStore

    @State private var isDragging = false
    @State private var dragValue: Double = 0
    @State private var showsQueue = false
    @State private var showsLyrics = false

    var body: some View {
        ZStack {
            background
            if let song = player.currentSong {
                content(for: song)
            }
        }
        .ignoresSafeArea()
        .sheet(isPresented: $showsQueue) {
            QueueView()
                .environmentObject(player)
        }
        .alert("播放失败", isPresented: Binding(
            get: { player.errorMessage != nil },
            set: { if !$0 { player.errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { player.errorMessage = nil }
        } message: {
            Text(player.errorMessage ?? "")
        }
    }

    // MARK: - 背景

    private var background: some View {
        ZStack {
            Theme.background
            if let song = player.currentSong {
                Theme.gradient(for: song.id)
                    .opacity(0.55)
                    .blur(radius: 90)
            }
            LinearGradient(
                gradient: Gradient(colors: [Color.black.opacity(0.15), Color.black.opacity(0.85)]),
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    // MARK: - 主体

    private func content(for song: Song) -> some View {
        VStack(spacing: 0) {
            grabber
            header(for: song)

            Spacer(minLength: 8)

            ZStack {
                if showsLyrics {
                    LyricPlayerView()
                        .transition(.opacity)
                } else {
                    ArtworkView(url: song.artworkURL, seed: song.id, corner: 10, showsShadow: true)
                        .aspectRatio(1, contentMode: .fit)
                        .frame(maxWidth: 340)
                        .scaleEffect(player.isPlaying ? 1 : 0.94)
                        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: player.isPlaying)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, showsLyrics ? 0 : 26)

            Spacer(minLength: 8)

            titleBlock(for: song)
                .padding(.horizontal, 28)
                .padding(.top, 14)

            progressBar
                .padding(.horizontal, 28)
                .padding(.top, 14)

            controls
                .padding(.horizontal, 34)
                .padding(.top, 10)

            bottomBar
                .padding(.horizontal, 30)
                .padding(.top, 14)
                .padding(.bottom, 26)
        }
        .padding(.top, 8)
    }

    private var grabber: some View {
        Capsule()
            .fill(Color.white.opacity(0.22))
            .frame(width: 40, height: 5)
            .padding(.top, 8)
            .onTapGesture { player.isShowingFullPlayer = false }
    }

    private func header(for song: Song) -> some View {
        HStack {
            Button {
                player.isShowingFullPlayer = false
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Theme.primaryText)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.white.opacity(0.10)))
            }
            Spacer()
            VStack(spacing: 1) {
                Text("正在播放")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Theme.secondaryText)
                    .textCase(.uppercase)
                Text("来自 \(song.source.displayName)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Theme.primaryText)
            }
            Spacer()
            LyricToggleButton(showsLyrics: $showsLyrics)
            Button {
                showsQueue = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Theme.primaryText)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.white.opacity(0.10)))
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
    }

    private func titleBlock(for song: Song) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(song.title)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundColor(Theme.primaryText)
                    .lineLimit(1)
                Text(song.artist)
                    .font(.system(size: 17))
                    .foregroundColor(Theme.accent)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Button {
                library.toggleLike(song)
            } label: {
                Image(systemName: library.isLiked(song) ? "heart.fill" : "heart")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundColor(library.isLiked(song) ? Theme.accent : Theme.secondaryText)
                    .frame(width: 36, height: 36)
            }
            Button {} label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundColor(Theme.secondaryText)
                    .frame(width: 36, height: 36)
            }
        }
    }

    // MARK: - 进度条

    private var progressBar: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let value = isDragging ? dragValue : player.progress
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.18))
                        .frame(height: isDragging ? 8 : 5)
                    Capsule()
                        .fill(Color.white.opacity(0.85))
                        .frame(width: max(0, geo.size.width * value), height: isDragging ? 8 : 5)
                }
                .frame(height: 20, alignment: .center)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            isDragging = true
                            dragValue = min(1, max(0, gesture.location.x / geo.size.width))
                        }
                        .onEnded { _ in
                            player.seek(toProgress: dragValue)
                            isDragging = false
                        }
                )
                .animation(.easeOut(duration: 0.15), value: isDragging)
            }
            .frame(height: 20)

            HStack {
                Text(timeText(isDragging ? player.duration * dragValue : player.currentTime))
                Spacer()
                Text("-" + timeText(max(0, player.duration - (isDragging ? player.duration * dragValue : player.currentTime))))
            }
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundColor(Theme.tertiaryText)
        }
    }

    private func timeText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    // MARK: - 控制

    private var controls: some View {
        HStack(spacing: 0) {
            Button {
                player.previous()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundColor(Theme.primaryText)
                    .frame(maxWidth: .infinity)
            }

            Button {
                player.togglePlayPause()
            } label: {
                ZStack {
                    if player.isLoading {
                        ProgressView().tint(.white)
                            .frame(width: 62, height: 62)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundColor(.black.opacity(0.85))
                            .frame(width: 62, height: 62)
                            .background(Circle().fill(Color.white))
                    }
                }
            }
            .frame(maxWidth: .infinity)

            Button {
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundColor(Theme.primaryText)
                    .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(PlainButtonStyle())
    }

    // MARK: - 底部

    private var bottomBar: some View {
        HStack(spacing: 26) {
            Button {
                player.toggleShuffle()
            } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(player.isShuffling ? Theme.accent : Theme.secondaryText)
            }

            HStack(spacing: 6) {
                Image(systemName: "speaker.fill")
                    .font(.system(size: 11))
                Capsule()
                    .fill(Color.white.opacity(0.25))
                    .frame(height: 4)
                Image(systemName: "speaker.wave.3.fill")
                    .font(.system(size: 11))
            }
            .foregroundColor(Theme.tertiaryText)

            Button {
                player.cycleRepeat()
            } label: {
                Image(systemName: repeatIconName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(player.repeatMode == .off ? Theme.secondaryText : Theme.accent)
            }
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var repeatIconName: String {
        switch player.repeatMode {
        case .off, .all: return "repeat"
        case .one: return "repeat.1"
        }
    }
}

// MARK: - 播放队列

struct QueueView: View {
    @EnvironmentObject private var player: PlayerManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                ForEach(player.queue.indices, id: \.self) { index in
                    let song = player.queue[index]
                    HStack(spacing: 12) {
                        if index == player.queueIndex {
                            Image(systemName: "waveform")
                                .foregroundColor(Theme.accent)
                                .font(.system(size: 13, weight: .bold))
                                .frame(width: 16)
                        } else {
                            Text("\(index + 1)")
                                .font(.system(size: 13, design: .rounded))
                                .foregroundColor(Theme.tertiaryText)
                                .frame(width: 16)
                        }
                        ArtworkView(url: song.artworkURL, seed: song.id, corner: 4)
                            .frame(width: 40, height: 40)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(song.title)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(index == player.queueIndex ? Theme.accent : Theme.primaryText)
                                .lineLimit(1)
                            Text(song.artist)
                                .font(.system(size: 12))
                                .foregroundColor(Theme.secondaryText)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(song.durationText)
                            .font(.system(size: 11, design: .rounded))
                            .foregroundColor(Theme.tertiaryText)
                    }
                    .listRowBackground(Theme.card)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        player.play(song: song, in: player.queue)
                    }
                }
            }
            .listStyle(PlainListStyle())
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("播放队列")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}