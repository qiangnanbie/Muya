//
//  Models.swift
//  Sonicove
//

import SwiftUI

// MARK: - 来源平台

/// 聚合的音乐平台。新增平台只需在这里加 case 并实现一个 `MusicProvider`。
enum MusicSource: String, Codable, CaseIterable, Identifiable, Hashable {
    case netease
    case qq
    case kugou
    case kuwo
    case migu
    case qishui
    case local

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .netease: return "网易云音乐"
        case .qq: return "QQ 音乐"
        case .kugou: return "酷狗音乐"
        case .kuwo: return "酷我音乐"
        case .migu: return "咪咕音乐"
        case .qishui: return "汽水音乐"
        case .local: return "本地音乐"
        }
    }

    var shortName: String {
        switch self {
        case .netease: return "网易云"
        case .qq: return "QQ"
        case .kugou: return "酷狗"
        case .kuwo: return "酷我"
        case .migu: return "咪咕"
        case .qishui: return "汽水"
        case .local: return "本地"
        }
    }

    /// 平台的品牌色，用于来源徽标。
    var tint: Color {
        switch self {
        case .netease: return Color(red: 0.90, green: 0.19, blue: 0.20)
        case .qq: return Color(red: 0.13, green: 0.80, blue: 0.42)
        case .kugou: return Color(red: 0.16, green: 0.56, blue: 0.98)
        case .kuwo: return Color(red: 0.98, green: 0.64, blue: 0.12)
        case .migu: return Color(red: 0.95, green: 0.28, blue: 0.55)
        case .qishui: return Color(red: 0.98, green: 0.30, blue: 0.32)
        case .local: return Color(red: 0.55, green: 0.55, blue: 0.60)
        }
    }

    var iconName: String {
        switch self {
        case .netease: return "cloud.fill"
        case .qq: return "music.note"
        case .kugou: return "bolt.fill"
        case .kuwo: return "waveform"
        case .migu: return "sparkles"
        case .qishui: return "drop.fill"
        case .local: return "iphone"
        }
    }
}

// MARK: - 歌曲

struct Song: Identifiable, Codable, Hashable {
    let id: String
    var title: String
    var artist: String
    var album: String
    var duration: TimeInterval
    var artworkURL: URL?
    var source: MusicSource
    /// 平台侧原始 id，播放时向对应 provider 请求音频地址。
    var sourceID: String
    /// 本地文件路径（source == .local 时使用）。
    var localPath: String?

    init(
        id: String = UUID().uuidString,
        title: String,
        artist: String,
        album: String,
        duration: TimeInterval,
        artworkURL: URL? = nil,
        source: MusicSource,
        sourceID: String? = nil,
        localPath: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.artworkURL = artworkURL
        self.source = source
        self.sourceID = sourceID ?? id
        self.localPath = localPath
    }

    var durationText: String {
        guard duration.isFinite, duration > 0 else { return "--:--" }
        let total = Int(duration.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

// MARK: - 专辑 / 歌单

struct Album: Identifiable, Hashable {
    let id: String
    var title: String
    var artist: String
    var artworkURL: URL?
    var source: MusicSource
    var year: Int?
    var songs: [Song]

    var subtitle: String {
        if let year {
            return "\(artist) · \(year)"
        }
        return artist
    }
}

struct Playlist: Identifiable, Codable, Hashable {
    let id: String
    var title: String
    var subtitle: String
    var artworkURL: URL?
    var source: MusicSource
    var songs: [Song]
    /// 无封面时使用的渐变色。
    var tintHex: String?

    var gradient: LinearGradient {
        if let tintHex {
            let base = Color(hex: tintHex)
            return LinearGradient(
                colors: [base.opacity(0.95), base.opacity(0.45)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return Theme.gradient(for: id)
    }
}

// MARK: - 首页分区

enum HomeSectionKind: Hashable {
    /// 横向大卡片：封面 + 标题 + 副标题
    case featureRow
    /// 横向中卡片：纯封面
    case coverRow
    /// 纵向列表：最近播放的单曲
    case songList
}

struct HomeSection: Identifiable {
    let id: String
    var title: String
    var subtitle: String?
    var kind: HomeSectionKind
    var playlists: [Playlist]
    var songs: [Song]

    init(
        id: String,
        title: String,
        subtitle: String? = nil,
        kind: HomeSectionKind,
        playlists: [Playlist] = [],
        songs: [Song] = []
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.kind = kind
        self.playlists = playlists
        self.songs = songs
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int & 0xFF0000) >> 16) / 255
        let g = Double((int & 0x00FF00) >> 8) / 255
        let b = Double(int & 0x0000FF) / 255
        self.init(red: r, green: g, blue: b)
    }
}