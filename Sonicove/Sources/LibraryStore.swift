//
//  LibraryStore.swift
//  Sonicove
//
//  资料库：收藏歌曲 / 自建歌单 / 最近播放，持久化到 UserDefaults。
//

import Foundation
import Combine

@MainActor
final class LibraryStore: ObservableObject {
    static let shared = LibraryStore()

    @Published private(set) var likedSongs: [Song] = []
    @Published private(set) var playlists: [Playlist] = []
    @Published private(set) var recentlyPlayed: [Song] = []

    private let likedKey = "muya.liked.songs"
    private let playlistsKey = "muya.playlists"
    private let recentKey = "muya.recent.songs"
    private let maxRecent = 50

    private init() {
        likedSongs = Self.load([Song].self, key: likedKey) ?? []
        playlists = Self.load([Playlist].self, key: playlistsKey) ?? []
        recentlyPlayed = Self.load([Song].self, key: recentKey) ?? []
    }

    // MARK: - 收藏

    func isLiked(_ song: Song) -> Bool {
        likedSongs.contains { $0.id == song.id }
    }

    func toggleLike(_ song: Song) {
        if let index = likedSongs.firstIndex(where: { $0.id == song.id }) {
            likedSongs.remove(at: index)
        } else {
            likedSongs.insert(song, at: 0)
        }
        save(likedSongs, key: likedKey)
    }

    // MARK: - 最近播放

    func markPlayed(_ song: Song) {
        recentlyPlayed.removeAll { $0.id == song.id }
        recentlyPlayed.insert(song, at: 0)
        if recentlyPlayed.count > maxRecent {
            recentlyPlayed = Array(recentlyPlayed.prefix(maxRecent))
        }
        save(recentlyPlayed, key: recentKey)
    }

    // MARK: - 歌单

    @discardableResult
    func createPlaylist(title: String, song: Song? = nil) -> Playlist {
        let playlist = Playlist(
            id: UUID().uuidString,
            title: title,
            subtitle: "我的歌单",
            artworkURL: song?.artworkURL,
            source: song?.source ?? .netease,
            songs: song.map { [$0] } ?? [],
            tintHex: nil
        )
        playlists.insert(playlist, at: 0)
        save(playlists, key: playlistsKey)
        return playlist
    }

    func add(_ song: Song, to playlistID: String) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        guard !playlists[index].songs.contains(where: { $0.id == song.id }) else { return }
        playlists[index].songs.append(song)
        save(playlists, key: playlistsKey)
    }

    func removeSong(_ songID: String, from playlistID: String) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        playlists[index].songs.removeAll { $0.id == songID }
        save(playlists, key: playlistsKey)
    }

    func deletePlaylist(_ playlistID: String) {
        playlists.removeAll { $0.id == playlistID }
        save(playlists, key: playlistsKey)
    }

    func rename(_ playlistID: String, to title: String) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        playlists[index].title = title
        save(playlists, key: playlistsKey)
    }

    func playlist(_ id: String) -> Playlist? {
        playlists.first { $0.id == id }
    }

    // MARK: - 持久化

    private func save<T: Encodable>(_ value: T, key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}

// MARK: - 本地文件扫描

enum LocalLibrary {
    /// 扫描 App 文档目录下的音频文件（用户可通过「文件」App 拖进来）。
    static func scan() -> [Song] {
        let fm = FileManager.default
        guard let doc = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return [] }
        let audioExtensions: Set<String> = ["mp3", "m4a", "flac", "wav", "aac", "aiff", "caf", "ogg"]
        let files = (try? fm.contentsOfDirectory(at: doc, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { audioExtensions.contains($0.pathExtension.lowercased()) }
            .map { url in
                let name = url.deletingPathExtension().lastPathComponent
                let parts = name.components(separatedBy: " - ")
                let artist = parts.count > 1 ? parts[0] : "未知艺人"
                let title = parts.count > 1 ? parts[1] : name
                return Song(
                    id: "local-\(name)",
                    title: title,
                    artist: artist,
                    album: "本地音乐",
                    duration: 0,
                    artworkURL: nil,
                    source: .local,
                    sourceID: name,
                    localPath: url.path
                )
            }
            .sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    }
}