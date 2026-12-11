import SwiftUI

struct DownloadView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var manager = DownloadManager.shared

    var body: some View {
        NavigationStack {
            List {
                if !manager.items.isEmpty {
                    Section("已缓存") {
                        ForEach(manager.items) { item in
                            NavigationLink {
                                PlayerView(bvid: item.bvid, cid: item.cid, title: item.title)
                            } label: {
                                HStack(spacing: 10) {
                                    RemoteImage(url: item.cover)
                                        .frame(width: 110, height: 62)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.title)
                                            .font(.caption)
                                            .lineLimit(2)
                                        Text(item.sizeText)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .onDelete { indexSet in
                            for index in indexSet {
                                manager.remove(manager.items[index])
                            }
                        }
                    }
                }

                if !manager.progress.isEmpty {
                    Section("下载中") {
                        ForEach(Array(manager.progress.keys).sorted(), id: \.self) { key in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(key).font(.caption2).foregroundStyle(.secondary)
                                ProgressView(value: manager.progress[key] ?? 0)
                            }
                        }
                    }
                }

                if manager.items.isEmpty && manager.progress.isEmpty {
                    Section {
                        Text("还没有缓存。播放页点「缓存」即可离线保存。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("离线缓存")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}
