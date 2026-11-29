//
//  SonicoveApp.swift
//  Sonicove
//
//  聚合音乐播放器 —— Apple Music 风格的 SwiftUI 前端。
//

import SwiftUI

@main
struct SonicoveApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(PlayerManager.shared)
                .environmentObject(LibraryStore.shared)
                .environmentObject(ProviderRegistry.shared)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var player: PlayerManager

    var body: some View {
        ZStack {
            TabView {
                HomeView()
                    .playerBarInset()
                    .tabItem { Label("主页", systemImage: "house.fill") }

                SearchView()
                    .playerBarInset()
                    .tabItem { Label("搜索", systemImage: "magnifyingglass") }

                LibraryView()
                    .playerBarInset()
                    .tabItem { Label("资料库", systemImage: "square.stack.fill") }
            }
            .accentColor(Theme.accent)

            if player.isShowingFullPlayer {
                FullPlayerView()
                    .transition(.move(edge: .bottom))
                    .zIndex(10)
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: player.isShowingFullPlayer)
        .onAppear {
            Theme.configureAppearance()
            player.restoreLastPlayed()
        }
    }
}

// MARK: - 迷你播放条挂载

extension View {
    /// 把迷你播放条钉在每个 Tab 内容的底部（位于标签栏之上）。
    func playerBarInset() -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            PlaybackBar()
        }
    }
}