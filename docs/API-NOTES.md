# 接口与签名笔记

## 反编译侧的事实

样本：Android 9.23.0（tv.danmaku.bili，244.6 MB）与 iOS 9.23.0（745 MB）。

- Android：39 个 DEX、394,037 个类、190,843 个 .java（jadx 全量，失败率 0.18%），业务内核是 Theseus，网络层以 gRPC（com.bapis.*）为主
- 原生：94 个 arm64 .so，三套 hook 框架并存（libbili_core / libbytehook / libshadowhook），Java 层还有 dexvmp + entryexpro 加固
- 动态化：liblynx + libquickjs，assets 里 310 个 JS、288 个 JSON
- iOS：主二进制 332.4 MB + Kntr.framework 373.6 MB，全部 cryptid=1（FairPlay 加密），函数级反编译需要越狱 dump；可静态提取 131 个 dylib、9,706 个导出符号
- 两端共用 Theseus；iOS 侧大量 _$GripperKotlinWrapperFor* 桥接；关键类 BFCHttpSignModule / DsaSigner（签名）、BFCBuvid / CaidService（设备指纹）

从 DEX 里直接抓到的域名分布（出现次数）：

| 域名 | 次数 |
| --- | --- |
| api.bilibili.com | 333 |
| www.bilibili.com | 291 |
| api.live.bilibili.com | 188 |
| mall.bilibili.com | 136 |
| app.bilibili.com | 79 |
| passport.bilibili.com | 49 |
| api.vc.bilibili.com | 6 |

参数常量出现次数：fnval 39、fourk 54、appkey 37、wts 10、buvid3 4 —— 与下文的签名/取流参数一致。

## 本客户端用到的接口

全部走 HTTPS + JSON，基址 https://api.bilibili.com（登录走 passport，动态走 api.vc）。

| 功能 | 路径 | 关键参数 | 鉴权 |
| --- | --- | --- | --- |
| 推荐流 | /x/web-interface/index/top/feed/rcmd | ps, fresh_type=3, feed_version=V8 | 无 |
| 热门 | /x/web-interface/popular | ps, pn | 无 |
| 排行 | /x/web-interface/ranking/v2 | rid=0, type=all | 无 |
| 视频详情 | /x/web-interface/view | bvid | 无 |
| 播放地址 | /x/player/playurl | bvid, cid, qn, fnval=4048, fnver=0, fourk=1 | Cookie 决定清晰度 |
| 弹幕分片 | /x/v2/dm/web/seg.so | type=1, oid=cid, pid=aid, segment_index | 无（protobuf） |
| 搜索 | /x/web-interface/wbi/search/type | search_type=video, keyword, page | wbi |
| 番剧索引 | /pgc/season/index/result | season_type=1, page, pagesize | 无 |
| 历史 | /x/web-interface/history/cursor | max=0, view_at=0, ps=30 | Cookie |
| 收藏夹 | /x/v3/fav/folder/created/list-all | up_mid | Cookie |
| 空间动态 | /dynamic_svr/v1/dynamic_svr/space_history | host_uid, offset_dynamic_id=0 | Cookie |
| 登录二维码 | /x/passport-login/web/qrcode/generate | — | 无 |
| 扫码轮询 | /x/passport-login/web/qrcode/poll | qrcode_key | 无 |
| 设备指纹 | /x/frontend/finger/spi | — | 无 |
| 导航/WBI 密钥 | /x/web-interface/nav | — | Cookie 可选 |

## 签名

### 1) appkey / appsec（APP 接口）

~~~text
params = 业务参数 + appkey + ts
sign   = md5(按 key 升序拼 "k=v&k=v" 的串 + appsec)
~~~

- 本仓库使用 Android 客户端的一组公开 appkey/appsec 常量（Signer.appKey / appSec）
- 拼接前对 value 做 percent-encode，且**签名的串必须与最终 URL 的 query 完全一致**，否则服务端 -3 校验失败。BiliClient 用同一个 encodedQuery 生成两者，避免二次编码

### 2) wbi（web 接口，如搜索）

~~~text
1. 取 /x/web-interface/nav 的 wbi_img.img_url / sub_url，各取文件名（去扩展名）得 img_key、sub_key
2. mixin_key = 用固定的 64 项置换表从 img_key+sub_key 里取 32 个字符
3. 参数加 wts（秒级时间戳），值里剔除 ! ' ( ) * 四个字符
4. w_rid = md5(升序拼接的 query + mixin_key)
~~~

实现见 Signer.mixinKey / BiliClient.get(wbi:)。

### 3) Cookie

登录态完全由 Cookie 承载：SESSDATA、bili_jct（csrf）、DedeUserID、buvid3。扫码成功后服务端在 poll 的 data.url 里回带这三个值，客户端解析 query 后落盘。

## 为什么不用 gRPC

原 App 的主链路是 com.bapis.* 的 gRPC（HTTP/2 + protobuf），还原它需要 schema、HTTP/2 栈与 grpc-status 处理，体积和复杂度都不划算。web JSON 接口覆盖了本项目的全部功能，且字段稳定、可直接 Codable。

## 注意

- 接口会随服务端调整，字段缺失时模型全部按可选解码，页面显示错误码而不是崩溃
- 未登录时 nav 返回 code=-101，客户端把它当作「未登录」而不是异常
- playurl 的 dash.video 里可能同时有 avc/hevc/av1，客户端按 bandwidth 降序取，遇到 iOS 不支持的编码会落到下一条
