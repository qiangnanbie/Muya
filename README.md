# Muya

Apple Music 风格的 SwiftUI 聚合音乐播放器。当前版本 **0.1.0（UI 骨架）**。

## 这一版做了什么

- **三栏结构**：主页 / 搜索 / 资料库，底部常驻迷你播放条 + 全屏播放页。
- **Apple Music 视觉**：纯黑背景、品牌红强调色、超大圆角封面、横滑大卡片、
  无分隔线的曲目列表、随滚动的封面详情页、播放页大封面随播放状态轻微缩放。
- **聚合层已经搭好**：`MusicProvider` 协议 + `ProviderRegistry` 并发调度。
  主页会并发拉取所有已启用平台的推荐流，搜索结果按平台分组、并排展示。
- **可用播放链路**：`AVPlayer` + 队列 + 上一首/下一首 + 随机 + 单曲循环 +
  拖拽进度 + 后台播放 + 锁屏/控制中心远程控制。
- **本地资料库**：喜欢、最近播放、自建歌单、导入本地音频（文件 App 拖进 Documents）。
- **离线可跑**：内置 `DemoCatalog` + 合成音，没网也能把整套交互点一遍。

## 目录

```
Muya/
├── MuyaApp.swift          App 入口 + 根视图（Tab + 播放条）
├── Theme.swift            视觉体系（颜色、圆角、导航/标签栏外观）
├── Models.swift           MusicSource / Song / Playlist / HomeSection
├── Providers.swift        MusicProvider 协议 + 注册表 + 演示 & 本地 provider
├── DemoCatalog.swift      内置演示曲库 + 合成音频生成
├── PlayerManager.swift    播放核心（AVPlayer、队列、后台、远程控制）
├── LibraryStore.swift     资料库持久化（UserDefaults）+ 本地文件扫描
├── HomeView.swift         主页
├── SearchView.swift       聚合搜索
├── LibraryView.swift      资料库
├── PlaylistDetailView.swift  歌单/专辑详情（沉浸式大封面）
├── FullPlayerView.swift   全屏播放页 + 播放队列
├── PlaybackBar.swift      迷你播放条
├── SongRow.swift          曲目行 / 卡片 / 分区标题
└── ArtworkView.swift      封面（异步加载 + 渐变占位）+ 来源徽标
```

## 接真实平台

每个平台实现一个 `MusicProvider`，然后在 `ProviderRegistry.init()` 里替换掉
对应的 `MockProvider` 即可，UI 一行都不用改：

```swift
final class NetEaseProvider: MusicProvider {
    let source: MusicSource = .netease
    var isEnabled = true
    var supportsHomeFeed = true

    func homeFeed() async throws -> [HomeSection] { ... }
    func search(keyword: String, page: Int) async throws -> SearchResult { ... }
    func resolveStreamURL(for song: Song) async throws -> URL { ... }
}
```

> `resolveStreamURL` 是唯一出口：返回什么，播放器就播什么（直链、本地文件、
> 甚至是离线缓存路径都行）。

## 构建

本仓库没有内置 Xcode 工程，靠 XcodeGen + GitHub Actions 出包：

```bash
xcodegen generate   # 本地（需要 macOS）
open Muya.xcodeproj
```

CI 见 `.github/workflows/build-unsigned-ipa.yml`，push 到 `main` 后产出
`Muya-unsigned.ipa`（未签名，用爱思/AltStore 等自签安装）。

版本号改 `project.yml` 里的 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`。

## 已知边界

- 演示音源是**合成正弦音**，只为验证播放链路；接真实接口后删掉 `DemoCatalog`。
- 歌词、下载、CarPlay、iPad 分栏还没做。
- 部署目标 iOS 15，新系统 API 一律带 `#available` 判断。
