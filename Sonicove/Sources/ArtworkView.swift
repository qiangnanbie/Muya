//
//  ArtworkView.swift
//  Sonicove
//
//  封面组件：异步加载 + 渐变占位 + 圆角 + 可选阴影。
//

import SwiftUI
import Combine

struct ArtworkView: View {
    let url: URL?
    let seed: String
    var corner: CGFloat = Theme.cornerArtwork
    var showsShadow: Bool = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let remote = url {
                    AsyncImage(url: remote) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                        default:
                            placeholder
                        }
                    }
                } else {
                    placeholder
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.5)
        )
        .shadow(color: Color.black.opacity(showsShadow ? 0.45 : 0), radius: showsShadow ? 18 : 0, x: 0, y: showsShadow ? 10 : 0)
    }

    private var placeholder: some View {
        ZStack {
            Theme.gradient(for: seed)
            Image(systemName: "music.note")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white.opacity(0.65))
        }
    }
}

/// Apple Music 风格的来源小徽标（平台名 + 品牌色）。
struct SourceBadge: View {
    let source: MusicSource
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: source.iconName)
                .font(.system(size: compact ? 7 : 8, weight: .bold))
            Text(compact ? source.shortName : source.displayName)
                .font(.system(size: compact ? 9 : 10, weight: .semibold))
        }
        .foregroundColor(.white.opacity(0.9))
        .padding(.horizontal, compact ? 4 : 6)
        .padding(.vertical, compact ? 1.5 : 2.5)
        .background(
            Capsule(style: .continuous)
                .fill(source.tint.opacity(0.85))
        )
    }
}