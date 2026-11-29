# 更新日志

## 1.1.0

一次性接入多平台与音源体系。

- **汽水音乐**：分享文案解析 track_id、`luna/h5/track` 取流、`play_auth`
  明文/Base64/AES-ECB·CBC 三路解密、「我的汽水」本地列表。
- **洛雪音源宿主**：JavaScriptCore 承载 lx 脚本协议（on/send/request/crypto），
  支持 musicUrl 与 search，可在接入页粘贴导入或从剪贴板导入，逐条开关。
- **账号中心**：网易云 / QQ / 酷狗 / 汽水 Cookie 与 Token 集中管理。
- **听歌上报**：播放满 30 秒向网易云 `feedback/weblog` 上报。
- **歌词聚合**：当前平台无歌词时按歌名跨平台回捞。
- **QQ 收藏、酷狗云盘 / 历史 / 会员**：接口已实现，需登录态。
- **更新检查**：对比 GitHub Release 版本号。
- 新增「接入与音源」页，资料库底部入口进入。

## 1.0.0

改名 Sonicove，图标替换，逐字歌词引擎，网易云 / QQ / 酷狗真实接口。

## 0.1.0

Apple Music 风格三栏 UI + 聚合层 + 离线演示曲库。
