import SwiftUI
import UIKit
import WebKit
import CoreImage.CIFilterBuiltins

@MainActor
final class LoginModel: ObservableObject {
    @Published var image: UIImage?
    @Published var status = "正在获取二维码"
    @Published var loading = true

    private var key = ""
    private var polling: Task<Void, Never>?

    func start() async {
        do {
            let login = try await BiliAPI.shared.qrGenerate()
            try Task.checkCancellation()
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
                    guard !Task.isCancelled else { return }
                    do {
                        var cookies = state.loginCookies
                        if let url = state.url,
                           let items = URLComponents(string: url)?.queryItems {
                            for item in items where CookieStore.loginNames.contains(item.name) {
                                if cookies[item.name] == nil { cookies[item.name] = item.value }
                            }
                        }
                        try await AppSession.shared.signIn(cookies: cookies)
                        self.status = "登录成功"
                    } catch {
                        if !Task.isCancelled { self.status = error.localizedDescription }
                    }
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

private struct QRLoginPanel: View {
    @StateObject private var model = LoginModel()

    var body: some View {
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
        .task { await model.start() }
        .onDisappear { model.cancel() }
    }
}

struct LoginView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var session: AppSession
    @State private var useQR = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                Picker("登录方式", selection: $useQR) {
                    Text("手机验证码").tag(false)
                    Text("扫码").tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                if useQR {
                    QRLoginPanel().frame(maxHeight: .infinity)
                } else {
                    PhoneLoginPanel()
                }
            }
            .navigationTitle("登录 Bilinano")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("关闭") { dismiss() } }
            }
            .onChange(of: session.loggedIn) { _, signedIn in
                if signedIn { dismiss() }
            }
        }
    }
}

@MainActor
private final class PhoneLoginModel: ObservableObject {
    let store = WKWebsiteDataStore.nonPersistent()
    @Published var message: String?
    @Published var loading = true
    @Published var confirming = false
    @Published var pageFailed = false
    private var confirmation: Task<Void, Never>?

    func confirm(automatic: Bool) {
        guard !confirming else { return }
        confirming = true
        confirmation = Task {
            defer { confirming = false }
            let cookies = await store.httpCookieStore.allCookies()
            guard !Task.isCancelled else { return }
            var values: [String: String] = [:]
            for cookie in cookies where CookieStore.loginNames.contains(cookie.name) {
                let domain = cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased()
                guard domain == "bilibili.com" || domain == "api.bilibili.com",
                      cookie.path == "/", cookie.expiresDate.map({ $0 > Date() }) ?? true else { continue }
                values[cookie.name] = cookie.value
            }
            if automatic && values["SESSDATA"] == nil { return }
            do {
                try await AppSession.shared.signIn(cookies: values)
            } catch {
                if !Task.isCancelled { message = error.localizedDescription }
            }
        }
    }

    func cancel() { confirmation?.cancel() }
}

private struct PhoneLoginPanel: View {
    @StateObject private var model = PhoneLoginModel()
    @State private var attempt = 0

    var body: some View {
        VStack(spacing: 8) {
            Label("哔哩哔哩官方登录 · passport.bilibili.com", systemImage: "lock")
                .font(.caption).foregroundStyle(.secondary)
            PassportLoginPage(model: model)
                .id(attempt)
                .overlay { if model.loading { ProgressView().allowsHitTesting(false) } }
            if let message = model.message {
                Text(message).font(.footnote).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).padding(.horizontal)
            }
            if model.pageFailed {
                Button("重新打开登录页") {
                    model.pageFailed = false
                    model.loading = true
                    model.message = nil
                    attempt += 1
                }
            } else {
                Button(model.confirming ? "正在确认帐号…" : "我已完成登录") { model.confirm(automatic: false) }
                    .disabled(model.loading || model.confirming)
            }
        }
        .padding(.bottom, 8)
        .onDisappear { model.cancel() }
    }
}

private struct PassportLoginPage: UIViewRepresentable {
    let model: PhoneLoginModel

    func makeCoordinator() -> Coordinator { Coordinator(model) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = model.store
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        var page = URLComponents(string: "https://passport.bilibili.com/h5-app/passport/login")!
        page.queryItems = [URLQueryItem(name: "gourl", value: "https://m.bilibili.com/")]
        view.load(URLRequest(url: page.url!))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.navigationDelegate = nil
        view.stopLoading()
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        let model: PhoneLoginModel
        init(_ model: PhoneLoginModel) { self.model = model }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard action.targetFrame?.isMainFrame == true else {
                decisionHandler(.allow)
                return
            }
            let url = action.request.url
            let host = url?.host?.lowercased() ?? ""
            let official = host == "bilibili.com" || host.hasSuffix(".bilibili.com")
            decisionHandler(url?.scheme == "https" && official ? .allow : .cancel)
        }

        func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            if response.isForMainFrame, let http = response.response as? HTTPURLResponse, http.statusCode >= 400 {
                model.pageFailed = true
                model.loading = false
                model.message = "官方登录页暂时无法打开（HTTP \(http.statusCode)），可重试或切换扫码"
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            model.loading = false
            if webView.url?.host == "m.bilibili.com" { model.confirm(automatic: true) }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            failed(error)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            failed(error)
        }

        private func failed(_ error: Error) {
            if (error as NSError).code == NSURLErrorCancelled { return }
            model.loading = false
            model.pageFailed = true
            model.message = error.localizedDescription
        }
    }
}
