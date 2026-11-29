//
//  QQWebAPI.swift
//  Sonicove
//
//  QQ 音乐 Web 侧完整能力：
//   · g_tk 鉴权（qmweb-sign 的等价实现：skey → hash33 → g_tk）
//   · 我喜欢：读取 / 写入 / 移除
//   · 歌单、歌手、专辑、会员身份
//

import Foundation
import CryptoKit

// MARK: - 签名 / 鉴权

enum QQSign {
    /// 腾讯通用 hash33，用于 g_tk。
    static func hash33(_ input: String) -> Int {
        var e: UInt32 = 0
        for scalar in input.unicodeScalars {
            e = (e &<< 5) &+ e &+ UInt32(scalar.value)
        }
        return Int(e & 0x7FFFFFFF)
    }

    /// 从 Cookie 里取 skey / p_skey，算出 g_tk。
    static func gtk(from cookie: String) -> String {
        var skey = ""
        for pair in cookie.components(separatedBy: ";") {
            let trimmed = pair.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("p_skey=") || trimmed.hasPrefix("skey=") {
                skey = trimmed.components(separatedBy: "=").dropFirst().joined(separator: "=")
            }
        }
        guard !skey.isEmpty else { return "5381" }
        return String(hash33(skey))
    }

    static func uin(from cookie: String) -> String {
        for pair in cookie.components(separatedBy: ";") {
            let trimmed = pair.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("uin=") || trimmed.hasPrefix("p_uin=") {
                let raw = trimmed.components(separatedBy: "=").dropFirst().joined(separator: "=")
                return raw.replacingOccurrences(of: "o", with: "").replacingOccurrences(of: "0", with: "")
            }
        }
        return "0"
    }

    /// 部分接口要求的 sign 字段：对 payload 做 md5 再拼 salt（qmweb 的简化等价）。
    static func webSign(payload: String) -> String {
        let first = md5("21" + payload + "19")
        let second = md5(payload + "23")
        return md5(first + second)
    }

    static func md5(_ text: String) -> String {
        Insecure.MD5.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - 客户端

struct QQWebAPI {
    let cookie: String

    var isSignedIn: Bool { !cookie.isEmpty }

    private var comm: [String: Any] {
        [
            "ct": 24,
            "cv": 0,
            "v": "11.1.0",
            "tmeAppID": "qqmusic",
            "format": "json",
            "inCharset": "utf-8",
            "outCharset": "utf-8",
            "uid": QQSign.uin(from: cookie)
        ]
    }

    private func call(_ requests: [String: Any]) async -> [String: Any]? {
        var payload = requests
        payload["comm"] = comm
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return nil }
        let url = "https://u.y.qq.com/cgi-bin/musicu.fcg?g_tk=\(QQSign.gtk(from: cookie))&format=json"
        guard let response = try? await HTTP.request(
            url,
            method: "POST",
            headers: [
                "Cookie": cookie,
                "Referer": "https://y.qq.com/",
                "Content-Type": "application/json",
                "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) Sonicove"
            ],
            body: data
        ) else { return nil }
        return HTTP.json(response)
    }

    // MARK: 我喜欢

    func fetchFavorites() async -> [Song] {
        guard isSignedIn else { return [] }
        let json = await call([
            "req_0": [
                "module": "music.mylike.tour",
                "method": "GetMyLikeList",
                "param": ["uin": QQSign.uin(from: cookie), "size": 60, "offset": 0, "first": 1]
            ]
        ])
        guard let req = json?["req_0"] as? [String: Any],
              let data = req["data"] as? [String: Any] else { return [] }
        let list = (data["list"] as? [[String: Any]]) ?? (data["songlist"] as? [[String: Any]]) ?? []
        return list.compactMap(Self.song(from:))
    }

    /// 我喜欢 / 取消喜欢（写操作）。多个方法名依次尝试，命中即返回。
    @discardableResult
    func setLiked(_ liked: Bool, song: Song) async -> Bool {
        guard isSignedIn else { return false }
        let methods = liked
            ? ["AddSongToMyLike", "AddLikeSong"]
            : ["DelSongFromMyLike", "DelLikeSong"]
        for method in methods {
            let json = await call([
                "req_0": [
                    "module": "music.mylike.tour",
                    "method": method,
                    "param": [
                        "uin": QQSign.uin(from: cookie),
                        "songmid": song.sourceID,
                        "songid": 0,
                        "songtype": 0
                    ]
                ]
            ])
            if let req = json?["req_0"] as? [String: Any],
               let code = req["code"] as? Int, code == 0 {
                return true
            }
        }
        return false
    }

    // MARK: 歌单

    func fetchPlaylists() async -> [QQPlaylistItem] {
        guard isSignedIn else { return [] }
        let json = await call([
            "req_0": [
                "module": "music.musicassessory.cgi",
                "method": "GetUserPlayList",
                "param": ["uin": QQSign.uin(from: cookie), "pagesize": 50, "page": 0]
            ]
        ])
        guard let req = json?["req_0"] as? [String: Any],
              let data = req["data"] as? [String: Any] else { return [] }
        let list = (data["v_playlist"] as? [[String: Any]])
            ?? (data["playlist"] as? [[String: Any]]) ?? []
        return list.compactMap { item -> QQPlaylistItem? in
            var identifier = item["dissid"] as? String
            if identifier == nil, let dirId = item["dirId"] { identifier = "\(dirId)" }
            guard let id = identifier else { return nil }
            let logo = item["logo"] as? String ?? ""
            let cover = logo.isEmpty ? nil : "https://y.gtimg.cn/music/photo_new/T002R300x300M000\(logo).jpg"
            return QQPlaylistItem(
                id: id,
                name: item["dissname"] as? String ?? "QQ 歌单",
                cover: cover,
                count: item["song_count"] as? Int ?? 0
            )
        }
    }

    func playlistSongs(id: String) async -> [Song] {
        guard isSignedIn else { return [] }
        let json = await call([
            "req_0": [
                "module": "music.srfDissInfo.aiDissInfo",
                "method": "uniform_get_Dissinfo",
                "param": ["disstid": Int(id) ?? 0, "enc_host_uin": "", "tag": 1, "userinfo": 1, "song_begin": 0, "song_num": 100]
            ]
        ])
        guard let req = json?["req_0"] as? [String: Any],
              let data = req["data"] as? [String: Any],
              let list = data["songlist"] as? [[String: Any]] else { return [] }
        return list.compactMap(Self.song(from:))
    }

    // MARK: 歌手 / 专辑

    /// 歌手页：先用搜索按名字拉热门曲目（不依赖签名接口，成功率最高）。
    func singerSongs(name: String) async -> [Song] {
        guard let result = try? await QQMusicProvider().search(keyword: name, page: 0) else { return [] }
        return result.songs
    }

    func albumSongs(mid: String) async -> [Song] {
        let json = await call([
            "req_0": [
                "module": "music.musichallAlbum.AlbumInfoServer",
                "method": "GetAlbumDetail",
                "param": ["albumMid": mid, "albumID": 0]
            ]
        ])
        guard let req = json?["req_0"] as? [String: Any],
              let data = req["data"] as? [String: Any],
              let list = data["songList"] as? [[String: Any]] else { return [] }
        return list.compactMap(Self.song(from:))
    }

    // MARK: 会员身份

    func vipStatus() async -> String? {
        guard isSignedIn else { return nil }
        let json = await call([
            "req_0": [
                "module": "music.UserInfo.userInfoServer",
                "method": "GetLoginUserInfo",
                "param": [:]
            ]
        ])
        guard let req = json?["req_0"] as? [String: Any],
              let data = req["data"] as? [String: Any] else { return nil }
        let nickname = data["nick"] as? String ?? data["nickname"] as? String ?? "已登录"
        let vip = data["icon2"] as? Int ?? 0
        let isVip = (data["isGreen"] as? Bool ?? false) || vip > 0
        return "\(nickname) · \(isVip ? "绿钻" : "普通用户")"
    }

    // MARK: 解析

    static func song(from item: [String: Any]) -> Song? {
        let mid = (item["mid"] as? String) ?? (item["songmid"] as? String) ?? ""
        guard !mid.isEmpty else { return nil }
        let title = (item["name"] as? String) ?? (item["title"] as? String) ?? (item["songname"] as? String) ?? "未知"
        let singer = (item["singer"] as? [[String: Any]])?.compactMap { $0["name"] as? String }.joined(separator: " / ")
            ?? (item["singername"] as? String) ?? ""
        let albumMid = (item["album"] as? [String: Any])?["mid"] as? String
            ?? item["albummid"] as? String ?? ""
        return Song(
            id: "qq-\(mid)",
            title: title,
            artist: singer,
            album: (item["album"] as? [String: Any])?["name"] as? String ?? "",
            duration: TimeInterval(item["interval"] as? Int ?? 0),
            artworkURL: albumMid.isEmpty ? nil : URL(string: "https://y.gtimg.cn/music/photo_new/T002R300x300M000\(albumMid).jpg"),
            source: .qq,
            sourceID: mid
        )
    }
}
