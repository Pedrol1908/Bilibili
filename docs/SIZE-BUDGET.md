# 体积预算

## 参照物

| 包 | 体积 | 主要构成 |
| --- | --- | --- |
| 原 Android APK | 244.6 MB | 39 个 DEX + 94 个 .so + 310 个 JS + 素材 |
| 原 iOS IPA | 745 MB（解压 894 MB） | 主二进制 332.4 MB + Kntr.framework 373.6 MB + 131 个 dylib |

## 本项目预算

| 组成 | 预算 | 说明 |
| --- | --- | --- |
| 可执行文件（arm64, -O） | ≤ 2.5 MB | 24 个 Swift 文件，链接 Foundation/SwiftUI/AVFoundation/CryptoKit/CoreImage |
| Assets.car | ≤ 200 KB | 只有 AppIcon 与 AccentColor，无位图素材 |
| Frameworks | 0 | 全部系统框架，不嵌入任何 dylib |
| .app 合计 | ≤ 4 MB | — |
| IPA（压缩后） | ≤ 3 MB | — |

体量主要来自 Swift 运行时的元数据与 SwiftUI 的泛型实例化，而不是业务代码；所以「小」的关键是**不引依赖、不塞资源**，而不是压缩代码。

## 已经做的减法

1. 零第三方依赖：没有 Alamofire / Kingfisher / SwiftProtobuf / SnapKit / RxSwift
2. 不引 protobuf runtime：seg.so 用 60 行 ProtoReader 手解
3. 不用 WebView / Lynx / QuickJS：原包的动态化资源全部不需要
4. 无 gRPC / HTTP2 栈：只走 URLSession + JSON
5. 无内置字体与图片素材：封面全部远程，图标用 SF Symbols
6. 单 target、无 App Extension、无 Widget、无 watchOS 目标
7. Release 配置：wholemodule、-O、DEAD_CODE_STRIPPING、无 bitcode、无 dSYM 打包

## 如何核对

~~~bash
# 1. 看可执行文件各段大小
xcrun size -m build/Release-iphoneos/BiliNano.app/BiliNano

# 2. 看 app 总体积
du -sh build/Release-iphoneos/BiliNano.app

# 3. 导出 App Thinning Size Report（Xcode Organizer 或命令行）
xcodebuild -exportArchive -archivePath build/BiliNano.xcarchive \
  -exportPath build/export -exportOptionsPlist ExportOptions.plist
# 导出目录里的 App Thinning Size Report.txt 会给出每个变体的下载体积
~~~

## 增长红线

- 新增一个三方 SDK：先看它的 .framework 体积，超过 500 KB 就要给出理由
- 新增位图素材：一律走远程 URL，不进 Assets
- 新增功能模块：优先复用现有 Core，不允许复制一份网络层
- 每次发版对比 App Thinning 报告，单变体涨幅超过 10% 需要说明
