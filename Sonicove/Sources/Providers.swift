//
//  Providers.swift
//  Sonicove
//
//  聚合层。所有平台都实现同一个 `MusicProvider` 协议，
//  播放器只认 `resolveStreamURL(for:)`，不关心曲目来自哪个平台。
//

import Foundation
import AVFoundation

// MARK: - 协议

protocol MusicProvider: AnyObject {
    var source: MusicSource { get }
    /// 是否已启用（聚合开关）
    var isEnabled: Bool { get set }
    /// 平台是否支持排行榜 / 推荐流
    var supportsHomeFeed: Bool { get }

    func homeFeed() async throws -> [HomeSection]
    func search(keyword: String, page: Int) async throws -> SearchResult
    /// 取可播放的音频地址。局域网/本地曲目直接返回本地文件 URL。
    func resolveStreamURL(for song: Song) async throws -> URL
    /// 取逐字歌词，平台不支持时返回 nil。
    func lyric(for song: Song) async throws -> LyricDocument?
}

extension MusicProvider {
    func lyric(for song: Song) async throws -> LyricDocument? { nil }
}

struct SearchResult {
    var songs: [Song]
    var playlists: [Playlist]
    var albums: [Album]
    var hasMore: Bool

    static let empty = SearchResult(songs: [], playlists: [], albums: [], hasMore: false)
}

enum ProviderError: LocalizedError {
    case disabled
    case notImplemented
    case badResponse
    case noPlayableURL

    var errorDescription: String? {
        switch self {
        case .disabled: return "该平台已关闭"
        case .notImplemented: return "该平台接口尚未接入"
        case .badResponse: return "平台返回异常"
        case .noPlayableURL: return "没有可播放的音频地址（可能需要 VIP）"
        }
    }
}

// MARK: - 注册表

@MainActor
final class ProviderRegistry: ObservableObject {
    static let shared = ProviderRegistry()

    @Published private(set) var providers: [MusicProvider] = []
    @Published private(set) var enabledSources: Set<MusicSource> = []

    private let enabledKey = "muya.enabled.sources"

    init() {
        let saved = UserDefaults.standard.array(forKey: enabledKey) as? [String] ?? []
        let restored = Set(saved.compactMap(MusicSource.init(rawValue:)))

        var list: [MusicProvider] = [
            NetEaseProvider(),
            QQMusicProvider(),
            KugouProvider(),
            QishuiProvider(),
            MockProvider(source: .kuwo),
            MockProvider(source: .migu)
        ]
        for provider in list {
            // 首次启动默认开三个主流平台，之后以用户选择为准。
            provider.isEnabled = saved.isEmpty
                ? defaultOn.contains(provider.source)
                : restored.contains(provider.source)
        }

        // 本地音乐始终可用，不参与聚合开关。
        let local = LocalFileProvider()
        local.isEnabled = true
        list.append(local)

        providers = list
        enabledSources = Self.collect(from: list)
        persist()
    }

    /// 首次启动默认启用的平台。
    private var defaultOn: Set<MusicSource> { [.netease, .qq, .kugou] }

    private static func collect(from list: [MusicProvider]) -> Set<MusicSource> {
        Set(list.filter { $0.isEnabled }.map { $0.source })
    }

    func provider(for source: MusicSource) -> MusicProvider? {
        providers.first { $0.source == source }
    }

    func toggle(_ source: MusicSource, enabled: Bool) {
        providers.first { $0.source == source }?.isEnabled = enabled
        enabledSources = Self.collect(from: providers)
        persist()
    }

    private func persist() {
        let raw = providers.filter { $0.isEnabled }.map { $0.source.rawValue }
        UserDefaults.standard.set(raw, forKey: enabledKey)
    }

    var activeProviders: [MusicProvider] {
        providers.filter { $0.isEnabled && $0.supportsHomeFeed }
    }

    /// 并发向所有启用平台搜索，按平台顺序合并。
    func searchAll(keyword: String, page: Int = 0) async -> SearchResult {
        let targets = providers.filter { $0.isEnabled }
        var collected: [(Int, SearchResult)] = []
        await withTaskGroup(of: (Int, SearchResult).self) { group in
            for (index, provider) in targets.enumerated() {
                group.addTask {
                    let result = (try? await provider.search(keyword: keyword, page: page)) ?? .empty
                    return (index, result)
                }
            }
            for await pair in group {
                collected.append(pair)
            }
        }
        collected.sort { $0.0 < $1.0 }
        return SearchResult(
            songs: collected.flatMap { $0.1.songs },
            playlists: collected.flatMap { $0.1.playlists },
            albums: collected.flatMap { $0.1.albums },
            hasMore: collected.contains { $0.1.hasMore }
        )
    }

    /// 首页聚合：各平台推荐流交错排列，保证不同平台的歌不会扎堆。
    func homeSections() async -> [HomeSection] {
        let targets = activeProviders
        var results: [(Int, [HomeSection])] = []
        await withTaskGroup(of: (Int, [HomeSection]).self) { group in
            for (index, provider) in targets.enumerated() {
                group.addTask {
                    let sections = (try? await provider.homeFeed()) ?? []
                    return (index, sections)
                }
            }
            for await pair in group {
                results.append(pair)
            }
        }
        results.sort { $0.0 < $1.0 }
        var merged: [HomeSection] = []
        for (_, sections) in results {
            merged.append(contentsOf: sections)
        }
        return merged
    }
}

// MARK: - 离线演示数据源

/// 内置演示 provider：不联网，用内置曲库把整套 UI（首页流、搜索、播放、
/// 进度、队列）跑通。接入真实平台时照着这个文件实现一遍即可。
final class MockProvider: MusicProvider {
    let source: MusicSource
    var isEnabled: Bool = true
    var supportsHomeFeed: Bool { true }

    init(source: MusicSource) {
        self.source = source
    }

    private var catalog: [Song] { DemoCatalog.songs(for: source) }

    func homeFeed() async throws -> [HomeSection] {
        guard isEnabled else { throw ProviderError.disabled }
        try? await Task.sleep(nanoseconds: 260_000_000)
        let all = catalog
        guard !all.isEmpty else { return [] }

        let editorial = Playlist(
            id: "\(source.rawValue).editorial",
            title: "\(source.shortName)编辑精选",
            subtitle: "每天更新的推荐",
            artworkURL: nil,
            source: source,
            songs: Array(all.prefix(8)),
            tintHex: DemoCatalog.tintHex(for: source)
        )
        let daily = Playlist(
            id: "\(source.rawValue).daily",
            title: "每日推荐",
            subtitle: "根据你的口味生成",
            artworkURL: nil,
            source: source,
            songs: Array(all.suffix(8)),
            tintHex: DemoCatalog.tintHex(for: source)
        )
        let chart = Playlist(
            id: "\(source.rawValue).chart",
            title: "\(source.shortName)飙升榜",
            subtitle: "实时热度",
            artworkURL: nil,
            source: source,
            songs: all,
            tintHex: DemoCatalog.tintHex(for: source)
        )

        return [
            HomeSection(
                id: "\(source.rawValue).row",
                title: source.displayName,
                subtitle: "为你精选",
                kind: .coverRow,
                playlists: [editorial, daily, chart]
            ),
            HomeSection(
                id: "\(source.rawValue).songs",
                title: "\(source.shortName)热门单曲",
                kind: .songList,
                songs: Array(all.prefix(6))
            )
        ]
    }

    func search(keyword: String, page: Int) async throws -> SearchResult {
        guard isEnabled else { throw ProviderError.disabled }
        try? await Task.sleep(nanoseconds: 220_000_000)
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = catalog
        let matched: [Song]
        if trimmed.isEmpty {
            matched = page == 0 ? base : []
        } else {
            matched = base.filter {
                $0.title.localizedCaseInsensitiveContains(trimmed)
                    || $0.artist.localizedCaseInsensitiveContains(trimmed)
                    || $0.album.localizedCaseInsensitiveContains(trimmed)
            }
        }
        return SearchResult(songs: matched, playlists: [], albums: [], hasMore: false)
    }

    func resolveStreamURL(for song: Song) async throws -> URL {
        // 演示曲目走本地合成音；真实平台在这里请求签名接口。
        return try DemoAudio.shared.url(forFrequency: DemoAudio.shared.frequency(for: song.id))
    }
}

// MARK: - 本地文件

final class LocalFileProvider: MusicProvider {
    let source: MusicSource = .local
    var isEnabled: Bool = true
    var supportsHomeFeed: Bool { false }

    func homeFeed() async throws -> [HomeSection] { [] }

    func search(keyword: String, page: Int) async throws -> SearchResult {
        let all = LocalLibrary.scan()
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched = trimmed.isEmpty
            ? all
            : all.filter { $0.title.localizedCaseInsensitiveContains(trimmed) }
        return SearchResult(songs: matched, playlists: [], albums: [], hasMore: false)
    }

    func resolveStreamURL(for song: Song) async throws -> URL {
        if let path = song.localPath, FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        throw ProviderError.noPlayableURL
    }
}