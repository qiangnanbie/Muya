# Sonicove

Apple Music 风格的 SwiftUI 聚合音乐播放器。当前版本 **1.0.0**。

## 能力

| 模块 | 状态 | 关键文件 |
|---|---|---|
| 逐字歌词（LRC / ELRC / QRC / KRC / YRC） | 完成 | `LyricKit.swift`、`LyricView.swift` |
| 网易云 搜索 / 榜单 / 歌词 / 播放 | 完成 | `Platforms.swift` |
| QQ 音乐 搜索 / QRC 歌词 / vkey | 完成 | `Platforms.swift` |
| 酷狗 搜索 / KRC 歌词 / 播放 | 完成 | `Platforms.swift` |
| 汽水音乐 解析 / 解密 / 播放 | 完成 | `QishuiProvider.swift` |
| 洛雪自定义音源（JavaScriptCore 宿主） | 完成 | `LXScriptHost.swift` |
| 账号与 Cookie 中心 | 完成 | `AccountStore.swift` |
| 听歌记录上报（网易云） | 完成 | `Services.swift` |
| 歌词跨平台聚合 | 完成 | `Services.swift` |
| QQ 收藏 / 酷狗云盘·历史·会员 | 接口已接，需登录态 | `Services.swift` |
| 更新检查（iOS 侧替代 Sparkle） | 完成 | `Services.swift` |
| 接入页 UI | 完成 | `IntegrationsView.swift` |

## 音源脚本协议支持

`lx.on` / `lx.send` / `lx.request`（同步阻塞实现）/ `lx.utils.crypto.md5` /
`lx.utils.crypto.randomBytes` / `lx.EVENT_NAMES` / `lx.env`。
支持 `musicUrl` 与 `search` 两类 action，脚本可把解析结果直接交给播放器。

## 构建

```bash
xcodegen generate
xcodebuild -scheme Sonicove -sdk iphoneos CODE_SIGNING_ALLOWED=NO build
```

CI：push 到 `main` 自动出 `Sonicove-unsigned.ipa`。
