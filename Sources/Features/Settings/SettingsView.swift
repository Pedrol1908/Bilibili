import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var settings = Settings.shared

    var body: some View {
        NavigationStack {
            Form {
                Section("播放") {
                    Picker("默认清晰度", selection: $settings.quality) {
                        Text("1080P").tag(80)
                        Text("720P").tag(64)
                        Text("480P").tag(32)
                        Text("360P").tag(16)
                    }
                    Toggle("自动播放", isOn: $settings.autoPlay)
                    Toggle("优先 DASH（音视频分离）", isOn: $settings.preferDASH)
                }

                Section("弹幕") {
                    Toggle("显示弹幕", isOn: $settings.danmakuEnabled)
                    HStack {
                        Text("不透明度")
                        Slider(value: $settings.danmakuOpacity, in: 0.2...1.0)
                    }
                }

                Section("关于") {
                    LabeledContent("版本", value: "1.0 (1)")
                    LabeledContent("实现", value: "SwiftUI + AVFoundation")
                    LabeledContent("依赖", value: "无第三方库")
                }
            }
            .navigationTitle("设置")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
