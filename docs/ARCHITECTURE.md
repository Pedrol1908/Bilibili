# 架构

## 分层

~~~
View (SwiftUI)
  └─ ViewModel (ObservableObject)      每个页面一个
       └─ BiliAPI (业务接口)           语义化方法，返回模型
            └─ BiliClient (传输)       拼参数、签名、Cookie、解码 Envelope
                 └─ URLSession
~~~

- **BiliClient**：唯一的网络出口。负责 appkey/appsec 签名、wbi 签名、UA/Referer、Cookie 注入与 Set-Cookie 回收，统一解码 { code, message, data } 信封，非 0 码抛 APIError。
- **BiliAPI**：把接口翻译成方法（recommend / popular / ranking / video / playURL / danmaku / search / seasons / history / favorites / dynamic / qrGenerate / qrPoll）。
- **ViewModel**：持有页面状态，负责把异步结果切回主线程（MainActor.run），不直接碰 URLSession。
- **View**：纯声明式，不含业务。

## 数据流示例（打开视频）

1. PlayerView.task → PlayerViewModel.load(bvid, cid)
2. BiliAPI.video(bvid) 取详情（标题、aid、cid、分P）
3. BiliAPI.playURL(bvid, cid, qn) 取 DASH 清单
4. BiliAPI.danmaku(cid, aid) 并发拉 6 个分片，合并排序
5. PlayerViewModel.apply(play)：选码流 → PlayerModel.load(video, audio)
6. DanmakuEngine.feed(list, width)：预排轨道 → DanmakuCanvas 按播放时间绘制

## 弹幕调度

seg.so 是 protobuf，客户端不引 SwiftProtobuf，而是用 60 行的 ProtoReader 做最小解析：

- varint 读取 + wire type 跳过
- 只取 DanmakuElem 的 id / progress / mode / fontsize / color / content
- 一帧最多 8 条轨道；每条弹幕按 (progress) 排序后贪心占轨，轨道释放时间 = 开始时间 + 穿越时长
- 绘制时用 Canvas 一次性画当前时间窗内的条目，x = width - (width + textWidth) * 进度，没有逐条动画对象，CPU 开销恒定

## 播放器

Bilibili 的 DASH 把视频与音频拆成两条 URL，AVPlayer 不能直接拼。这里用两条 AVPlayer：

- videoPlayer 静音播放画面，audioPlayer 只出声
- 每 0.2s 的周期观察者比较两者 currentTime，漂移超过 0.25s 就 seek 对齐
- seek / 切 P / 换清晰度时同时 seek 两路
- 若接口只返回 durl（单文件 mp4），则只用一个 player

## 图片

ImageCache 是 NSCache（120 张、64 MB）+ 磁盘（Caches/images，键为 URL 的 MD5）。
RemoteImage 用 .task(id: url) 触发加载，先内存后磁盘再网络，避免列表滚动时重复请求。

## 状态与持久化

- AppSession：全局单例，持有账号信息与登录态，启动时依次 ensureBuvid → refreshWBI → nav
- Settings：UserDefaults 支撑的清晰度 / 弹幕开关 / 不透明度 / 自动播放
- CookieStore：字典形式存 UserDefaults，请求时拼成 Cookie 头，扫码成功后按 URL query 合并

## 并发

全部 async/await，没有回调地狱：

- 弹幕 6 个分片用 withTaskGroup 并发
- 页面级 ViewModel 只在 MainActor 更新 @Published
- 播放器周期观察者跑在主队列，避免 UI 竞争
