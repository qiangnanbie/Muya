//
//  PlayerManager.swift
//  Sonicove
//
//  全局播放器：AVPlayer + 队列 + 后台播放 + 上一首/下一首 + 进度回写。
//

import AVFoundation
import MediaPlayer
import SwiftUI

@MainActor
final class PlayerManager: ObservableObject {
    static let shared = PlayerManager()

    // MARK: - 状态

    @Published private(set) var currentSong: Song?
    @Published private(set) var queue: [Song] = []
    @Published private(set) var queueIndex: Int = 0
    @Published private(set) var isPlaying: Bool = false
    @Published private(set) var isLoading: Bool = false
    @Published var isShowingFullPlayer: Bool = false
    @Published var errorMessage: String?

    @Published var progress: Double = 0          // 0...1
    @Published var currentTime: Double = 0       // 秒
    @Published var duration: Double = 0          // 秒

    @Published private(set) var lyrics: LyricDocument?
    @Published private(set) var lyricFormat: LyricFormat = .unknown
    @Published private(set) var isLyricLoading = false

    @Published var isShuffling: Bool = false
    @Published var repeatMode: RepeatMode = .off

    enum RepeatMode {
        case off, all, one
    }

    // MARK: - 播放器

    private let player = AVPlayer()
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var hasScrobbled = false
    private let lastPlayedKey = "sonicove.last.played"

    private init() {
        configureAudioSession()
        installTimeObserver()
        installRemoteCommands()
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.advance(automatic: true) }
        }
    }

    // MARK: - 音频会话

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.allowAirPlay, .allowBluetoothA2DP])
            try session.setActive(true)
        } catch {
            NSLog("Muya audio session error: \(error.localizedDescription)")
        }
    }

    // MARK: - 时间观察

    private func installTimeObserver() {
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self else { return }
            let seconds = CMTimeGetSeconds(time)
            guard seconds.isFinite else { return }
            Task { @MainActor in
                // 音源文件时长才是权威值，元数据时长只做初始占位。
                if let itemDuration = self.player.currentItem?.duration {
                    let secondsTotal = CMTimeGetSeconds(itemDuration)
                    if secondsTotal.isFinite, secondsTotal > 0, abs(secondsTotal - self.duration) > 0.5 {
                        self.duration = secondsTotal
                        self.updateNowPlayingInfo()
                    }
                }
                let total = self.duration
                self.currentTime = seconds
                if !self.hasScrobbled, seconds >= 30, let song = self.currentSong {
                    self.hasScrobbled = true
                    Task { await ScrobbleService.report(song: song, playedSeconds: seconds) }
                    if song.source == .qishui {
                        Task { await QishuiReporter.report(song: song, playedSeconds: seconds) }
                    }
                }
                if total > 0 {
                    self.progress = min(1, max(0, seconds / total))
                }
            }
        }
    }

    // MARK: - 对外操作

    func play(song: Song, in list: [Song]? = nil) {
        var newQueue = list ?? []
        if newQueue.isEmpty {
            newQueue = [song]
        }
        if let index = newQueue.firstIndex(where: { $0.id == song.id }) {
            queue = newQueue
            queueIndex = index
        } else {
            newQueue.insert(song, at: 0)
            queue = newQueue
            queueIndex = 0
        }
        startPlayback(for: song)
    }

    func play(playlist: Playlist, startAt index: Int = 0) {
        guard !playlist.songs.isEmpty, playlist.songs.indices.contains(index) else { return }
        queue = playlist.songs
        queueIndex = index
        startPlayback(for: playlist.songs[index])
    }

    private func startPlayback(for song: Song) {
        guard let provider = ProviderRegistry.shared.provider(for: song.source) else {
            errorMessage = "找不到对应平台"
            return
        }
        currentSong = song
        isLoading = true
        duration = song.duration
        currentTime = 0
        progress = 0
        UserDefaults.standard.set(song.id, forKey: lastPlayedKey)
        updateNowPlayingInfo()

        lyrics = nil
        lyricFormat = .unknown
        hasScrobbled = false
        loadLyric(for: song)

        let expectedID = song.id
        Task {
            do {
                let url = try await provider.resolveStreamURL(for: song)
                await MainActor.run { [weak self] in
                    guard let self, self.currentSong?.id == expectedID else { return }
                    self.attach(url: url)
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.isLoading = false
                    self.isPlaying = false
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func loadLyric(for song: Song) {
        guard let provider = ProviderRegistry.shared.provider(for: song.source) else { return }
        isLyricLoading = true
        let expectedID = song.id
        Task {
            var document = try? await provider.lyric(for: song)
            if document == nil || (document?.isEmpty ?? true) {
                document = await LyricAggregator.fallbackLyric(for: song)
            }
            await MainActor.run { [weak self] in
                guard let self, self.currentSong?.id == expectedID else { return }
                self.lyrics = document
                self.lyricFormat = Self.detectFormat(document)
                self.isLyricLoading = false
            }
        }
    }

    private static func detectFormat(_ document: LyricDocument?) -> LyricFormat {
        guard let document, !document.lines.isEmpty else { return .unknown }
        if document.lines.contains(where: { !$0.words.isEmpty }) { return .enhancedLRC }
        return .lrc
    }

    private func attach(url: URL) {
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        player.play()
        isPlaying = true
        isLoading = false
    }

    func togglePlayPause() {
        guard currentSong != nil else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            if player.currentItem == nil, let song = currentSong {
                startPlayback(for: song)
            } else {
                player.play()
                isPlaying = true
            }
        }
        updateNowPlayingInfo()
    }

    func next() {
        advance(automatic: false)
    }

    func previous() {
        // 播放超过 3 秒时按「回到开头」，符合 Apple Music 行为
        if currentTime > 3 {
            seek(to: 0)
            return
        }
        guard !queue.isEmpty else { return }
        queueIndex = (queueIndex - 1 + queue.count) % queue.count
        startPlayback(for: queue[queueIndex])
    }

    private func advance(automatic: Bool) {
        guard !queue.isEmpty else { return }
        if repeatMode == .one && automatic {
            seek(to: 0)
            player.play()
            isPlaying = true
            return
        }
        if isShuffling {
            let candidates = queue.indices.filter { $0 != queueIndex }
            queueIndex = candidates.randomElement() ?? queueIndex
        } else {
            let nextIndex = queueIndex + 1
            if nextIndex >= queue.count {
                if repeatMode == .all {
                    queueIndex = 0
                } else {
                    player.pause()
                    isPlaying = false
                    player.seek(to: .zero)
                    return
                }
            } else {
                queueIndex = nextIndex
            }
        }
        startPlayback(for: queue[queueIndex])
    }

    func seek(to seconds: Double) {
        let clamped = max(0, min(seconds, duration > 0 ? duration : seconds))
        player.seek(to: CMTime(seconds: clamped, preferredTimescale: 600))
        currentTime = clamped
        progress = duration > 0 ? clamped / duration : 0
    }

    func seek(toProgress value: Double) {
        guard duration > 0 else { return }
        seek(to: duration * min(1, max(0, value)))
    }

    func toggleShuffle() {
        isShuffling.toggle()
    }

    func cycleRepeat() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
    }

    func playNext(_ song: Song) {
        if queue.isEmpty {
            play(song: song)
            return
        }
        let insertAt = min(queue.count, queueIndex + 1)
        queue.insert(song, at: insertAt)
    }

    func restoreLastPlayed() {
        guard currentSong == nil,
              let lastID = UserDefaults.standard.string(forKey: lastPlayedKey) else { return }
        let all = MusicSource.allCases.flatMap { DemoCatalog.songs(for: $0) }
        guard let song = all.first(where: { $0.id == lastID }) else { return }
        // 只恢复「上次播放」展示状态，不自动出声
        currentSong = song
        duration = song.duration
        updateNowPlayingInfo()
    }

    // MARK: - 锁屏 / 控制中心

    private func updateNowPlayingInfo() {
        guard let song = currentSong else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artist,
            MPMediaItemPropertyAlbumTitle: song.album,
            MPMediaItemPropertyPlaybackDuration: duration > 0 ? duration : song.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1 : 0
        ]
        info[MPNowPlayingInfoPropertyMediaType] = MPNowPlayingInfoMediaType.audio.rawValue
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func installRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if !self.isPlaying { self.togglePlayPause() }
            }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.isPlaying { self.togglePlayPause() }
            }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            Task { @MainActor in self?.seek(to: event.positionTime) }
            return .success
        }
    }
}