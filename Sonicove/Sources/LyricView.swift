//
//  LyricView.swift
//  Sonicove
//
//  逐字歌词页：大字排版、当前行放大、逐字高亮、流光滑过、随播自动居中滚动。
//

import SwiftUI

struct LyricPlayerView: View {
    @EnvironmentObject private var player: PlayerManager

    private var document: LyricDocument? { player.lyrics }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                flowingBackground

                if let document, !document.isEmpty {
                    Ticker(
                        document: document,
                        time: player.currentTime,
                        width: geo.size.width,
                        height: geo.size.height,
                        onSeek: { line in player.seek(to: line.start) }
                    )
                } else if player.isLyricLoading {
                    ProgressView().tint(.white)
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "quote.bubble")
                            .font(.system(size: 26))
                            .foregroundColor(.white.opacity(0.35))
                        Text("这首歌还没有逐字歌词")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white.opacity(0.55))
                    }
                }
            }
        }
    }

    /// 流光背景：跟随播放进度缓慢旋转的双色光斑。
    private var flowingBackground: some View {
        let progress = player.progress
        let seed = player.currentSong?.id ?? "sonicove"
        return ZStack {
            Theme.background
            Circle()
                .fill(Theme.gradient(for: seed))
                .frame(width: 420, height: 420)
                .blur(radius: 120)
                .opacity(0.55)
                .offset(x: CGFloat(sin(progress * .pi * 2)) * 90,
                        y: CGFloat(cos(progress * .pi * 2)) * 60 - 40)
            Circle()
                .fill(Theme.accent.opacity(0.35))
                .frame(width: 300, height: 300)
                .blur(radius: 100)
                .offset(x: CGFloat(cos(progress * .pi * 2)) * 110,
                        y: CGFloat(sin(progress * .pi * 2)) * 70 + 120)
        }
        .animation(.easeInOut(duration: 1.2), value: progress)
    }
}

// MARK: - 滚动歌词

private struct Ticker: View {
    let document: LyricDocument
    let time: TimeInterval
    let width: CGFloat
    let height: CGFloat
    let onSeek: (LyricLine) -> Void

    private var activeIndex: Int? { document.index(at: time) }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 20) {
                    Color.clear.frame(height: height * 0.32)

                    ForEach(document.lines) { line in
                        LyricLineView(
                            line: line,
                            isActive: line.id == activeIndex,
                            isPast: (activeIndex ?? -1) > line.id,
                            time: time
                        )
                        .id(line.id)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { onSeek(line) }
                    }

                    Color.clear.frame(height: height * 0.55)
                }
                .padding(.horizontal, 28)
            }
            .onChange(of: activeIndex) { newValue in
                guard let newValue else { return }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) {
                    proxy.scrollTo(newValue, anchor: .center)
                }
            }
            // 首帧就位
            .onAppear {
                if let index = activeIndex {
                    proxy.scrollTo(index, anchor: .center)
                }
            }
        }
        .mask(
            LinearGradient(
                colors: [.clear, .white, .white, .clear],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }
}

// MARK: - 单行

private struct LyricLineView: View {
    let line: LyricLine
    let isActive: Bool
    let isPast: Bool
    let time: TimeInterval

    private var fontSize: CGFloat { isActive ? 26 : 21 }

    var body: some View {
        Group {
            if isActive, !line.words.isEmpty {
                wordByWord
            } else {
                Text(line.text)
                    .font(.system(size: fontSize, weight: isActive ? .bold : .semibold))
                    .foregroundColor(color)
            }
        }
        .scaleEffect(isActive ? 1 : 0.97, anchor: .leading)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: isActive)
    }

    private var color: Color {
        if isActive { return .white }
        return isPast ? .white.opacity(0.30) : .white.opacity(0.42)
    }

    /// 逐字高亮：每个字的亮色按它自己的时间片推进。
    private var wordByWord: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            ForEach(line.words.indices, id: \.self) { index in
                let word = line.words[index]
                Text(word.text)
                    .font(.system(size: fontSize, weight: .bold))
                    .foregroundColor(.white)
                    .opacity(highlightOpacity(for: word))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func highlightOpacity(for word: LyricWord) -> Double {
        if time >= word.end { return 1.0 }
        if time <= word.start { return 0.38 }
        let span = max(word.end - word.start, 0.001)
        let ratio = (time - word.start) / span
        // 0.38 → 1.0 之间渐变，产生「一个字一个字亮起来」的效果
        return 0.38 + 0.62 * min(1, max(0, ratio))
    }
}

// MARK: - 歌词入口（播放页右上角切换）

struct LyricToggleButton: View {
    @Binding var showsLyrics: Bool

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) {
                showsLyrics.toggle()
            }
        } label: {
            Image(systemName: showsLyrics ? "text.quote" : "quote.bubble")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Color.white.opacity(0.10)))
        }
        .buttonStyle(PlainButtonStyle())
    }
}
