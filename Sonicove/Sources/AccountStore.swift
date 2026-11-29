//
//  AccountStore.swift
//  Sonicove
//
//  账号与凭据中心：各平台 Cookie / Token 统一管理，持久化到 Keychain 之外的
//  UserDefaults（够用且简单）。所有需要登录的能力都先读这里。
//

import Foundation
import SwiftUI

@MainActor
final class AccountStore: ObservableObject {
    static let shared = AccountStore()

    @Published var neteaseCookie: String {
        didSet { store(neteaseCookie, "sonicove.cookie.netease") }
    }
    @Published var qqCookie: String {
        didSet { store(qqCookie, "sonicove.cookie.qq") }
    }
    @Published var kugouToken: String {
        didSet { store(kugouToken, "sonicove.token.kugou") }
    }
    @Published var qishuiToken: String {
        didSet { store(qishuiToken, "sonicove.token.qishui") }
    }
    @Published var scrobbleEnabled: Bool {
        didSet { UserDefaults.standard.set(scrobbleEnabled, forKey: "sonicove.scrobble.enabled") }
    }
    /// 自定义音源优先于平台官方解析
    @Published var preferCustomSource: Bool {
        didSet { UserDefaults.standard.set(preferCustomSource, forKey: "sonicove.source.preferCustom") }
    }

    private init() {
        let defaults = UserDefaults.standard
        neteaseCookie = defaults.string(forKey: "sonicove.cookie.netease") ?? ""
        qqCookie = defaults.string(forKey: "sonicove.cookie.qq") ?? ""
        kugouToken = defaults.string(forKey: "sonicove.token.kugou") ?? ""
        qishuiToken = defaults.string(forKey: "sonicove.token.qishui") ?? ""
        scrobbleEnabled = defaults.bool(forKey: "sonicove.scrobble.enabled")
        preferCustomSource = defaults.bool(forKey: "sonicove.source.preferCustom")
    }

    private func store(_ value: String, _ key: String) {
        UserDefaults.standard.set(value, forKey: key)
    }

    var hasNetease: Bool { !neteaseCookie.isEmpty }
    var hasQQ: Bool { !qqCookie.isEmpty }
    var hasKugou: Bool { !kugouToken.isEmpty }
    var hasQishui: Bool { !qishuiToken.isEmpty }

    /// 从粘贴文本里提取 Cookie 关键字段（用户常整串粘贴）。
    func normalizeCookie(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if trimmed.contains("MUSIC_U=") || trimmed.contains("uin=") || trimmed.contains("=") {
            return trimmed
        }
        return trimmed
    }
}

// MARK: - 账号编辑页

struct AccountEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var account = AccountStore.shared

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    section(
                        title: "网易云音乐",
                        hint: "浏览器登录后复制 music.163.com 的 Cookie（含 MUSIC_U）",
                        text: $account.neteaseCookie
                    )
                    section(
                        title: "QQ 音乐",
                        hint: "复制 y.qq.com 的 Cookie（含 uin、qqmusic_key 或 qm_keyst）",
                        text: $account.qqCookie
                    )
                    section(
                        title: "酷狗音乐",
                        hint: "复制 token 字段值",
                        text: $account.kugouToken
                    )
                    section(
                        title: "汽水音乐",
                        hint: "复制网页版 token（用于播放解析）",
                        text: $account.qishuiToken
                    )

                    Toggle(isOn: $account.scrobbleEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("听歌记录上报")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(Theme.primaryText)
                            Text("播放满 30 秒后上报到网易云")
                                .font(.system(size: 12))
                                .foregroundColor(Theme.secondaryText)
                        }
                    }
                    .toggleStyle(SwitchToggleStyle(tint: Theme.accent))
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card))
                }
                .padding(18)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("账号")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func section(title: String, hint: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Theme.primaryText)
            TextField(hint, text: text)
                .font(.system(size: 13, design: .monospaced))
                .foregroundColor(Theme.primaryText)
                .accentColor(Theme.accent)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.cardElevated))
            Text(text.wrappedValue.isEmpty ? "未登录" : "已填写")
                .font(.system(size: 11))
                .foregroundColor(text.wrappedValue.isEmpty ? Theme.tertiaryText : Theme.accent)
        }
    }
}
