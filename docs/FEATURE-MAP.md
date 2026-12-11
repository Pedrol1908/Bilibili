# 功能映射

原 App（Android 9.23.0 / iOS 9.23.0）功能极多：713 个 Activity、87 个 Service、77 项权限、94 个原生库。本项目只保留「看视频」主链路，其余按体积与工作量取舍。

| 原功能 | 原实现（反编译结论） | 本项目 | 状态 |
| --- | --- | --- | --- |
| 首页推荐 | Theseus + gRPC 信息流，卡片协议复杂 | /x/web-interface/index/top/feed/rcmd | 已实现（单列卡片） |
| 热门 / 排行 | 同上 | popular / ranking/v2 | 已实现 |
| 视频详情 | gRPC view 接口 | /x/web-interface/view | 已实现（标题/UP/简介/分P/统计） |
| 播放器 | ijkplayer / MediaCodec + DASH + 硬解切换 | AVPlayer 双流同步 | 已实现（H.264/HEVC，无 AV1） |
| 弹幕 | protobuf seg.so + 自绘引擎 + 高级弹幕 | ProtoReader + 轨道调度 + Canvas | 已实现（滚动 + 顶部/底部固定） |
| 搜索 | wbi 签名 + 综合搜索 | wbi search/type | 已实现（仅视频） |
| 番剧 | pgc 接口 + 追番 | season/index/result | 已实现（列表） |
| 动态 | dynamic_svr + 富文本卡片 | space_history | 已实现（文本/单图） |
| 登录 | 二维码 / 短信 / 三方 | 二维码 | 已实现 |
| 历史 | history/cursor | 同 | 已实现 |
| 收藏夹 | fav 接口 | folder/created/list-all + resource/list | 已实现（文件夹 + 内容页） |
| 直播 | api.live + 自研播放器 | second/getList + getRoomPlayInfo + WS 弹幕 | 已实现（HLS） |
| 私信 / 通知 | IM SDK | session_svr + svr_sync + web_im | 已实现（私信；通知未做） |
| 会员购 / 商城 | mall.bilibili.com H5 | — | 未实现 |
| 投稿 / 创作中心 | member.bilibili.com | — | 未实现 |
| 离线缓存 | 自研下载器 + 分片校验 | URLSessionDownloadTask + index.json | 已实现（音视频双流） |
| 投屏 / 小窗 / 画中画 | 自研 | AVRoutePickerView + AVPictureInPictureController | 已实现（AirPlay + PiP） |
| 动态化（Lynx + QuickJS） | liblynx.so + 310 个 JS | 不需要 | 已剔除 |
| 三套 hook / dexvmp / 反调试 | libbili_core / bytehook / shadowhook / dexvmp | 不需要 | 已剔除 |
| 设备指纹（buvid/caid） | BFCBuvid / CaidService | 仅 buvid3（finger/spi） | 最小化 |

## 为什么能小两个数量级

| 组成 | 原 App | 本项目 |
| --- | --- | --- |
| 业务代码 | 39 个 DEX（Theseus 2.1 万类）+ 190k Java 文件 | 34 个 Swift 文件 |
| 原生库 | 94 个 .so（播放器/加固/hook/动态化） | 0 |
| 动态化资源 | 310 JS + 288 JSON | 0 |
| 三方 SDK | 广告、统计、人脸、支付、推送等数十个 | 0 |
| 图片/字体 | 内置大量素材与字体 | 全远程 + 系统字体 |
