//
//  Theme.swift
//  Sonicove
//
//  Apple Music 视觉体系：纯黑背景、超大圆角封面、红色强调色、
//  行间无分隔线的大标题列表。
//

import SwiftUI
import UIKit

enum Theme {
    /// Apple Music 的品牌红（iOS 15 上独立取值，避免 API 差异）。
    static let accent = Color(red: 0.98, green: 0.24, blue: 0.32)
    static let accentSoft = Color(red: 0.98, green: 0.24, blue: 0.32).opacity(0.16)

    static let background = Color(red: 0.04, green: 0.04, blue: 0.05)
    static let card = Color(red: 0.11, green: 0.11, blue: 0.12)
    static let cardElevated = Color(red: 0.15, green: 0.15, blue: 0.17)
    static let hairline = Color.white.opacity(0.08)

    static let primaryText = Color.white
    static let secondaryText = Color.white.opacity(0.62)
    static let tertiaryText = Color.white.opacity(0.42)

    static let cornerSmall: CGFloat = 8
    static let cornerMedium: CGFloat = 12
    static let cornerLarge: CGFloat = 18
    static let cornerArtwork: CGFloat = 6

    /// 把十六进制字符串转成颜色，供接口返回的品牌色使用。
    static func color(hex: String) -> Color {
        var value = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        if value.count == 3 {
            value = value.map { "\($0)\($0)" }.joined()
        }
        guard value.count == 6, let int = UInt64(value, radix: 16) else {
            return accent
        }
        let r = Double((int & 0xFF0000) >> 16) / 255
        let g = Double((int & 0x00FF00) >> 8) / 255
        let b = Double(int & 0x0000FF) / 255
        return Color(red: r, green: g, blue: b)
    }

    /// 根据歌曲 id 生成稳定的渐变色，用于没有真实封面时的占位图。
    static func gradient(for seed: String) -> LinearGradient {
        let palette: [(Double, Double, Double)] = [
            (0.98, 0.24, 0.32), (0.55, 0.32, 0.94), (0.20, 0.62, 0.98),
            (0.98, 0.52, 0.20), (0.20, 0.78, 0.62), (0.92, 0.28, 0.72)
        ]
        var hash: UInt64 = 5381
        for scalar in seed.unicodeScalars {
            hash = (hash &* 33) &+ UInt64(scalar.value)
        }
        let first = palette[Int(hash % UInt64(palette.count))]
        let second = palette[Int((hash / 7) % UInt64(palette.count))]
        return LinearGradient(
            gradient: Gradient(colors: [
                Color(red: first.0, green: first.1, blue: first.2),
                Color(red: second.0, green: second.1, blue: second.2)
            ]),
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func configureAppearance() {
        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = UIColor(red: 0.04, green: 0.04, blue: 0.05, alpha: 1)
        nav.titleTextAttributes = [.foregroundColor: UIColor.white]
        nav.largeTitleTextAttributes = [
            .foregroundColor: UIColor.white,
            .font: UIFont.systemFont(ofSize: 34, weight: .bold)
        ]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav

        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = UIColor(red: 0.07, green: 0.07, blue: 0.08, alpha: 0.96)
        tab.stackedLayoutAppearance.normal.iconColor = UIColor.white.withAlphaComponent(0.45)
        tab.stackedLayoutAppearance.normal.titleTextAttributes = [
            .foregroundColor: UIColor.white.withAlphaComponent(0.45)
        ]
        tab.stackedLayoutAppearance.selected.iconColor = UIColor(red: 0.98, green: 0.24, blue: 0.32, alpha: 1)
        tab.stackedLayoutAppearance.selected.titleTextAttributes = [
            .foregroundColor: UIColor(red: 0.98, green: 0.24, blue: 0.32, alpha: 1)
        ]
        UITabBar.appearance().standardAppearance = tab
        if #available(iOS 15.0, *) {
            UITabBar.appearance().scrollEdgeAppearance = tab
        }
    }
}