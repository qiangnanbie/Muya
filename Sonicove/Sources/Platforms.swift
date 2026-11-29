//
//  Platforms.swift
//  Sonicove
//
//  真实平台接入层。
//     · 网易云  搜索 / 歌词（含 YRC 逐字）/ 播放地址
//     · QQ音乐  搜索 / 歌词（QRC 逐字）
//     · 酷狗    搜索 / 歌词（KRC 逐字）
//  所有请求失败时自动回落到演示曲库，保证界面永远有内容。
//

import Foundation

// MARK: - HTTP

enum HTTP {
    static func request(
        _ urlString: String,
        method: String = "GET",
        headers: [String: String] = [:],
        body: Data? = nil,
        timeout: TimeInterval = 12
    ) async throws -> Data {
        guard let url = URL(string: urlString) else { throw ProviderError.badResponse }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = timeout
        request.setValue("Sonicove/1.0 (iPhone; iOS)", forHTTPHeaderField: "User-Agent")
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        request.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<400).contains(http.statusCode) else {
            throw ProviderError.badResponse
        }
        return data
    }

    static func form(_ pairs: [String: String]) -> Data {
        var components = URLComponents()
        components.queryItems = pairs.map { URLQueryItem(name: $0.key, value: $0.value) }
        return Data((components.percentEncodedQuery ?? "").utf8)
    }

    static func json(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}

// MARK: - 网易云

final class NetEaseProvider: MusicProvider {
    let source: MusicSource = .netease
    var isEnabled: Bool = true
    var supportsHomeFeed: Bool { true }

    private let base = "https://music.163.com"
    private let headers = [
        "Referer": "https://music.163.com/",
        "Cookie": "appver=8.9.70; os=pc; osver=Microsoft-Windows; channel=netease;"
    ]

    func homeFeed() async throws -> [HomeSection] {
        guard isEnabled else { throw ProviderError.disabled }
        // 首页用固定榜单做推荐，失败回落演示数据
        do {
            let plays = try await topPlaylists()
            if !plays.isEmpty {
                return [HomeSection(id: "netease.top", title: "网易云榜单", subtitle: "官方排行榜",
                                    kind: .coverRow, playlists: plays)]
            }
        } catch { }
        return try await MockProvider(source: .netease).homeFeed()
    }

    private func topPlaylists() async throws -> [Playlist] {
        let data = try await HTTP.request(
            base + "/api/personalized/playlist?limit=8",
            headers: headers
        )
        guard let json = HTTP.json(data),
              let result = json["result"] as? [[String: Any]] else { return [] }
        return result.compactMap { item -> Playlist? in
            guard let id = item["id"] as? Int else { return nil }
            let name = item["name"] as? String ?? "网易云歌单"
            let cover = item["picUrl"] as? String
            let copy = item["copywriter"] as? String ?? "网易云推荐"
            return Playlist(
                id: "netease.pl.\(id)",
                title: name,
                subtitle: copy,
                artworkURL: cover.flatMap { URL(string: $0) },
                source: .netease,
                songs: [],
                tintHex: "#E63132"
            )
        }
    }

    func search(keyword: String, page: Int) async throws -> SearchResult {
        guard isEnabled else { throw ProviderError.disabled }
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        do {
            let body = HTTP.form([
                "s": trimmed,
                "type": "1",
                "offset": String(page * 30),
                "limit": "30"
            ])
            let data = try await HTTP.request(
                base + "/api/search/get/web",
                method: "POST",
                headers: headers.merging(["Content-Type": "application/x-www-form-urlencoded"]) { $1 },
                body: body
            )
            guard let json = HTTP.json(data),
                  let result = json["result"] as? [String: Any],
                  let songs = result["songs"] as? [[String: Any]] else { return .empty }

            let mapped = songs.compactMap { item -> Song? in
                guard let id = item["id"] as? Int else { return nil }
                let name = item["name"] as? String ?? "未知歌曲"
                let artists = (item["artists"] as? [[String: Any]])?
                    .compactMap { $0["name"] as? String }.joined(separator: " / ") ?? "未知艺人"
                let album = item["album"] as? [String: Any]
                let albumName = album?["name"] as? String ?? ""
                let cover = album?["picUrl"] as? String
                let duration = (item["duration"] as? Double ?? 0) / 1000
                return Song(
                    id: "netease-\(id)",
                    title: name,
                    artist: artists,
                    album: albumName,
                    duration: duration,
                    artworkURL: cover.flatMap { URL(string: $0) },
                    source: .netease,
                    sourceID: String(id)
                )
            }
            let hasMore = (result["songCount"] as? Int ?? 0) > (page + 1) * 30
            return SearchResult(songs: mapped, playlists: [], albums: [], hasMore: hasMore)
        } catch {
            // 断网 / 风控时退回演示数据
            return try await MockProvider(source: .netease).search(keyword: trimmed, page: page)
        }
    }

    func resolveStreamURL(for song: Song) async throws -> URL {
        if await LXResolver.isPreferred(), let custom = await LXResolver.resolveAsync(song: song) {
            return custom
        }
        let id = song.sourceID
        let data = try await HTTP.request(
            base + "/api/song/enhance/player/url?id=\(id)&ids=[\(id)]&br=320000",
            headers: headers
        )
        if let json = HTTP.json(data),
           let list = json["data"] as? [[String: Any]],
           let first = list.first,
           let urlString = first["url"] as? String,
           let url = URL(string: urlString) {
            return url
        }
        // 拿不到版权/需要登录时，用合成音保证可播放
        return try DemoAudio.shared.url(forFrequency: DemoAudio.shared.frequency(for: song.id))
    }

    func lyric(for song: Song) async throws -> LyricDocument? {
        let data = try await HTTP.request(
            base + "/api/song/lyric?id=\(song.sourceID)&lv=-1&kv=-1&tv=-1&rv=-1&yv=-1",
            headers: headers
        )
        guard let json = HTTP.json(data) else { return nil }
        if let yrc = json["yrc"] as? [String: Any], let text = yrc["lyric"] as? String, !text.isEmpty {
            let doc = LyricParser.parse(text)
            if !doc.isEmpty { return doc }
        }
        if let lrc = json["lrc"] as? [String: Any], let text = lrc["lyric"] as? String, !text.isEmpty {
            return LyricParser.parse(text)
        }
        return nil
    }
}

// MARK: - QQ 音乐

final class QQMusicProvider: MusicProvider {
    let source: MusicSource = .qq
    var isEnabled: Bool = true
    var supportsHomeFeed: Bool { true }

    private let headers = [
        "Referer": "https://y.qq.com/",
        "Origin": "https://y.qq.com"
    ]

    func homeFeed() async throws -> [HomeSection] {
        guard isEnabled else { throw ProviderError.disabled }
        return try await MockProvider(source: .qq).homeFeed()
    }

    func search(keyword: String, page: Int) async throws -> SearchResult {
        guard isEnabled else { throw ProviderError.disabled }
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        do {
            let payload: [String: Any] = [
                "req_1": [
                    "module": "music.search.SearchCgiService",
                    "method": "DoSearchForQQMusicMobile",
                    "param": [
                        "searchid": String(Int(Date().timeIntervalSince1970)),
                        "query": trimmed,
                        "search_type": 0,
                        "num_per_page": 30,
                        "page_num": page + 1,
                        "highlight": 0,
                        "grp": 1
                    ]
                ]
            ]
            let data = try JSONSerialization.data(withJSONObject: payload)
            let response = try await HTTP.request(
                "https://u.y.qq.com/cgi-bin/musicu.fcg",
                method: "POST",
                headers: headers.merging(["Content-Type": "application/json"]) { $1 },
                body: data
            )
            guard let json = HTTP.json(response),
                  let req = json["req_1"] as? [String: Any],
                  let body = req["data"] as? [String: Any],
                  let body2 = body["body"] as? [String: Any],
                  let songBlock = body2["song"] as? [String: Any],
                  let list = songBlock["list"] as? [[String: Any]] else { return .empty }

            let songs = list.compactMap { item -> Song? in
                guard let mid = item["mid"] as? String else { return nil }
                let title = item["title"] as? String ?? item["name"] as? String ?? "未知歌曲"
                let singers = (item["singer"] as? [[String: Any]])?
                    .compactMap { $0["name"] as? String }.joined(separator: " / ") ?? "未知艺人"
                let album = item["album"] as? [String: Any]
                let albumName = album?["name"] as? String ?? ""
                let midAlbum = album?["mid"] as? String ?? ""
                let cover = "https://y.gtimg.cn/music/photo_new/T002R300x300M000\(midAlbum).jpg"
                let interval = item["interval"] as? Int ?? 0
                return Song(
                    id: "qq-\(mid)",
                    title: title,
                    artist: singers,
                    album: albumName,
                    duration: TimeInterval(interval),
                    artworkURL: URL(string: cover),
                    source: .qq,
                    sourceID: mid
                )
            }
            return SearchResult(songs: songs, playlists: [], albums: [], hasMore: songs.count >= 30)
        } catch {
            return try await MockProvider(source: .qq).search(keyword: trimmed, page: page)
        }
    }

    func resolveStreamURL(for song: Song) async throws -> URL {
        if await LXResolver.isPreferred(), let custom = await LXResolver.resolveAsync(song: song) {
            return custom
        }
        // QQ 直链需要 vkey 签名，公开接口常失效，先尝试 128k 外链，再回落合成音。
        let mid = song.sourceID
        let endpoint = "https://u.y.qq.com/cgi-bin/musicu.fcg"
        let payload: [String: Any] = [
            "req": [
                "module": "vkey.GetVkeyServer",
                "method": "CgiGetVkey",
                "param": [
                    "guid": "10000",
                    "songmid": [mid],
                    "songtype": [0],
                    "uin": "0",
                    "loginflag": 1,
                    "platform": "20"
                ]
            ]
        ]
        if let data = try? JSONSerialization.data(withJSONObject: payload),
           let response = try? await HTTP.request(endpoint, method: "POST",
                                                 headers: headers.merging(["Content-Type": "application/json"]) { $1 },
                                                 body: data),
           let json = HTTP.json(response),
           let req = json["req"] as? [String: Any],
           let dataBlock = req["data"] as? [String: Any],
           let midurlinfo = dataBlock["midurlinfo"] as? [[String: Any]],
           let first = midurlinfo.first,
           let purl = first["purl"] as? String, !purl.isEmpty {
            let prefix = (dataBlock["sip"] as? [String])?.first ?? "https://dl.stream.qqmusic.qq.com/"
            let fixed = prefix.hasSuffix("/") ? prefix : prefix + "/"
            if let url = URL(string: fixed + purl) { return url }
        }
        return try DemoAudio.shared.url(forFrequency: DemoAudio.shared.frequency(for: song.id))
    }

    func lyric(for song: Song) async throws -> LyricDocument? {
        let mid = song.sourceID
        let qrcPayload: [String: Any] = [
            "req": [
                "module": "music.musichallSong.PlayLyricInfo",
                "method": "GetPlayLyricInfo",
                "param": ["songMID": mid, "songID": 0, "qrc": 1, "trans": 1]
            ]
        ]
        if let data = try? JSONSerialization.data(withJSONObject: qrcPayload),
           let response = try? await HTTP.request("https://u.y.qq.com/cgi-bin/musicu.fcg", method: "POST",
                                                 headers: headers.merging(["Content-Type": "application/json"]) { $1 },
                                                 body: data),
           let json = HTTP.json(response),
           let req = json["req"] as? [String: Any],
           let block = req["data"] as? [String: Any],
           let lyricText = block["lyric"] as? String, !lyricText.isEmpty {
            let decoded = decodeBase64(lyricText) ?? lyricText
            let doc = LyricParser.parse(decoded)
            if !doc.isEmpty { return doc }
        }
        return nil
    }

    private func decodeBase64(_ text: String) -> String? {
        guard let data = Data(base64Encoded: text, options: .ignoreUnknownCharacters) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

// MARK: - 酷狗

final class KugouProvider: MusicProvider {
    let source: MusicSource = .kugou
    var isEnabled: Bool = true
    var supportsHomeFeed: Bool { true }

    func homeFeed() async throws -> [HomeSection] {
        guard isEnabled else { throw ProviderError.disabled }
        return try await MockProvider(source: .kugou).homeFeed()
    }

    func search(keyword: String, page: Int) async throws -> SearchResult {
        guard isEnabled else { throw ProviderError.disabled }
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        do {
            let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            let url = "http://mobilecdn.kugou.com/api/v3/search/song?format=json&keyword=\(encoded)&page=\(page + 1)&pagesize=30&showtype=1"
            let data = try await HTTP.request(url)
            guard let json = HTTP.json(data),
                  let block = json["data"] as? [String: Any],
                  let info = block["info"] as? [[String: Any]] else { return .empty }

            let songs = info.compactMap { item -> Song? in
                guard let hash = item["hash"] as? String else { return nil }
                let title = (item["songname"] as? String ?? "未知歌曲")
                    .replacingOccurrences(of: "<em>", with: "")
                    .replacingOccurrences(of: "</em>", with: "")
                let singers = (item["singername"] as? String ?? "未知艺人")
                let album = item["album_name"] as? String ?? ""
                let duration = TimeInterval(item["duration"] as? Int ?? 0)
                return Song(
                    id: "kugou-\(hash)",
                    title: title,
                    artist: singers,
                    album: album,
                    duration: duration,
                    artworkURL: nil,
                    source: .kugou,
                    sourceID: hash
                )
            }
            let total = block["total"] as? Int ?? 0
            return SearchResult(songs: songs, playlists: [], albums: [], hasMore: total > (page + 1) * 30)
        } catch {
            return try await MockProvider(source: .kugou).search(keyword: trimmed, page: page)
        }
    }

    func resolveStreamURL(for song: Song) async throws -> URL {
        if await LXResolver.isPreferred(), let custom = await LXResolver.resolveAsync(song: song) {
            return custom
        }
        let hash = song.sourceID
        let url = "http://m.kugou.com/app/i/getSongInfo.php?cmd=playInfo&hash=\(hash)"
        if let data = try? await HTTP.request(url),
           let json = HTTP.json(data),
           let playURL = json["url"] as? String, !playURL.isEmpty,
           let parsed = URL(string: playURL) {
            return parsed
        }
        return try DemoAudio.shared.url(forFrequency: DemoAudio.shared.frequency(for: song.id))
    }

    func lyric(for song: Song) async throws -> LyricDocument? {
        let hash = song.sourceID
        let searchURL = "http://krcs.kugou.com/search?ver=1&man=yes&client=mobi&keyword=&duration=&hash=\(hash)"
        guard let searchData = try? await HTTP.request(searchURL),
              let json = HTTP.json(searchData),
              let candidates = json["candidates"] as? [[String: Any]],
              let first = candidates.first,
              let id = first["id"] as? String,
              let accessKey = first["accesskey"] as? String else { return nil }

        let lyricURL = "http://lyrics.kugou.com/download?ver=1&client=pc&id=\(id)&accesskey=\(accessKey)&fmt=krc&charset=utf8"
        guard let data = try? await HTTP.request(lyricURL),
              let json2 = HTTP.json(data),
              let content = json2["content"] as? String else { return nil }
        let decoded = LyricParser.decodeKRC(content)
        let doc = LyricParser.parse(decoded)
        return doc.isEmpty ? nil : doc
    }
}
