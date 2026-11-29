//
//  Services.swift
//  Sonicove
//
//  周边能力：听歌上报、歌词聚合、QQ 收藏、酷狗云盘/历史、更新检查。
//

import Foundation
import SwiftUI

// MARK: - 听歌记录上报（网易云）

enum ScrobbleService {
    /// 播放满 30 秒后上报一次，避免误报。
    static func report(song: Song, playedSeconds: TimeInterval) async {
        guard playedSeconds >= 30,
              song.source == .netease,
              await MainActor.run(body: { AccountStore.shared.scrobbleEnabled && AccountStore.shared.hasNetease })
        else { return }

        let cookie = await MainActor.run { AccountStore.shared.neteaseCookie }
        let timestamp = Int(Date().timeIntervalSince1970 * 1000)
        let log: [[String: Any]] = [[
            "action": "play",
            "json": [
                "id": Int(song.sourceID) ?? 0,
                "type": "song",
                "time": timestamp,
                "source": "list",
                "duration": Int(song.duration * 1000),
                "playedTime": Int(playedSeconds * 1000),
                "download": 0,
                "mainsite": 1
            ]
        ]]
        guard let data = try? JSONSerialization.data(withJSONObject: log),
              let text = String(data: data, encoding: .utf8) else { return }

        let body = HTTP.form(["logs": text])
        _ = try? await HTTP.request(
            "https://music.163.com/api/feedback/weblog",
            method: "POST",
            headers: [
                "Cookie": cookie,
                "Referer": "https://music.163.com/",
                "Content-Type": "application/x-www-form-urlencoded"
            ],
            body: body
        )
    }
}

// MARK: - 歌词聚合

/// 当前平台没歌词时，去其它平台按「歌名 + 歌手」找同款。
enum LyricAggregator {
    static func fallbackLyric(for song: Song) async -> LyricDocument? {
        let registry = await MainActor.run { ProviderRegistry.shared.providers }
        for provider in registry where provider.source != song.source && provider.source != .local {
            guard provider.isEnabled else { continue }
            guard let result = try? await provider.search(keyword: "\(song.title) \(song.artist)", page: 0),
                  let candidate = result.songs.first(where: {
                      $0.title.localizedCaseInsensitiveContains(song.title)
                  }) else { continue }
            if let doc = try? await provider.lyric(for: candidate), let doc, !doc.isEmpty {
                return doc
            }
        }
        return nil
    }
}

// MARK: - QQ 收藏

struct QQFavoriteService {
    static func fetchFavorites() async -> [Song] {
        let cookie = await MainActor.run { AccountStore.shared.qqCookie }
        guard !cookie.isEmpty else { return [] }
        let payload: [String: Any] = [
            "req": [
                "module": "music.mylike.tour",
                "method": "GetMyLikeList",
                "param": ["uin": extractUIN(cookie) ?? "0", "size": 50, "offset": 0, "first": 1]
            ]
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let response = try? await HTTP.request(
                "https://u.y.qq.com/cgi-bin/musicu.fcg",
                method: "POST",
                headers: ["Cookie": cookie, "Referer": "https://y.qq.com/", "Content-Type": "application/json"],
                body: data
              ),
              let json = HTTP.json(response),
              let req = json["req"] as? [String: Any],
              let block = req["data"] as? [String: Any],
              let list = block["list"] as? [[String: Any]] else { return [] }

        return list.compactMap { item -> Song? in
            let mid = (item["mid"] as? String) ?? (item["songmid"] as? String) ?? ""
            guard !mid.isEmpty else { return nil }
            let name = item["name"] as? String ?? item["title"] as? String ?? "未知"
            let singer = (item["singer"] as? [[String: Any]])?.compactMap { $0["name"] as? String }.joined(separator: " / ") ?? ""
            return Song(
                id: "qq-\(mid)",
                title: name,
                artist: singer,
                album: "",
                duration: TimeInterval(item["interval"] as? Int ?? 0),
                artworkURL: nil,
                source: .qq,
                sourceID: mid
            )
        }
    }

    private static func extractUIN(_ cookie: String) -> String? {
        for part in cookie.components(separatedBy: ";") {
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("uin=") {
                return trimmed.replacingOccurrences(of: "uin=", with: "")
                    .replacingOccurrences(of: "o0", with: "")
                    .trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }
}

// MARK: - 酷狗云盘 / 历史 / 会员

enum KugouExtras {
    struct CloudSong: Identifiable {
        let id: String
        let name: String
        let hash: String
    }

    static func cloudDisk() async -> [CloudSong] {
        let token = await MainActor.run { AccountStore.shared.kugouToken }
        guard !token.isEmpty else { return [] }
        guard let data = try? await HTTP.request(
            "http://mcloudservice.kugou.com/v2/get_list?token=\(token)&page=1&pagesize=50&type=0"
        ), let json = HTTP.json(data),
           let list = json["info"] as? [[String: Any]] else { return [] }
        return list.compactMap { item in
            guard let hash = item["hash"] as? String else { return nil }
            return CloudSong(id: hash, name: item["name"] as? String ?? "云盘文件", hash: hash)
        }
    }

    static func history() async -> [Song] {
        let token = await MainActor.run { AccountStore.shared.kugouToken }
        guard !token.isEmpty else { return [] }
        guard let data = try? await HTTP.request(
            "http://mobileservice.kugou.com/api/v3/user/history?token=\(token)&page=1&pagesize=50"
        ), let json = HTTP.json(data),
           let list = json["data"] as? [[String: Any]] else { return [] }
        return list.compactMap { item in
            guard let hash = item["hash"] as? String else { return nil }
            return Song(
                id: "kugou-\(hash)",
                title: item["filename"] as? String ?? item["name"] as? String ?? "未知",
                artist: item["singername"] as? String ?? "酷狗",
                album: "",
                duration: TimeInterval(item["duration"] as? Int ?? 0),
                artworkURL: nil,
                source: .kugou,
                sourceID: hash
            )
        }
    }

    static func vipStatus() async -> String? {
        let token = await MainActor.run { AccountStore.shared.kugouToken }
        guard !token.isEmpty else { return nil }
        guard let data = try? await HTTP.request(
            "http://mobilecdn.kugou.com/api/v3/user/detail?token=\(token)"
        ), let json = HTTP.json(data),
           let block = json["data"] as? [String: Any] else { return nil }
        let vip = block["vip_type"] as? Int ?? 0
        let name = block["nickname"] as? String ?? "已登录"
        return "\(name) · \(vip > 0 ? "VIP" : "普通用户")"
    }
}

// MARK: - 更新检查（iOS 侧替代 Sparkle）

enum UpdateChecker {
    struct Release {
        let version: String
        let notes: String
        let url: URL?
    }

    static func check() async -> Release? {
        guard let data = try? await HTTP.request(
            "https://api.github.com/repos/qiangnanbie/Muya/releases/latest",
            headers: ["Accept": "application/vnd.github+json"]
        ), let json = HTTP.json(data) else { return nil }

        let tag = (json["tag_name"] as? String ?? "").replacingOccurrences(of: "v", with: "")
        let notes = json["body"] as? String ?? ""
        let link = (json["html_url"] as? String).flatMap { URL(string: $0) }
        guard !tag.isEmpty else { return nil }

        let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        guard compare(tag, current) == .orderedDescending else { return nil }
        return Release(version: tag, notes: notes, url: link)
    }

    private static func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        lhs.compare(rhs, options: .numeric)
    }
}
