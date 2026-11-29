//
//  LucideIcons.swift
//  Sonicove
//
//  Lucide 风格的线性图标集（24×24 网格、圆头描边），用 Canvas 直接绘制，
//  不依赖图片资源，任意尺寸都清楚。
//

import SwiftUI

struct LucideIcon: View {
    let name: String
    var size: CGFloat = 22
    var lineWidth: CGFloat = 2
    var color: Color = .white

    var body: some View {
        Canvas { context, canvasSize in
            let scale = min(canvasSize.width, canvasSize.height) / 24
            context.scaleBy(x: scale, y: scale)
            let path = LucidePath.path(for: name)
            context.stroke(
                path,
                with: .color(color),
                style: StrokeStyle(lineWidth: lineWidth / max(scale, 0.01), lineCap: .round, lineJoin: .round)
            )
            if let fill = LucidePath.fill(for: name) {
                context.fill(fill, with: .color(color))
            }
        }
        .frame(width: size, height: size)
    }
}

enum LucidePath {
    static func path(for name: String) -> Path {
        var p = Path()
        let key = name == "heart-filled" ? "heart" : name
        switch key {
        case "play":
            p.move(to: CGPoint(x: 7, y: 4))
            p.addLine(to: CGPoint(x: 20, y: 12))
            p.addLine(to: CGPoint(x: 7, y: 20))
            p.closeSubpath()
        case "pause":
            p.move(to: CGPoint(x: 8, y: 4)); p.addLine(to: CGPoint(x: 8, y: 20))
            p.move(to: CGPoint(x: 16, y: 4)); p.addLine(to: CGPoint(x: 16, y: 20))
        case "skip-forward":
            p.move(to: CGPoint(x: 5, y: 4)); p.addLine(to: CGPoint(x: 15, y: 12))
            p.addLine(to: CGPoint(x: 5, y: 20)); p.closeSubpath()
            p.move(to: CGPoint(x: 19, y: 4)); p.addLine(to: CGPoint(x: 19, y: 20))
        case "skip-back":
            p.move(to: CGPoint(x: 19, y: 4)); p.addLine(to: CGPoint(x: 9, y: 12))
            p.addLine(to: CGPoint(x: 19, y: 20)); p.closeSubpath()
            p.move(to: CGPoint(x: 5, y: 4)); p.addLine(to: CGPoint(x: 5, y: 20))
        case "heart":
            p.move(to: CGPoint(x: 12, y: 20))
            p.addCurve(to: CGPoint(x: 3, y: 9), control1: CGPoint(x: 8, y: 16), control2: CGPoint(x: 3, y: 13))
            p.addCurve(to: CGPoint(x: 12, y: 6), control1: CGPoint(x: 3, y: 4), control2: CGPoint(x: 9, y: 3))
            p.addCurve(to: CGPoint(x: 21, y: 9), control1: CGPoint(x: 15, y: 3), control2: CGPoint(x: 21, y: 4))
            p.addCurve(to: CGPoint(x: 12, y: 20), control1: CGPoint(x: 21, y: 13), control2: CGPoint(x: 16, y: 16))
        case "shuffle":
            p.move(to: CGPoint(x: 3, y: 6)); p.addLine(to: CGPoint(x: 7, y: 6)); p.addLine(to: CGPoint(x: 17, y: 18)); p.addLine(to: CGPoint(x: 21, y: 18))
            p.move(to: CGPoint(x: 3, y: 18)); p.addLine(to: CGPoint(x: 7, y: 18)); p.addLine(to: CGPoint(x: 10, y: 14))
            p.move(to: CGPoint(x: 14, y: 10)); p.addLine(to: CGPoint(x: 17, y: 6)); p.addLine(to: CGPoint(x: 21, y: 6))
        case "repeat":
            p.move(to: CGPoint(x: 17, y: 3)); p.addLine(to: CGPoint(x: 20, y: 6)); p.addLine(to: CGPoint(x: 17, y: 9))
            p.move(to: CGPoint(x: 20, y: 6)); p.addLine(to: CGPoint(x: 7, y: 6))
            p.move(to: CGPoint(x: 7, y: 21)); p.addLine(to: CGPoint(x: 4, y: 18)); p.addLine(to: CGPoint(x: 7, y: 15))
            p.move(to: CGPoint(x: 4, y: 18)); p.addLine(to: CGPoint(x: 17, y: 18))
        case "repeat-1":
            p.move(to: CGPoint(x: 17, y: 3)); p.addLine(to: CGPoint(x: 20, y: 6)); p.addLine(to: CGPoint(x: 17, y: 9))
            p.move(to: CGPoint(x: 20, y: 6)); p.addLine(to: CGPoint(x: 7, y: 6))
            p.move(to: CGPoint(x: 7, y: 21)); p.addLine(to: CGPoint(x: 4, y: 18)); p.addLine(to: CGPoint(x: 7, y: 15))
            p.move(to: CGPoint(x: 4, y: 18)); p.addLine(to: CGPoint(x: 17, y: 18))
            p.move(to: CGPoint(x: 12, y: 10)); p.addLine(to: CGPoint(x: 12, y: 14))
        case "list-music":
            p.move(to: CGPoint(x: 3, y: 6)); p.addLine(to: CGPoint(x: 17, y: 6))
            p.move(to: CGPoint(x: 3, y: 12)); p.addLine(to: CGPoint(x: 14, y: 12))
            p.move(to: CGPoint(x: 3, y: 18)); p.addLine(to: CGPoint(x: 11, y: 18))
            p.addEllipse(in: CGRect(x: 17, y: 15, width: 4, height: 4))
        case "search":
            p.addEllipse(in: CGRect(x: 4, y: 4, width: 13, height: 13))
            p.move(to: CGPoint(x: 16, y: 16)); p.addLine(to: CGPoint(x: 21, y: 21))
        case "home":
            p.move(to: CGPoint(x: 3, y: 10)); p.addLine(to: CGPoint(x: 12, y: 3)); p.addLine(to: CGPoint(x: 21, y: 10))
            p.move(to: CGPoint(x: 5, y: 10)); p.addLine(to: CGPoint(x: 5, y: 20)); p.addLine(to: CGPoint(x: 19, y: 20)); p.addLine(to: CGPoint(x: 19, y: 10))
            p.move(to: CGPoint(x: 10, y: 20)); p.addLine(to: CGPoint(x: 10, y: 14)); p.addLine(to: CGPoint(x: 14, y: 14)); p.addLine(to: CGPoint(x: 14, y: 20))
        case "library":
            p.addRoundedRect(in: CGRect(x: 3, y: 3, width: 18, height: 18), cornerSize: CGSize(width: 3, height: 3))
            p.move(to: CGPoint(x: 9, y: 8)); p.addLine(to: CGPoint(x: 9, y: 16))
            p.move(to: CGPoint(x: 15, y: 8)); p.addLine(to: CGPoint(x: 15, y: 16))
        case "settings":
            p.addEllipse(in: CGRect(x: 9, y: 9, width: 6, height: 6))
            p.move(to: CGPoint(x: 12, y: 2)); p.addLine(to: CGPoint(x: 12, y: 5))
            p.move(to: CGPoint(x: 12, y: 19)); p.addLine(to: CGPoint(x: 12, y: 22))
            p.move(to: CGPoint(x: 2, y: 12)); p.addLine(to: CGPoint(x: 5, y: 12))
            p.move(to: CGPoint(x: 19, y: 12)); p.addLine(to: CGPoint(x: 22, y: 12))
        case "chevron-down":
            p.move(to: CGPoint(x: 6, y: 9)); p.addLine(to: CGPoint(x: 12, y: 15)); p.addLine(to: CGPoint(x: 18, y: 9))
        case "download":
            p.move(to: CGPoint(x: 12, y: 3)); p.addLine(to: CGPoint(x: 12, y: 15))
            p.move(to: CGPoint(x: 7, y: 10)); p.addLine(to: CGPoint(x: 12, y: 15)); p.addLine(to: CGPoint(x: 17, y: 10))
            p.move(to: CGPoint(x: 4, y: 20)); p.addLine(to: CGPoint(x: 20, y: 20))
        case "cloud":
            p.addEllipse(in: CGRect(x: 6, y: 10, width: 12, height: 9))
            p.move(to: CGPoint(x: 6, y: 15)); p.addCurve(to: CGPoint(x: 9, y: 8), control1: CGPoint(x: 3, y: 14), control2: CGPoint(x: 5, y: 8))
            p.addCurve(to: CGPoint(x: 16, y: 11), control1: CGPoint(x: 13, y: 8), control2: CGPoint(x: 16, y: 9))
        case "user":
            p.addEllipse(in: CGRect(x: 8, y: 3, width: 8, height: 8))
            p.move(to: CGPoint(x: 4, y: 21))
            p.addCurve(to: CGPoint(x: 20, y: 21), control1: CGPoint(x: 6, y: 14), control2: CGPoint(x: 18, y: 14))
        case "mic":
            p.addRoundedRect(in: CGRect(x: 9, y: 2, width: 6, height: 12), cornerSize: CGSize(width: 3, height: 3))
            p.move(to: CGPoint(x: 5, y: 11)); p.addCurve(to: CGPoint(x: 19, y: 11), control1: CGPoint(x: 7, y: 18), control2: CGPoint(x: 17, y: 18))
            p.move(to: CGPoint(x: 12, y: 19)); p.addLine(to: CGPoint(x: 12, y: 22))
        default:
            p.addEllipse(in: CGRect(x: 8, y: 8, width: 8, height: 8))
        }
        return p
    }

    static func fill(for name: String) -> Path? {
        switch name {
        case "play":
            var p = Path()
            p.move(to: CGPoint(x: 7, y: 4))
            p.addLine(to: CGPoint(x: 20, y: 12))
            p.addLine(to: CGPoint(x: 7, y: 20))
            p.closeSubpath()
            return p
        case "heart-filled":
            return path(for: "heart")
        default:
            return nil
        }
    }
}
