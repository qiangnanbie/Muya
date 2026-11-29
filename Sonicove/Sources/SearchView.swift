//
//  SearchView.swift
//  Sonicove
//
//  聚合搜索：一个关键词同时打所有已启用平台，结果按平台分组。
//

import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var providers: ProviderRegistry
    @EnvironmentObject private var player: PlayerManager

    @State private var keyword = ""
    @State private var isSearching = false
    @State private var grouped: [SearchBucket] = []
    @State private var recentKeywords: [String] = UserDefaults.standard.stringArray(forKey: "muya.search.history") ?? []
    @State private var hasSearched = false

    private let hotKeywords = ["周杰伦", "Lofi", "深夜", "Taylor Swift", "Tokyo", "纯音乐"]

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("搜索")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundColor(Theme.primaryText)
                        .padding(.top, 8)

                    searchField

                    if isSearching {
                        searchingPlaceholder
                    } else if !grouped.isEmpty {
                        results
                    } else if hasSearched {
                        noResults
                    } else {
                        discovery
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 100)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    // MARK: - 搜索框

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(Theme.secondaryText)
            TextField("艺人、歌曲或专辑", text: $keyword)
                .font(.system(size: 16))
                .foregroundColor(Theme.primaryText)
                .accentColor(Theme.accent)
                .submitLabel(.search)
                .onSubmit { performSearch() }
            if !keyword.isEmpty {
                Button {
                    keyword = ""
                    grouped = []
                    hasSearched = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(Theme.tertiaryText)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.cardElevated)
        )
    }

    // MARK: - 结果

    private var results: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text("全部结果")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(Theme.primaryText)
                Spacer()
                Text("\(grouped.reduce(0) { $0 + $1.songs.count }) 首")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.secondaryText)
            }

            ForEach(grouped) { bucket in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: bucket.source.iconName)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(bucket.source.tint)
                        Text(bucket.source.displayName)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(Theme.primaryText)
                        Spacer()
                        Button("播放全部") {
                            if let first = bucket.songs.first {
                                player.play(song: first, in: bucket.songs)
                            }
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Theme.accent)
                    }

                    VStack(spacing: 0) {
                        ForEach(bucket.songs.indices, id: \.self) { index in
                            SongRow(song: bucket.songs[index], showsArtwork: true, context: bucket.songs)
                            if index != bucket.songs.count - 1 {
                                Divider().overlay(Theme.hairline)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: Theme.cornerMedium, style: .continuous)
                            .fill(Theme.card)
                    )
                }
            }
        }
    }

    private var searchingPlaceholder: some View {
        VStack(spacing: 14) {
            ProgressView().progressViewStyle(.circular).tint(Theme.accent)
            Text("正在并发搜索所有平台…")
                .font(.system(size: 13))
                .foregroundColor(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    private var noResults: some View {
        VStack(spacing: 10) {
            Image(systemName: "music.note.list")
                .font(.system(size: 30))
                .foregroundColor(Theme.tertiaryText)
            Text("没有找到「\(keyword)」")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Theme.primaryText)
            Text("试试换关键词，或在资料库里多开一个平台")
                .font(.system(size: 12))
                .foregroundColor(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    // MARK: - 发现

    private var discovery: some View {
        VStack(alignment: .leading, spacing: 26) {
            if !recentKeywords.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("最近搜索")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(Theme.primaryText)
                        Spacer()
                        Button("清除") {
                            recentKeywords = []
                            UserDefaults.standard.set([], forKey: "muya.search.history")
                        }
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.accent)
                    }
                    VStack(spacing: 0) {
                        ForEach(recentKeywords, id: \.self) { word in
                            Button {
                                keyword = word
                                performSearch()
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "clock.arrow.circlepath")
                                        .foregroundColor(Theme.tertiaryText)
                                        .font(.system(size: 13))
                                    Text(word)
                                        .font(.system(size: 15))
                                        .foregroundColor(Theme.primaryText)
                                    Spacer()
                                    Image(systemName: "arrow.up.left")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(Theme.tertiaryText)
                                }
                                .padding(.vertical, 11)
                            }
                            .buttonStyle(PlainButtonStyle())
                            if word != recentKeywords.last {
                                Divider().overlay(Theme.hairline)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .background(
                        RoundedRectangle(cornerRadius: Theme.cornerMedium, style: .continuous)
                            .fill(Theme.card)
                    )
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("热门搜索")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(Theme.primaryText)
                FlowChips(items: hotKeywords) { word in
                    keyword = word
                    performSearch()
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("按平台浏览")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(Theme.primaryText)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(MusicSource.allCases.filter { $0 != .local }) { source in
                        let enabled = providers.enabledSources.contains(source)
                        HStack(spacing: 10) {
                            Image(systemName: source.iconName)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(source.tint))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(source.shortName)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Theme.primaryText)
                                Text(enabled ? "已启用" : "未启用")
                                    .font(.system(size: 11))
                                    .foregroundColor(enabled ? Theme.secondaryText : Theme.tertiaryText)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                                .fill(Theme.card)
                        )
                        .opacity(enabled ? 1 : 0.55)
                    }
                }
            }
        }
    }

    // MARK: - 搜索

    private func performSearch() {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        remember(trimmed)
        isSearching = true
        hasSearched = true
        grouped = []
        Task {
            let result = await providers.searchAll(keyword: trimmed)
            await MainActor.run {
                var buckets: [SearchBucket] = []
                for source in MusicSource.allCases {
                    let songs = result.songs.filter { $0.source == source }
                    if !songs.isEmpty {
                        buckets.append(SearchBucket(source: source, songs: songs))
                    }
                }
                grouped = buckets
                isSearching = false
            }
        }
    }

    private func remember(_ word: String) {
        recentKeywords.removeAll { $0 == word }
        recentKeywords.insert(word, at: 0)
        if recentKeywords.count > 8 {
            recentKeywords = Array(recentKeywords.prefix(8))
        }
        UserDefaults.standard.set(recentKeywords, forKey: "muya.search.history")
    }
}

// MARK: - 标签流

struct FlowChips: View {
    let items: [String]
    var onTap: (String) -> Void

    private let columns = [GridItem(.adaptive(minimum: 92), spacing: 10)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
            ForEach(items, id: \.self) { item in
                Button {
                    onTap(item)
                } label: {
                    Text(item)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.primaryText)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(Theme.cardElevated)
                        )
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
    }
}

// MARK: - 分组结果

struct SearchBucket: Identifiable {
    let source: MusicSource
    let songs: [Song]

    var id: String { source.rawValue }
}
