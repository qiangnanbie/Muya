//
//  WebLogin.swift
//  Sonicove
//
//  内置网页登录：汽水音乐需要短信/扫码二次验证，用 WKWebView 走官方页面，
//  登录完成后抓 Cookie / token 回填到账号中心。
//

import SwiftUI
import WebKit

struct WebLoginView: UIViewRepresentable {
    let url: URL
    var cookiePattern: String
    var onSuccess: (String) -> Void
    var onCancel: () -> Void

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(cookiePattern: cookiePattern, onSuccess: onSuccess)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let cookiePattern: String
        private let onSuccess: (String) -> Void

        init(cookiePattern: String, onSuccess: @escaping (String) -> Void) {
            self.cookiePattern = cookiePattern
            self.onSuccess = onSuccess
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            harvest(from: webView)
        }

        private func harvest(from webView: WKWebView) {
            WKWebsiteDataStore.default().httpCookieStore.getAllCookies { [weak self] cookies in
                guard let self else { return }
                let filtered = cookies.filter { self.cookiePattern.isEmpty || $0.name.contains(self.cookiePattern) }
                guard !filtered.isEmpty else { return }
                let cookieHeader = filtered.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
                DispatchQueue.main.async {
                    self.onSuccess(cookieHeader)
                }
            }
        }
    }
}

/// 带导航栏的登录容器
struct LoginSheet: View {
    let title: String
    let url: URL
    let cookiePattern: String
    var onFinish: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var captured: String?

    var body: some View {
        NavigationView {
            ZStack {
                WebLoginView(url: url, cookiePattern: cookiePattern, onSuccess: { cookie in
                    captured = cookie
                }, onCancel: { dismiss() })

                if let captured {
                    VStack(spacing: 12) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 40))
                            .foregroundColor(Theme.accent)
                        Text("已获取登录态")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white)
                        Text(captured)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.white.opacity(0.6))
                            .lineLimit(3)
                            .padding(.horizontal, 24)
                        Button("使用这个登录态") {
                            onFinish(captured)
                            dismiss()
                        }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Theme.accent))
                    }
                    .padding(20)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") {
                        if let captured { onFinish(captured) }
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
