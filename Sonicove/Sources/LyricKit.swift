//
//  LyricKit.swift
//  Sonicove
//
//  逐字歌词引擎。
//  支持格式：
//   · LRC            [mm:ss.xx]整行
//   · 增强 LRC        <mm:ss.xx>逐字
//   · QRC（QQ）       [start,duration]text(start,dur)字...
//   · KRC（酷狗）     [start,dur,0]<off,dur,0>字...
//   · YRC（网易云）   [start,dur](start,dur,0)字...
//

import Foundation

// MARK: - 数据结构

struct LyricWord: Hashable {
    let start: TimeInterval
    let end: TimeInterval
    let text: String

    var progress: TimeInterval { max(0, end - start) }
}

struct LyricLine: Identifiable, Hashable {
    let id: Int
    let start: TimeInterval
    let end: TimeInterval
    let text: String
    let words: [LyricWord]

    var duration: TimeInterval { max(0, end - start) }

    /// 该行在某时刻的完成度（0...1），用于逐字高亮。
    func progress(at time: TimeInterval) -> Double {
        guard end > start else { return time >= start ? 1 : 0 }
        return min(1, max(0, (time - start) / (end - start)))
    }

    /// 逐字：返回第几个字正在唱（用于精确高亮）。
    func activeWordIndex(at time: TimeInterval) -> Int? {
        guard !words.isEmpty else { return nil }
        for (index, word) in words.enumerated() where time < word.end {
            return index
        }
        return words.count - 1
    }
}

struct LyricDocument {
    var lines: [LyricLine]
    var offset: TimeInterval

    static let empty = LyricDocument(lines: [], offset: 0)

    var isEmpty: Bool { lines.isEmpty }

    /// 二分查找当前行。
    func index(at time: TimeInterval) -> Int? {
        guard !lines.isEmpty else { return nil }
        let t = time - offset
        if t < lines[0].start { return nil }
        var low = 0
        var high = lines.count - 1
        var answer = 0
        while low <= high {
            let mid = (low + high) / 2
            if lines[mid].start <= t {
                answer = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return answer
    }

    func line(at time: TimeInterval) -> LyricLine? {
        guard let index = index(at: time) else { return nil }
        return lines[index]
    }

    /// 填充缺失的结束时间：下一行开始时间，最后一行为 +8s。
    static func normalize(_ lines: [LyricLine], offset: TimeInterval = 0) -> LyricDocument {
        var sorted = lines.sorted { $0.start < $1.start }
        for index in sorted.indices {
            let nextStart = index + 1 < sorted.count ? sorted[index + 1].start : sorted[index].start + 8
            if sorted[index].end <= sorted[index].start || sorted[index].end > nextStart {
                let old = sorted[index]
                let end = old.words.isEmpty ? nextStart : max(nextStart, old.words.last!.end)
                sorted[index] = LyricLine(id: old.id, start: old.start, end: end, text: old.text, words: old.words)
            }
        }
        // 重新编号，保证 Identifiable 唯一稳定
        sorted = sorted.enumerated().map { index, line in
            LyricLine(id: index, start: line.start, end: line.end, text: line.text, words: line.words)
        }
        return LyricDocument(lines: sorted, offset: offset)
    }
}

enum LyricFormat: String {
    case lrc = "LRC"
    case enhancedLRC = "ELRC"
    case qrc = "QRC"
    case krc = "KRC"
    case yrc = "YRC"
    case plain = "TXT"
    case unknown = "?"

    var displayName: String { rawValue }
}

// MARK: - 解析入口

enum LyricParser {
    static func parse(_ raw: String) -> LyricDocument {
        let (text, format) = detect(raw)
        switch format {
        case .krc: return parseKRC(text)
        case .qrc: return parseQRC(text)
        case .yrc: return parseYRC(text)
        case .enhancedLRC, .lrc, .plain, .unknown: return parseLRC(text)
        }
    }

    /// 嗅探格式；KRC / QRC 常带 base64 头或用 [数字,数字] 起始。
    static func detect(_ raw: String) -> (String, LyricFormat) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ("", .unknown) }

        // KRC 明文头：[id:$00000000] / [language:...] 或 <offset,...>
        if trimmed.contains("<0,") && trimmed.contains("]") {
            return (decodeKRC(trimmed), .krc)
        }
        if trimmed.hasPrefix("[id:") || trimmed.hasPrefix("[ti:") && trimmed.contains("<") {
            return (trimmed, .krc)
        }
        // QRC 特征：[start,dur] 且中间出现 (start,dur) 括号
        let qrcPattern = try? NSRegularExpression(pattern: "^\\[\\d+,\\d+\\]", options: [])
        let firstLine = trimmed.components(separatedBy: "\n").first ?? ""
        if let qrcPattern, qrcPattern.firstMatch(in: firstLine, range: NSRange(location: 0, length: firstLine.utf16.count)) != nil {
            if firstLine.contains("(") {
                return (trimmed, firstLine.contains("<") ? .krc : .qrc)
            }
        }
        // 网易云 YRC：[start,dur](start,dur,0)
        if trimmed.contains("](0,") || (trimmed.contains("](") && trimmed.contains(",0)")) {
            return (trimmed, .yrc)
        }
        if trimmed.contains("<") && trimmed.contains("]") {
            return (trimmed, .enhancedLRC)
        }
        if trimmed.contains("]") {
            return (trimmed, .lrc)
        }
        return (trimmed, .plain)
    }

    // MARK: LRC / 增强 LRC

    static func parseLRC(_ text: String) -> LyricDocument {
        var lines: [LyricLine] = []
        var offset: TimeInterval = 0
        var sequence = 0

        for rawLine in text.components(separatedBy: CharacterSet.newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }

            // 元数据
            if line.hasPrefix("[") && line.contains(":") && !line.contains("].") {
                if let range = line.range(of: "]") {
                    let head = String(line[line.index(after: line.startIndex)..<range.lowerBound])
                    let tail = String(line[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                    if let value = Double(tail), head.contains("offset") {
                        offset = -value / 1000.0
                    }
                    if head == "offset" { continue }
                    if ["ti", "ar", "al", "by", "length", "tool", "re", "ve"].contains(head) { continue }
                }
            }

            // 一行可能有多个时间戳 [00:12.34][01:20.00]词
            let stamps = matches(#"\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]"#, in: line)
            if stamps.isEmpty { continue }
            let body = strip(#"\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]"#, from: line)
                .trimmingCharacters(in: .whitespaces)

            let words = parseEnhancedWords(body)
            let cleanText = words.isEmpty ? body : words.map { $0.text }.joined()

            for stamp in stamps {
                let start = stamp.time
                let lineWords = words.map { word -> LyricWord in
                    LyricWord(start: start + word.start, end: start + word.end, text: word.text)
                }
                let end = lineWords.last?.end ?? start + 4
                lines.append(LyricLine(id: sequence, start: start, end: end, text: cleanText, words: lineWords))
                sequence += 1
            }
        }
        return LyricDocument.normalize(lines, offset: offset)
    }

    /// 解析 `<00:12.34>` 形式的逐字时间
    private static func parseEnhancedWords(_ body: String) -> [LyricWord] {
        let stamps = matches(#"<(\d{1,3}):(\d{1,2})[.:](\d{1,3})>"#, in: body)
        guard stamps.count >= 2 else { return [] }
        let ns = body as NSString
        var words: [LyricWord] = []
        for (index, stamp) in stamps.enumerated() {
            let textStart = stamp.location + stamp.length
            let textEnd = index + 1 < stamps.count ? stamps[index + 1].location : ns.length
            guard textStart <= textEnd, textEnd <= ns.length else { continue }
            let piece = ns.substring(with: NSRange(location: textStart, length: textEnd - textStart))
            guard !piece.isEmpty else { continue }
            let end = index + 1 < stamps.count ? stamps[index + 1].time : stamp.time + 0.4
            words.append(LyricWord(start: stamp.time, end: max(end, stamp.time + 0.05), text: piece))
        }
        return words
    }

    // MARK: QRC

    static func parseQRC(_ text: String) -> LyricDocument {
        var lines: [LyricLine] = []
        var sequence = 0
        let pattern = #"^\[(\d+),(\d+)\](.*)$"#
        for raw in text.components(separatedBy: CharacterSet.newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: line, range: NSRange(location: 0, length: line.utf16.count)),
                  match.numberOfRanges == 4 else { continue }
            let ns = line as NSString
            guard let start = Double(ns.substring(with: match.range(at: 1))),
                  let duration = Double(ns.substring(with: match.range(at: 2))) else { continue }
            let body = ns.substring(with: match.range(at: 3))
            let words = parseParenWords(body)
            let plain = body.replacingOccurrences(of: #"\(\d+,\d+\)"#, with: "", options: .regularExpression)
            let songStart = start / 1000.0
            lines.append(LyricLine(
                id: sequence,
                start: songStart,
                end: songStart + duration / 1000.0,
                text: plain,
                words: words
            ))
            sequence += 1
        }
        return LyricDocument.normalize(lines)
    }

    /// `词(1234,567)词(..)` → 逐字
    private static func parseParenWords(_ body: String) -> [LyricWord] {
        let ns = body as NSString
        let regex = try? NSRegularExpression(pattern: #"([^()]*?)\((\d+),(\d+)\)"#, options: [])
        guard let regex else { return [] }
        let matches = regex.matches(in: body, range: NSRange(location: 0, length: ns.length))
        var words: [LyricWord] = []
        for match in matches where match.numberOfRanges == 4 {
            let piece = ns.substring(with: match.range(at: 1))
            guard let start = Double(ns.substring(with: match.range(at: 2))),
                  let duration = Double(ns.substring(with: match.range(at: 3))) else { continue }
            guard !piece.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            let s = start / 1000.0
            words.append(LyricWord(start: s, end: s + max(duration / 1000.0, 0.05), text: piece))
        }
        return words
    }

    // MARK: KRC

    static func parseKRC(_ text: String) -> LyricDocument {
        var lines: [LyricLine] = []
        var sequence = 0
        let pattern = #"^\[(\d+),(\d+)(?:,\d+)?\](.*)$"#
        for raw in text.components(separatedBy: CharacterSet.newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("[id:"), !line.hasPrefix("[ti:"),
                  !line.hasPrefix("[ar:"), !line.hasPrefix("[al:"), !line.hasPrefix("[by:") else { continue }
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: line, range: NSRange(location: 0, length: line.utf16.count)),
                  match.numberOfRanges == 4 else { continue }
            let ns = line as NSString
            guard let start = Double(ns.substring(with: match.range(at: 1))),
                  let duration = Double(ns.substring(with: match.range(at: 2))) else { continue }
            var body = ns.substring(with: match.range(at: 3))
            // KRC 去掉 <offset,dur,0> 前缀，字形用 () 包裹的情形也兼容
            var words: [LyricWord] = []
            let wordRegex = try? NSRegularExpression(pattern: #"<(\d+),(\d+),\d+>([^<]*)"#, options: [])
            if let wordRegex {
                let ms = wordRegex.matches(in: body, range: NSRange(location: 0, length: (body as NSString).length))
                for m in ms where m.numberOfRanges == 4 {
                    let bns = body as NSString
                    let piece = bns.substring(with: m.range(at: 3))
                    guard let ws = Double(bns.substring(with: m.range(at: 1))),
                          let wd = Double(bns.substring(with: m.range(at: 2))) else { continue }
                    guard !piece.isEmpty else { continue }
                    words.append(LyricWord(start: ws / 1000.0, end: (ws + wd) / 1000.0, text: piece))
                }
                body = body.replacingOccurrences(of: #"<\d+,\d+,\d+>"#, with: "", options: .regularExpression)
            }
            let songStart = start / 1000.0
            lines.append(LyricLine(
                id: sequence,
                start: songStart,
                end: songStart + duration / 1000.0,
                text: body,
                words: words
            ))
            sequence += 1
        }
        // KRC 的时间是相对歌曲开头的毫秒
        return LyricDocument.normalize(lines)
    }

    /// KRC 原文常被 base64 包裹，解一次码。
    static func decodeKRC(_ raw: String) -> String {
        let compact = raw.replacingOccurrences(of: "\n", with: "")
        guard compact.count % 4 == 0 || compact.contains("="),
              let data = Data(base64Encoded: compact, options: .ignoreUnknownCharacters),
              let decoded = String(data: data, encoding: .utf8),
              decoded.contains("[") else {
            return raw
        }
        return decoded
    }

    // MARK: YRC

    static func parseYRC(_ text: String) -> LyricDocument {
        var lines: [LyricLine] = []
        var sequence = 0
        let lineRegex = try? NSRegularExpression(pattern: #"^\[(\d+),(\d+)\](.*)$"#, options: [])
        guard let lineRegex else { return .empty }
        for raw in text.components(separatedBy: CharacterSet.newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard let match = lineRegex.firstMatch(in: line, range: NSRange(location: 0, length: line.utf16.count)),
                  match.numberOfRanges == 4 else { continue }
            let ns = line as NSString
            guard let start = Double(ns.substring(with: match.range(at: 1))),
                  let duration = Double(ns.substring(with: match.range(at: 2))) else { continue }
            let body = ns.substring(with: match.range(at: 3))

            var words: [LyricWord] = []
            if let wordRegex = try? NSRegularExpression(pattern: #"\((\d+),(\d+),\d+\)([^()]*)"#, options: []) {
                let bns = body as NSString
                for m in wordRegex.matches(in: body, range: NSRange(location: 0, length: bns.length)) where m.numberOfRanges == 4 {
                    let piece = bns.substring(with: m.range(at: 3))
                    guard let ws = Double(bns.substring(with: m.range(at: 1))),
                          let wd = Double(bns.substring(with: m.range(at: 2))), !piece.isEmpty else { continue }
                    words.append(LyricWord(start: ws / 1000.0, end: (ws + wd) / 1000.0, text: piece))
                }
            }
            let plain = body.replacingOccurrences(of: #"\(\d+,\d+,\d+\)"#, with: "", options: .regularExpression)
            let songStart = start / 1000.0
            lines.append(LyricLine(
                id: sequence,
                start: songStart,
                end: songStart + duration / 1000.0,
                text: plain,
                words: words
            ))
            sequence += 1
        }
        return LyricDocument.normalize(lines)
    }

    // MARK: 工具

    struct Stamp {
        let time: TimeInterval
        let location: Int
        let length: Int
    }

    static func matches(_ pattern: String, in text: String) -> [Stamp] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            guard match.numberOfRanges >= 3,
                  let minutes = Double(ns.substring(with: match.range(at: 1))),
                  let seconds = Double(ns.substring(with: match.range(at: 2))) else { return nil }
            var fraction: Double = 0
            if match.numberOfRanges >= 4, match.range(at: 3).location != NSNotFound {
                let raw = ns.substring(with: match.range(at: 3))
                if let value = Double(raw) {
                    fraction = value / pow(10, Double(raw.count))
                }
            }
            return Stamp(time: minutes * 60 + seconds + fraction,
                         location: match.range.location,
                         length: match.range.length)
        }
    }

    static func strip(_ pattern: String, from text: String) -> String {
        text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
    }
}
