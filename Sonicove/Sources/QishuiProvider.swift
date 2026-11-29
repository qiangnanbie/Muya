//
//  QishuiProvider.swift
//  Sonicove
//
//  汽水音乐接入。
//   · 分享文案 / 链接 → track_id 解析
//   · api.qishui.com/luna/h5/track 取播放信息
//   · play_auth 为 base64 JSON 时直接取 main_url；为密文时尝试 AES 解密
//   · 「我的汽水」本地收藏
//

import Foundation
import CryptoKit
import CommonCrypto

// MARK: - 本地记录

struct QishuiClip: Codable, Identifiable, Hashable {
    let id: String          // track_id
    var title: String
    var artist: String
    var addedAt: Date
}

@MainActor
final class QishuiStore: ObservableObject {
    static let shared = QishuiStore()
    @Published private(set) var clips: [QishuiClip] = []

    private let key = "sonicove.qishui.clips"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([QishuiClip].self, from: data) {
            clips = decoded
        }
    }

    func add(_ clip: QishuiClip) {
        clips.removeAll { $0.id == clip.id }
        clips.insert(clip, at: 0)
        persist()
    }

    func remove(_ id: String) {
        clips.removeAll { $0.id == id }
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(clips) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - 分享文案解析

enum QishuiShareParser {
    /// 从分享文案或链接里提取 track_id（19 位数字）。
    static func trackID(from text: String) -> String? {
        guard !text.isEmpty else { return nil }
        if let regex = try? NSRegularExpression(pattern: #"(?:track_id|trackId|item_id|itemId)=(\d{10,25})"#) {
            let ns = text as NSString
            if let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
               m.numberOfRanges > 1 {
                return ns.substring(with: m.range(at: 1))
            }
        }
        if let regex = try? NSRegularExpression(pattern: #"(\d{15,25})"#) {
            let ns = text as NSString
            if let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) {
                return ns.substring(with: m.range(at: 1))
            }
        }
        return nil
    }

    /// 从链接里取标题提示（很多分享链接带 ?title=）
    static func titleHint(from text: String) -> String? {
        guard let components = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let items = components.queryItems else { return nil }
        return items.first { $0.name == "title" || $0.name == "share_title" }?.value
    }
}

// MARK: - Provider

final class QishuiProvider: MusicProvider {
    let source: MusicSource = .qishui
    var isEnabled: Bool = true
    var supportsHomeFeed: Bool { false }

    private let trackEndpoint = "https://api.qishui.com/luna/h5/track?track_id="

    func homeFeed() async throws -> [HomeSection] { [] }

    func search(keyword: String, page: Int) async throws -> SearchResult {
        // 汽水没有公开搜索接口；用户粘贴分享文案后走 `song(fromShareText:)`。
        .empty
    }

    /// 由分享文案构造可播放曲目。
    func song(fromShareText text: String) -> Song? {
        guard let trackID = QishuiShareParser.trackID(from: text) else { return nil }
        return Song(
            id: "qishui-\(trackID)",
            title: QishuiShareParser.titleHint(from: text) ?? "汽水曲目 \(trackID.suffix(6))",
            artist: "汽水音乐",
            album: "汽水",
            duration: 0,
            artworkURL: nil,
            source: .qishui,
            sourceID: trackID
        )
    }

    func resolveStreamURL(for song: Song) async throws -> URL {
        let trackID = song.sourceID
        var headers: [String: String] = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) Sonicove",
            "Referer": "https://qishui.douyin.com/"
        ]
        let token = await MainActor.run { AccountStore.shared.qishuiToken }
        if !token.isEmpty {
            headers["Cookie"] = "sid_guard=\(token); token=\(token)"
        }

        let data = try await HTTP.request(trackEndpoint + trackID, headers: headers)
        if let url = Self.extractAudioURL(from: data) {
            return url
        }
        // 解析不到时回落到演示音，保证不静默失败
        return try DemoAudio.shared.url(forFrequency: DemoAudio.shared.frequency(for: song.id))
    }

    /// 依次尝试：audio_info.play_auth(明文/base64 JSON) → 直链字段 → 解密
    static func extractAudioURL(from data: Data) -> URL? {
        guard let json = HTTP.json(data) else { return nil }
        let audio = (json["audio_info"] as? [String: Any])
            ?? ((json["data"] as? [String: Any])?["audio_info"] as? [String: Any])
            ?? json

        // 1. 明文直链
        for key in ["url", "main_url", "play_url", "backup_url"] {
            if let value = audio[key] as? String, value.hasPrefix("http"), let url = URL(string: value) {
                return url
            }
        }

        // 2. play_auth：base64 → JSON → url
        if let auth = audio["play_auth"] as? String {
            if let decoded = base64String(auth),
               let object = try? JSONSerialization.jsonObject(with: Data(decoded.utf8)),
               let nested = object as? [String: Any] {
                for key in ["main_url", "backup_url", "url"] {
                    if let value = nested[key] as? String, let url = URL(string: value) { return url }
                }
                if let urls = nested["url_list"] as? [String], let first = urls.first, let url = URL(string: first) {
                    return url
                }
            }
            // 3. 密文：尝试 AES-128-ECB / CBC 零 IV
            if let decrypted = tryDecrypt(auth) {
                if let object = try? JSONSerialization.jsonObject(with: decrypted),
                   let nested = object as? [String: Any] {
                    for key in ["main_url", "backup_url", "url"] {
                        if let value = nested[key] as? String, let url = URL(string: value) { return url }
                    }
                }
            }
        }
        return nil
    }

    private static func base64String(_ text: String) -> String? {
        guard let data = Data(base64Encoded: text, options: .ignoreUnknownCharacters),
              let string = String(data: data, encoding: .utf8),
              string.contains("{") else { return nil }
        return string
    }

    /// 汽水 play_auth 在部分版本用固定 key 做 AES 加密；这里尝试常见组合。
    static func tryDecrypt(_ base64Cipher: String) -> Data? {
        guard let cipher = Data(base64Encoded: base64Cipher, options: .ignoreUnknownCharacters),
              cipher.count > 16 else { return nil }
        let keys = ["638udmdc2r96kejq", "9ias4b9k8v4w2m1a"]
        for keyText in keys {
            let keyData = Data(keyText.utf8)
            let symmetricKey = SymmetricKey(data: keyData)
            if let plain = AESBridge.cbc(key: symmetricKey, iv: Data(keyData.prefix(16)), decrypt: cipher),
               plain.contains(0x7B) { // {
                return plain
            }
            if let plain = AESBridge.ecb(key: symmetricKey, decrypt: cipher),
               plain.contains(0x7B) {
                return plain
            }
        }
        return nil
    }
}

// MARK: - AES 桥（CommonCrypto）

enum AESBridge {
    static func cbc(key: SymmetricKey, iv: Data, decrypt data: Data) -> Data? {
        perform(key: key, iv: iv, options: kCCOptionPKCS7Padding, data: data)
    }

    static func ecb(key: SymmetricKey, decrypt data: Data) -> Data? {
        perform(key: key, iv: nil, options: kCCOptionPKCS7Padding | kCCOptionECBMode, data: data)
    }

    private static func perform(key: SymmetricKey, iv: Data?, options: Int, data: Data) -> Data? {
        let keyData = key.withUnsafeBytes { Data($0) }
        guard keyData.count == 16 || keyData.count == 24 || keyData.count == 32 else { return nil }
        let bufferSize = data.count + kCCBlockSizeAES128
        var buffer = Data(count: bufferSize)
        var numBytes: size_t = 0

        let status = buffer.withUnsafeMutableBytes { bufferPtr -> CCCryptorStatus in
            data.withUnsafeBytes { dataPtr -> CCCryptorStatus in
                keyData.withUnsafeBytes { keyPtr -> CCCryptorStatus in
                    if let iv, !iv.isEmpty {
                        return iv.withUnsafeBytes { ivPtr in
                            CCCrypt(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), ccOptions(options),
                                    keyPtr.baseAddress, keyData.count, ivPtr.baseAddress,
                                    dataPtr.baseAddress, data.count,
                                    bufferPtr.baseAddress, bufferSize, &numBytes)
                        }
                    }
                    return CCCrypt(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), ccOptions(options),
                                   keyPtr.baseAddress, keyData.count, nil,
                                   dataPtr.baseAddress, data.count,
                                   bufferPtr.baseAddress, bufferSize, &numBytes)
                }
            }
        }

        guard status == kCCSuccess, numBytes > 0 else { return nil }
        return buffer.prefix(numBytes)
    }

    private static func ccOptions(_ value: Int) -> CCOptions { CCOptions(value) }
}
