//
//  LXScriptHost.swift
//  Sonicove
//
//  洛雪（lx-music）自定义音源脚本宿主。
//  用 JavaScriptCore 承载脚本，实现了音源协议里最常用的子集：
//    lx.on / lx.send / lx.request / lx.utils.crypto / lx.EVENT_NAMES
//  脚本可提供 musicUrl（播放地址）与 search（搜索）两种能力。
//

import Foundation
import JavaScriptCore
import CryptoKit
import Security

// MARK: - 数据

struct LXSource: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var script: String
    var author: String
    var platforms: [String]
    var importedAt: Date
    var enabled: Bool
}

@MainActor
final class LXSourceStore: ObservableObject {
    static let shared = LXSourceStore()
    @Published private(set) var sources: [LXSource] = []

    private let key = "sonicove.lx.sources"
    static let knownPlatforms = ["kw", "kg", "tx", "wy", "mg", "qs"]

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([LXSource].self, from: data) {
            sources = decoded
        }
    }

    @discardableResult
    func importScript(_ script: String, name hint: String? = nil) -> LXSource? {
        let trimmed = script.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > 32 else { return nil }
        let name = hint
            ?? Self.metaValue(in: trimmed, key: "name")
            ?? "自定义音源 \(sources.count + 1)"
        let author = Self.metaValue(in: trimmed, key: "author") ?? "未知作者"
        let source = LXSource(
            id: "lx-\(Self.stableID(name))",
            name: name,
            script: trimmed,
            author: author,
            platforms: Self.detectPlatforms(in: trimmed),
            importedAt: Date(),
            enabled: true
        )
        sources.removeAll { $0.id == source.id }
        sources.append(source)
        persist()
        return source
    }

    func remove(_ id: String) {
        sources.removeAll { $0.id == id }
        persist()
    }

    func toggle(_ id: String) {
        guard let index = sources.firstIndex(where: { $0.id == id }) else { return }
        sources[index].enabled.toggle()
        persist()
    }

    func rename(_ id: String, to name: String) {
        guard let index = sources.firstIndex(where: { $0.id == id }) else { return }
        sources[index].name = name
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(sources) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func stableID(_ text: String) -> String {
        var hash: UInt64 = 1469598103934665603
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1099511628211
        }
        return String(hash, radix: 16)
    }

    /// 脚本头部的 @name / @author 注释
    static func metaValue(in script: String, key: String) -> String? {
        let pattern = "@\(key)\\s+(.+)"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let head = script.components(separatedBy: "\n").prefix(30).joined(separator: "\n")
        let ns = head as NSString
        guard let match = regex.firstMatch(in: head, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1 else { return nil }
        return ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespaces)
    }

    static func detectPlatforms(in script: String) -> [String] {
        knownPlatforms.filter { script.contains("\"\($0)\"") || script.contains("'\($0)'") }
    }
}

// MARK: - 脚本宿主

final class LXScriptHost {
    private let context: JSContext
    private var lastSend: Any?

    /// JS 侧垫片：把脚本需要的 lx 主体实现出来。
    private static let prelude = """
    var lx = {
      EVENT_NAMES: { request: 'request', inited: 'inited', updateAlert: 'updateAlert' },
      version: '2.0.0',
      isDesktop: false,
      isMobile: true,
      env: 'mobile',
      currentScriptInfo: { name: 'Sonicove', description: '', version: '1.0.0', author: 'Sonicove' },
      __handlers: {},
      on: function (name, fn) { this.__handlers[name] = fn },
      send: function (name, data) { __lx_send(name, data) },
      request: function (url, options, callback) { __lx_request(url, options || {}, callback || {}) },
      utils: {
        crypto: {
          md5: function (s) { return __lx_md5(String(s)) },
          randomBytes: function (n) { return __lx_random(n) }
        }
      }
    };
    var console = { log: function () { __lx_log(Array.prototype.join.call(arguments, ' ')) } };
    """

    init?(script: String) {
        guard let context = JSContext() else { return nil }
        self.context = context
        context.exceptionHandler = { _, exception in
            NSLog("LX exception: \(exception?.toString() ?? "-")")
        }
        installBridges()
        context.evaluateScript(Self.prelude)
        guard context.evaluateScript(script) != nil else { return nil }
        // 触发 inited 回调（脚本通常在这里做初始化）
        if let handler = context.evaluateScript("(lx.__handlers['inited'] || null)"),
           handler.isObject {
            handler.call(withArguments: [[:]])
        }
    }

    // MARK: 桥接

    private func installBridges() {
        let send: @convention(block) (String, JSValue) -> Void = { [weak self] _, value in
            self?.lastSend = value?.toObject()
        }
        context.setObject(send, forKeyedSubscript: "__lx_send" as NSString)

        let request: @convention(block) (String, JSValue, JSValue) -> Void = { [weak self] url, options, callback in
            guard let self else { return }
            let method = options.objectForKeyedSubscript("method")?.toString() ?? "GET"
            var headers: [String: String] = [:]
            if let dict = options.objectForKeyedSubscript("headers")?.toDictionary() as? [String: Any] {
                for (key, value) in dict { headers[key] = "\(value)" }
            }
            let body = options.objectForKeyedSubscript("body")?.toString()
            let outcome = self.performBlockingRequest(url: url, method: method, headers: headers, body: body)
            let payload: [String: Any] = [
                "statusCode": outcome.status,
                "body": outcome.body,
                "headers": outcome.headers
            ]
            if callback.isObject {
                if let success = callback.objectForKeyedSubscript("success"), success.isObject {
                    success.call(withArguments: [payload])
                }
                if let failure = callback.objectForKeyedSubscript("error"), failure.isObject {
                    _ = failure
                }
            }
        }
        context.setObject(request, forKeyedSubscript: "__lx_request" as NSString)

        let md5: @convention(block) (String) -> String = { text in
            Insecure.MD5.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
        }
        context.setObject(md5, forKeyedSubscript: "__lx_md5" as NSString)

        let random: @convention(block) (Int) -> String = { length in
            var bytes = [UInt8](repeating: 0, count: max(1, min(length, 256)))
            _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
            return Data(bytes).base64EncodedString()
        }
        context.setObject(random, forKeyedSubscript: "__lx_random" as NSString)

        let log: @convention(block) (String) -> Void = { message in
            NSLog("LX: \(message)")
        }
        context.setObject(log, forKeyedSubscript: "__lx_log" as NSString)
    }

    private func performBlockingRequest(
        url: String,
        method: String,
        headers: [String: String],
        body: String?
    ) -> (status: Int, body: String, headers: [String: String]) {
        guard let target = URL(string: url) else { return (0, "", [:]) }
        var request = URLRequest(url: target)
        request.httpMethod = method.uppercased()
        request.timeoutInterval = 12
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        if let body, !body.isEmpty {
            request.httpBody = Data(body.utf8)
            if request.value(forHTTPHeaderField: "Content-Type") == nil {
                request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            }
        }

        var outcome: (Int, String, [String: String]) = (0, "", [:])
        let semaphore = DispatchSemaphore(value: 0)
        URLSession.shared.dataTask(with: request) { data, response, _ in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let text = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            var headerMap: [String: String] = [:]
            if let all = (response as? HTTPURLResponse)?.allHeaderFields {
                for (key, value) in all { headerMap["\(key)"] = "\(value)" }
            }
            outcome = (status, text, headerMap)
            semaphore.signal()
        }.resume()
        _ = semaphore.wait(timeout: .now() + 15)
        return outcome
    }

    // MARK: 调用脚本

    private func invoke(handler name: String, payload: [String: Any]) -> Any? {
        lastSend = nil
        let expression = "(typeof lx.__handlers['\(name)'] === 'function') ? lx.__handlers['\(name)'] : null"
        guard let handler = context.evaluateScript(expression), handler.isObject else { return nil }
        handler.call(withArguments: [payload])
        return lastSend
    }

    /// 通过脚本解析播放地址
    func musicURL(songID: String, platform: String, song: Song) -> String? {
        let payload: [String: Any] = [
            "source": platform,
            "action": "musicUrl",
            "info": [
                "type": "music",
                "musicInfo": [
                    "source": platform,
                    "songmid": songID,
                    "songId": songID,
                    "hash": songID,
                    "name": song.title,
                    "singer": song.artist,
                    "albumName": song.album,
                    "interval": Int(song.duration)
                ]
            ]
        ]
        guard let result = invoke(handler: "request", payload: payload) else { return nil }
        if let dict = result as? [String: Any] {
            if let url = dict["url"] as? String { return url }
            if let data = dict["data"] as? String { return data }
        }
        if let text = result as? String, text.hasPrefix("http") { return text }
        return nil
    }

    /// 通过脚本搜索
    func search(keyword: String, platform: String, page: Int) -> [[String: Any]] {
        let payload: [String: Any] = [
            "source": platform,
            "action": "search",
            "info": [
                "type": "music",
                "keyword": keyword,
                "page": page + 1,
                "limit": 30
            ]
        ]
        guard let result = invoke(handler: "request", payload: payload) else { return [] }
        if let list = result as? [[String: Any]] { return list }
        if let dict = result as? [String: Any], let list = dict["list"] as? [[String: Any]] { return list }
        return []
    }
}

// MARK: - 门面

enum LXResolver {
    /// 用户是否选择了「优先音源解析」
    static func isPreferred() async -> Bool {
        await MainActor.run {
            AccountStore.shared.preferCustomSource && !LXSourceStore.shared.sources.filter { $0.enabled }.isEmpty
        }
    }

    /// 用启用的音源依次解析播放地址（在后台线程执行，避免卡界面）。
    static func resolveAsync(song: Song) async -> URL? {
        let sources = await MainActor.run { LXSourceStore.shared.sources.filter { $0.enabled } }
        guard !sources.isEmpty else { return nil }
        let platform = platformCode(for: song.source)
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                for source in sources {
                    if !source.platforms.isEmpty && !source.platforms.contains(platform) { continue }
                    guard let host = LXScriptHost(script: source.script) else { continue }
                    if let urlString = host.musicURL(songID: song.sourceID, platform: platform, song: song),
                       let url = URL(string: urlString) {
                        continuation.resume(returning: url)
                        return
                    }
                }
                continuation.resume(returning: nil)
            }
        }
    }

    static func platformCode(for source: MusicSource) -> String {
        switch source {
        case .netease: return "wy"
        case .qq: return "tx"
        case .kugou: return "kg"
        case .kuwo: return "kw"
        case .migu: return "mg"
        case .qishui: return "qs"
        case .local: return "local"
        }
    }
}
