//
//  DemoCatalog.swift
//  Sonicove
//
//  内置演示曲库：离线也能把 UI 跑满。接入真实接口后可以整体删掉。
//

import Foundation

enum DemoCatalog {
    static let titles: [String] = [
        "Midnight Drive", "Neon Rain", "Paper Planes", "Golden Hour",
        "Slow Motion", "City Lights", "Ocean Floor", "Stereo Hearts",
        "Velvet Sky", "Afterglow", "Tokyo Nights", "Faded Lines",
        "Echo Chamber", "Northern Lights", "Glass Garden", "Runaway Train",
        "Sunset Boulevard", "Hologram", "Blue Hour", "Static Dreams",
        "Wildflower", "Underneath", "Signal Fire", "Daydreaming"
    ]

    static let artists: [String] = [
        "Luna Park", "The Wired", "Kaito Mori", "Ellie Crane",
        "Northbound", "Aiko Sato", "Pale Waves", "Marble Arch"
    ]

    static let albums: [String] = [
        "Nightfall", "Parallax", "Static", "Evergreen", "Blueprint"
    ]

    /// 每个平台给一批稳定的模拟曲目。
    static func songs(for source: MusicSource) -> [Song] {
        guard source != .local else { return [] }
        let offset = MusicSource.allCases.firstIndex(of: source) ?? 0
        return titles.enumerated().map { index, title -> Song in
            let artist = artists[(index + offset) % artists.count]
            let album = albums[(index + offset) % albums.count]
            let duration = TimeInterval(168 + (index * 17 + offset * 11) % 130)
            let rawID = "\(source.rawValue)-\(index)"
            return Song(
                id: rawID,
                title: title,
                artist: artist,
                album: album,
                duration: duration,
                artworkURL: nil,
                source: source,
                sourceID: String(index)
            )
        }
    }

    static func tintHex(for source: MusicSource) -> String? {
        switch source {
        case .netease: return "#E63132"
        case .qq: return "#22CC88"
        case .kugou: return "#2A8FF7"
        case .kuwo: return "#FAA31E"
        case .migu: return "#F2478C"
        case .qishui: return "#FA4B4B"
        case .local: return "#8C8C99"
        }
    }

    /// 首页「最近播放」为空时兜底展示的内容。
    static var starterPlaylist: Playlist {
        Playlist(
            id: "starter",
            title: "马上聆听",
            subtitle: "打开就是音乐",
            artworkURL: nil,
            source: .netease,
            songs: songs(for: .netease),
            tintHex: "#E63132"
        )
    }
}

// MARK: - 合成音

/// 演示用：把每首歌映射成一个固定音高的正弦波轨道，写缓存文件交给 AVPlayer。
/// 只用于让播放逻辑（进度、暂停、切歌、后台播放）跑通。
final class DemoAudio {
    static let shared = DemoAudio()

    private var cache: [Int: URL] = [:]
    private let lock = NSLock()
    private let duration: Double = 20

    func frequency(for seed: String) -> Int {
        var hash: UInt64 = 5381
        for scalar in seed.unicodeScalars {
            hash = (hash &* 33) &+ UInt64(scalar.value)
        }
        // 220Hz ~ 660Hz 五个八度内的音高
        let scale = [220, 262, 294, 330, 392, 440, 523, 587]
        return scale[Int(hash % UInt64(scale.count))]
    }

    func url(forFrequency freq: Int) throws -> URL {
        lock.lock()
        defer { lock.unlock() }
        if let cached = cache[freq], FileManager.default.fileExists(atPath: cached.path) {
            return cached
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("muya.demo", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("tone-\(freq).wav")
        if !FileManager.default.fileExists(atPath: url.path) {
            try Self.writeTone(freq: Double(freq), duration: duration, to: url)
        }
        cache[freq] = url
        return url
    }

    private static func writeTone(freq: Double, duration: Double, to url: URL) throws {
        let sampleRate = 22050
        let totalSamples = Int(Double(sampleRate) * duration)
        var data = Data()

        func appendUInt32(_ value: UInt32) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }
        func appendUInt16(_ value: UInt16) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }

        let dataSize = UInt32(totalSamples * 2)
        data.append(contentsOf: Array("RIFF".utf8))
        appendUInt32(36 + dataSize)
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        appendUInt32(16)
        appendUInt16(1)                       // PCM
        appendUInt16(1)                       // 单声道
        appendUInt32(UInt32(sampleRate))
        appendUInt32(UInt32(sampleRate * 2))  // byte rate
        appendUInt16(2)                       // block align
        appendUInt16(16)                      // bits
        data.append(contentsOf: Array("data".utf8))
        appendUInt32(dataSize)

        var samples = Data(capacity: totalSamples * 2)
        for index in 0..<totalSamples {
            let t = Double(index) / Double(sampleRate)
            // 两个泛音叠加 + 缓慢颤音，听起来像合成器长音
            let fundamental = sin(2 * .pi * freq * t)
            let harmonic = 0.35 * sin(2 * .pi * freq * 2 * t + 0.4)
            let vibrato = 1.0 + 0.008 * sin(2 * .pi * 4.5 * t)
            // 前后 0.4 秒淡入淡出，避免爆音
            let fade = min(1.0, t / 0.4) * min(1.0, (duration - t) / 0.4)
            let value = (fundamental + harmonic) * 0.18 * vibrato * fade
            var int16 = Int16(max(-1, min(1, value)) * 32767)
            withUnsafeBytes(of: &int16) { samples.append(contentsOf: $0) }
        }
        data.append(samples)
        try data.write(to: url)
    }
}