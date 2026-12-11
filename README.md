# 哔哩轻 · BiliNano

[![Build](https://github.com/Pedrol1908/Bilibili/actions/workflows/build.yml/badge.svg)](https://github.com/Pedrol1908/Bilibili/actions/workflows/build.yml)

用 SwiftUI 重写哔哩哔哩的「看视频」主链路：**首页信息流 → 视频详情 → DASH 播放 → 弹幕 → 搜索 / 番剧 / 动态 / 我的**。

- 纯原生：SwiftUI + AVFoundation + CryptoKit，**零第三方依赖**
- 24 个 Swift 文件，约 2.3k 行；工程可直接打开编译
- 体量目标：Release 的 .app ≤ 4 MB，IPA ≤ 3 MB（原 Android 包 244.6 MB、iOS 包 745 MB）

## 已实现

| 模块 | 说明 |
| --- | --- |
| 首页 | 推荐 / 热门 / 排行 三频道，下拉刷新，卡片式布局 |
| 播放 | playurl 取 DASH，音视频双流同步播放；durl 单文件兜底 |
| 弹幕 | 拉取 seg.so（protobuf）→ 自写 varint 解析 → 轨道调度 → Canvas 渲染 |
| 搜索 | wbi 签名（w_rid），视频搜索结果 |
| 番剧 | pgc 索引列表 |
| 动态 | 空间动态（需登录） |
| 我的 | 扫码登录、观看历史、收藏夹（可进内容页）、私信、离线缓存、设置 |
| 直播 | 分区列表、HLS 播放、WebSocket 弹幕（zlib 解包） |
| 私信 | 会话列表、聊天记录、发送文本 |
| 离线 | 视频+音频双流下载、进度、本地播放、删除 |
| 投屏/画中画 | AirPlay 路由按钮 + AVPictureInPictureController |
| 基础设施 | 统一请求层、appkey/appsec 签名、wbi 签名、Cookie 持久化、图片内存+磁盘缓存 |

## 目录

~~~
BiliNano/
├─ BiliNano.xcodeproj/        已生成，双击即可打开
├─ project.yml                XcodeGen 描述（可选）
├─ Tools/gen_xcodeproj.py     从 Sources/ 重新生成工程
├─ Sources/
│  ├─ App/                    入口、全局会话、Tab 容器
│  ├─ Core/
│  │  ├─ Network/             请求层、签名、Cookie、接口封装
│  │  ├─ Models/              Codable 数据模型
│  │  ├─ Danmaku/             protobuf 解析 + 弹幕调度 + Canvas
│  │  ├─ Image/               轻量图片缓存
│  │  └─ Support/             主题、设置
│  └─ Features/               Home / Player / Search / Bangumi / Dynamic / Mine / Login / Settings
├─ Resources/Assets.xcassets
└─ docs/
~~~

## 构建

1. 打开 BiliNano.xcodeproj
2. Target → Signing & Capabilities：选择自己的 Team，把 Bundle ID 改成 com.yourname.bilinano
3. 选模拟器或真机 Run（iOS 17.0+）
4. 归档：Product → Archive，Release 已启用 wholemodule + -O

AppIcon 目前是空占位（1024×1024 单尺寸），上架前把图标拖进 Resources/Assets.xcassets/AppIcon.appiconset 即可。

新增文件后重新生成工程：

~~~bash
python Tools/gen_xcodeproj.py
# 或者用 XcodeGen
brew install xcodegen && xcodegen generate
~~~

## 登录与清晰度

- 未登录：web playurl 只返回 480P / 720P
- 扫码登录后 Cookie（SESSDATA / bili_jct / DedeUserID）写入 UserDefaults，playurl 带 Cookie 可拿 1080P
- 更高码率取决于账号权益，接口层不做任何绕过

## 已知限制

- 弹幕支持滚动与顶部/底部固定（mode 4/5），高级弹幕（mode 7/8）与弹幕发送未实现
- DASH 用两个 AVPlayer 同步（视频静音 + 独立音频轨），seek 后做一次时间对齐
- iOS 不支持 AV1，取流按 H.264/HEVC 优先；dash.video 里若只有 AV1 会自动退化到下一个码流
- 直播、私信、会员购、投稿、离线缓存、投屏、小窗未实现
- 接口为公开 web/app 接口，字段随服务端变化；异常会在界面上直接显示错误码


## 液态玻璃（Liquid Glass）

- 播放控制条、频道切换、直播间信息卡使用系统 Liquid Glass：`glassEffect(_:in:)`、`GlassEffectContainer`、`.buttonStyle(.glass)`
- 双重门控：`#if compiler(>=6.2)`（对应 Xcode 26+）+ `@available(iOS 26.0, *)`；低版本 SDK 或低版本系统自动退回 `ultraThinMaterial`
- 部署目标仍是 iOS 17.0，只有在 iOS 26 设备上才显示真玻璃
- CI 固定 `macos-26` 镜像并显式 `xcode-select` 到最新 Xcode（当前 26.6 / iOS 26.5 SDK）；IPA 的 `DTSDKName` 可验证

## 云端编译

`.github/workflows/build.yml` 会在 GitHub 的 macOS runner 上跑 xcodebuild（模拟器、免签名），push 即触发。仓库根目录就是工程根目录。

## 文档

- docs/ARCHITECTURE.md —— 分层、数据流、弹幕调度、播放器同步
- docs/API-NOTES.md —— 从反编译产物还原的接口与签名结论
- docs/FEATURE-MAP.md —— 原 App 功能到本项目的映射与取舍
- docs/SIZE-BUDGET.md —— 体积拆解与优化清单
