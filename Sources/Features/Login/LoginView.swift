import SwiftUI
import UIKit
import CoreImage.CIFilterBuiltins

final class LoginModel: ObservableObject {
    @Published var image: UIImage?
    @Published var status = "正在获取二维码"
    @Published var loading = true

    private var key = ""
    private var polling: Task<Void, Never>?

    func start() async {
        do {
            let login = try await BiliAPI.shared.qrGenerate()
            key = login.qrcode_key
            let qr = LoginModel.makeQR(login.url)
            await MainActor.run {
                self.image = qr
                self.status = "请使用哔哩哔哩 App 扫码"
                self.loading = false
            }
            poll()
        } catch {
            await MainActor.run {
                self.status = error.localizedDescription
                self.loading = false
            }
        }
    }

    func poll() {
        polling?.cancel()
        polling = Task { [weak self] in
            guard let self else { return }
            for _ in 0..<90 {
                if Task.isCancelled { return }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                guard let state = try? await BiliAPI.shared.qrPoll(key: self.key) else { continue }
                let code = state.code ?? -1
                if code == 0 {
                    if let raw = state.url, let url = URL(string: raw) {
                        CookieStore.shared.merge(url: url)
                    }
                    await MainActor.run { self.status = "登录成功" }
                    await AppSession.shared.refreshAccount()
                    return
                }
                if code == 86090 {
                    await MainActor.run { self.status = "已扫码，请在手机上确认" }
                }
                if code == 86038 {
                    await MainActor.run { self.status = "二维码已失效，请刷新" }
                    return
                }
            }
        }
    }

    func cancel() {
        polling?.cancel()
    }

    static func makeQR(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let context = CIContext()
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

struct LoginView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var session: AppSession
    @StateObject private var model = LoginModel()

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(uiColor: .secondarySystemBackground))
                        .frame(width: 240, height: 240)
                    if let image = model.image {
                        Image(uiImage: image)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 208, height: 208)
                    } else if model.loading {
                        ProgressView()
                    }
                }
                Text(model.status)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("刷新二维码") {
                    Task { await model.start() }
                }
                .buttonStyle(.bordered)
            }
            .padding()
            .navigationTitle("扫码登录")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .task { await model.start() }
            .onDisappear { model.cancel() }
            .onChange(of: session.loggedIn) { _, value in
                if value { dismiss() }
            }
        }
    }
}
