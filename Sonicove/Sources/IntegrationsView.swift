//
//  IntegrationsView.swift
//  Sonicove
//
//  「接入」页：账号、自定义音源（洛雪脚本）、汽水解析、更新检查。
//

import SwiftUI
import UIKit

struct IntegrationsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var account = AccountStore.shared
    @ObservedObject private var lxStore = LXSourceStore.shared
    @ObservedObject private var qishui = QishuiStore.shared
    @EnvironmentObject private var player: PlayerManager

    @State private var showsAccounts = false
    @State private var showsImport = false
    @State private var showsQishuiLogin = false
    @State private var showsNeteaseLogin = false
    @State private var showsQQLibrary = false
    @State private var importText = ""
    @State private var shareText = ""
    @State private var updateInfo: UpdateChecker.Release?
    @State private var isCheckingUpdate = false

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    accountCard
                    sourceCard
                    qishuiCard
                    qqCard
                    kugouCard
                    aboutCard
                    Color.clear.frame(height: 40)
                }
                .padding(18)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("接入与音源")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showsAccounts) {
            AccountEditorView(account: account)
        }
        .sheet(isPresented: $showsQishuiLogin) {
            LoginSheet(
                title: "汽水音乐登录",
                url: URL(string: "https://qishui.douyin.com/")!,
                cookiePattern: "",
                onFinish: { cookie in account.qishuiToken = cookie }
            )
        }
        .sheet(isPresented: $showsNeteaseLogin) {
            LoginSheet(
                title: "网易云登录",
                url: URL(string: "https://music.163.com/")!,
                cookiePattern: "MUSIC_U",
                onFinish: { cookie in account.neteaseCookie = cookie }
            )
        }
        .sheet(isPresented: $showsQQLibrary) {
            QQLibraryView()
        }
        .sheet(isPresented: $showsImport) {
            ImportScriptSheet(text: $importText) {
                importSource()
            }
        }
        .alert(item: $toastItem) { item in
            Alert(title: Text(item.text), dismissButton: .default(Text("好")))
        }
    }

    // MARK: - 账号

    private var accountCard: some View {
        card(title: "账号", subtitle: "登录态决定能拉到哪些资源") {
            VStack(spacing: 10) {
                accountRow(name: "网易云音乐", enabled: account.hasNetease)
                accountRow(name: "QQ 音乐", enabled: account.hasQQ)
                accountRow(name: "酷狗音乐", enabled: account.hasKugou)
                accountRow(name: "汽水音乐", enabled: account.hasQishui)
                Button {
                    showsNeteaseLogin = true
                } label: {
                    Text("网页登录网易云")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Theme.primaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.cardElevated))
                }
                .buttonStyle(PlainButtonStyle())

                Button {
                    showsAccounts = true
                } label: {
                    Text("管理账号")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Theme.accent))
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
    }

    private func accountRow(name: String, enabled: Bool) -> some View {
        HStack {
            Text(name)
                .font(.system(size: 14))
                .foregroundColor(Theme.primaryText)
            Spacer()
            Text(enabled ? "已登录" : "未登录")
                .font(.system(size: 12))
                .foregroundColor(enabled ? Theme.accent : Theme.tertiaryText)
        }
    }

    // MARK: - 自定义音源

    private var sourceCard: some View {
        card(title: "自定义音源", subtitle: "洛雪（lx-music）脚本协议，JavaScriptCore 承载") {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: $account.preferCustomSource) {
                    Text("优先使用音源解析")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.primaryText)
                }
                .toggleStyle(SwitchToggleStyle(tint: Theme.accent))

                if lxStore.sources.isEmpty {
                    Text("还没有导入音源。点下面按钮，粘贴脚本内容或先复制到剪贴板。")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.secondaryText)
                } else {
                    ForEach(lxStore.sources) { source in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(source.name)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(Theme.primaryText)
                                Text("\(source.author) · \(source.platforms.isEmpty ? "全平台" : source.platforms.joined(separator: "/"))")
                                    .font(.system(size: 11))
                                    .foregroundColor(Theme.tertiaryText)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { source.enabled },
                                set: { _ in lxStore.toggle(source.id) }
                            ))
                            .labelsHidden()
                            .toggleStyle(SwitchToggleStyle(tint: Theme.accent))
                        }
                        .padding(.vertical, 4)
                        Divider().overlay(Theme.hairline)
                    }
                }

                HStack(spacing: 10) {
                    Button {
                        showsImport = true
                    } label: {
                        Text("导入脚本")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.primaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.cardElevated))
                    }
                    .buttonStyle(PlainButtonStyle())

                    Button {
                        importFromClipboard()
                    } label: {
                        Text("从剪贴板导入")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.primaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.cardElevated))
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
    }

    // MARK: - 汽水

    private var qishuiCard: some View {
        card(title: "汽水音乐", subtitle: "粘贴分享文案或链接即可解析") {
            VStack(alignment: .leading, spacing: 10) {

                Button {
                    showsQishuiLogin = true
                } label: {
                    Text("网页登录（含二次验证）")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.primaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.cardElevated))
                }
                .buttonStyle(PlainButtonStyle())

                TextField("https://qishui.douyin.com/... 或分享文案", text: $shareText)
                    .font(.system(size: 13))
                    .foregroundColor(Theme.primaryText)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.cardElevated))

                Button {
                    addQishui()
                } label: {
                    Text("解析并播放")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Theme.accent))
                }
                .buttonStyle(PlainButtonStyle())

                ForEach(qishui.clips) { clip in
                    HStack {
                        Text(clip.title)
                            .font(.system(size: 13))
                            .foregroundColor(Theme.primaryText)
                            .lineLimit(1)
                        Spacer()
                        Button("播放") {
                            let song = Song(
                                id: "qishui-\(clip.id)",
                                title: clip.title,
                                artist: clip.artist,
                                album: "汽水",
                                duration: 0,
                                artworkURL: nil,
                                source: .qishui,
                                sourceID: clip.id
                            )
                            player.play(song: song, in: [song])
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Theme.accent)
                    }
                    .padding(.vertical, 3)
                }
            }
        }
    }

    // MARK: - QQ 音乐

    private var qqCard: some View {
        card(title: "QQ 音乐", subtitle: "收藏、歌单、会员身份（需 Cookie + g_tk）") {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    showsQQLibrary = true
                } label: {
                    Text("打开我的 QQ 音乐库")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Theme.accent))
                }
                .buttonStyle(PlainButtonStyle())
                Text(account.hasQQ ? "已填写 Cookie，可直接读取收藏与歌单" : "先到「管理账号」填入 y.qq.com 的 Cookie")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.tertiaryText)
            }
        }
    }

    // MARK: - 酷狗

    private var kugouCard: some View {
        card(title: "酷狗音乐", subtitle: "歌单 / 云盘 / 历史 / 会员") {
            KugouLibrarySection()
        }
    }

    // MARK: - 关于 / 更新

    private var aboutCard: some View {
        card(title: "关于", subtitle: "版本 \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0")") {
            VStack(alignment: .leading, spacing: 10) {
                if let updateInfo {
                    Text("发现新版本 \(updateInfo.version)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.accent)
                    Text(updateInfo.notes)
                        .font(.system(size: 12))
                        .foregroundColor(Theme.secondaryText)
                        .lineLimit(4)
                }
                Button {
                    checkUpdate()
                } label: {
                    HStack {
                        if isCheckingUpdate { ProgressView().tint(.white) }
                        Text(isCheckingUpdate ? "检查中…" : "检查更新")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Theme.primaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.cardElevated))
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(isCheckingUpdate)
            }
        }
    }

    // MARK: - 通用卡片

    private func card<Content: View>(title: String, subtitle: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(Theme.primaryText)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(Theme.tertiaryText)
            }
            content()
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
    }

    // MARK: - 动作

    private struct ToastItem: Identifiable {
        let id = UUID()
        let text: String
    }

    @State private var toastItem: ToastItem?

    private func show(_ text: String) {
        toastItem = ToastItem(text: text)
    }

    private func importSource() {
        let text = importText
        importText = ""
        guard let source = lxStore.importScript(text) else {
            show("脚本内容太短或不合法")
            return
        }
        show("已导入：\(source.name)")
    }

    private func importFromClipboard() {
        let text = UIPasteboard.general.string ?? ""
        guard let source = lxStore.importScript(text) else {
            show("剪贴板里没有可用的脚本")
            return
        }
        show("已导入：\(source.name)")
    }

    private func addQishui() {
        let provider = QishuiProvider()
        guard let song = provider.song(fromShareText: shareText) else {
            show("没识别出曲目 ID")
            return
        }
        qishui.add(QishuiClip(id: song.sourceID, title: song.title, artist: song.artist, addedAt: Date()))
        shareText = ""
        player.play(song: song, in: [song])
    }

    private func checkUpdate() {
        isCheckingUpdate = true
        Task {
            let release = await UpdateChecker.check()
            await MainActor.run {
                isCheckingUpdate = false
                updateInfo = release
                if release == nil { show("已经是最新版本") }
            }
        }
    }
}

// MARK: - 脚本导入面板

struct ImportScriptSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var text: String
    var onImport: () -> Void

    var body: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 12) {
                Text("粘贴洛雪音源脚本（.js）全文，或在「文件」里复制后从剪贴板导入。")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.secondaryText)
                TextEditor(text: $text)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(Theme.primaryText)
                    .accentColor(Theme.accent)
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.card))
                Spacer()
            }
            .padding(16)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("导入音源")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("导入") {
                        onImport()
                        text = ""
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
