//
//  LibraryExtras.swift
//  Sonicove
//
//  酷狗歌单、汽水播放上报、音频重封装（MP4/M4A 容器重排）。
//

import Foundation
import AVFoundation

// MARK: - 酷狗歌单

struct KugouPlaylist: Identifiable {
    let id: String
    let name: String
    let cover: String?
    let count: Int
}

@MainActor
final class KugouLibraryService: ObservableObject {
    static let shared = KugouLibraryService()

    @Published private(set) var playlists: [KugouPlaylist] = []
    @Published private(set) var cloudSongs: [KugouExtras.CloudSong] = []
    @Published private(set) var history: [Song] = []
    @Published private(set) var vipLabel: String?
    @Published private(set) var isLoading = false

    func refresh() async {
        isLoading = true
        let token = AccountStore.shared.kugouToken
        async let listTask = Self.fetchPlaylists(token: token)
        async let cloudTask = KugouExtras.cloudDisk()
        async let historyTask = KugouExtras.history()
        async let vipTask = KugouExtras.vipStatus()
        let (list, cloud, his, vip) = await (listTask, cloudTask, historyTask, vipTask)
        playlists = list
        cloudSongs = cloud
        history = his
        vipLabel = vip
        isLoading = false
    }

    static func fetchPlaylists(token: String) async -> [KugouPlaylist] {
        guard !token.isEmpty else { return [] }
        let endpoints = [
            "http://mobilecdn.kugou.com/api/v3/get_user_playlist?token=\(token)&page=1&pagesize=50",
            "http://mobileservice.kugou.com/api/v3/get_playlist?token=\(token)&page=1&pagesize=50"
        ]
        for endpoint in endpoints {
            guard let data = try? await HTTP.request(endpoint),
                  let json = HTTP.json(data) else { continue }
            let block = (json["data"] as? [String: Any]) ?? json
            let list = (block["info"] as? [[String: Any]])
                ?? (block["list"] as? [[String: Any]])
                ?? (block["playlist"] as? [[String: Any]])
                ?? []
            if list.isEmpty { continue }
            return list.compactMap { item -> KugouPlaylist? in
                let id = (item["specialid"] as? String)
                    ?? item["specialid"].map { "\($0)" }
                    ?? (item["listid"] as? String)
                guard let identifier = id else { return nil }
                let cover = (item["imgurl"] as? String) ?? (item["img"] as? String)
                return KugouPlaylist(
                    id: identifier,
                    name: item["specialname"] as? String ?? item["name"] as? String ?? "酷狗歌单",
                    cover: cover,
                    count: item["songcount"] as? Int ?? 0
                )
            }
        }
        return []
    }

    static func songs(in playlistID: String, token: String) async -> [Song] {
        let url = "http://mobilecdn.kugou.com/api/v3/special/song?specialid=\(playlistID)&page=1&pagesize=100&token=\(token)"
        guard let data = try? await HTTP.request(url),
              let json = HTTP.json(data),
              let block = json["data"] as? [String: Any],
              let list = block["info"] as? [[String: Any]] else { return [] }
        return list.compactMap { item in
            guard let hash = item["hash"] as? String else { return nil }
            return Song(
                id: "kugou-\(hash)",
                title: item["filename"] as? String ?? item["songname"] as? String ?? "未知",
                artist: item["singername"] as? String ?? "酷狗",
                album: item["album_name"] as? String ?? "",
                duration: TimeInterval(item["duration"] as? Int ?? 0),
                artworkURL: nil,
                source: .kugou,
                sourceID: hash
            )
        }
    }
}

// MARK: - 汽水播放上报

enum QishuiReporter {
    /// 汽水播放行为上报（对齐 qishui-reverse-report 的字段口径）。
    static func report(song: Song, playedSeconds: TimeInterval) async {
        guard playedSeconds >= 15 else { return }
        let token = await MainActor.run { AccountStore.shared.qishuiToken }
        let body: [String: Any] = [
            "track_id": song.sourceID,
            "play_duration": Int(playedSeconds * 1000),
            "total_duration": Int(song.duration * 1000),
            "event": "play_finish",
            "timestamp": Int(Date().timeIntervalSince1970 * 1000),
            "client": "sonicove"
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        var headers = ["Content-Type": "application/json", "Referer": "https://qishui.douyin.com/"]
        if !token.isEmpty { headers["Cookie"] = "token=\(token)" }
        _ = try? await HTTP.request(
            "https://api.qishui.com/luna/h5/report",
            method: "POST",
            headers: headers,
            body: data
        )
    }
}

// MARK: - 音频容器重排（MP4/M4A）

/// 参考 FFmpeg 的「流复制重排」思路：不解码音频，只换容器。
/// iOS 侧用 AVAssetExportSession 的 passthrough 预设完成同样的工作。
enum MediaRemux {
    static func canRemux(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return ["m4a", "mp4", "aac", "mp3", "flac", "wav", "caf", "aiff"].contains(ext)
    }

    /// 把任意支持格式重封装成 m4a，输出到 Documents/Sonicove。
    static func remuxToM4A(source: URL, suggestedName: String) async -> URL? {
        let asset = AVURLAsset(url: source)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            return nil
        }
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sonicove", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safeName = suggestedName.replacingOccurrences(of: "/", with: "-")
        let output = dir.appendingPathComponent("\(safeName).m4a")
        try? FileManager.default.removeItem(at: output)
        session.outputURL = output
        session.outputFileType = .m4a
        session.shouldOptimizeForNetworkUse = true
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously {
                continuation.resume()
            }
        }
        return FileManager.default.fileExists(atPath: output.path) ? output : nil
    }

    /// 下载 + 重排：给「离线保存」用。
    static func download(song: Song, remote: URL) async -> URL? {
        guard canRemux(remote) else { return nil }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("\(song.id).\(remote.pathExtension)")
        guard let (location, _) = try? await URLSession.shared.download(from: remote) else { return nil }
        try? FileManager.default.removeItem(at: temp)
        try? FileManager.default.moveItem(at: location, to: temp)
        return await remuxToM4A(source: temp, suggestedName: "\(song.artist) - \(song.title)")
    }
}
