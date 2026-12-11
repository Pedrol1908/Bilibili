import AVKit
import SwiftUI

final class PiPManager: ObservableObject {
    @Published var isPossible = false
    @Published var isActive = false

    private var controller: AVPictureInPictureController?
    private var observer: NSObjectProtocol?

    func attach(layer: AVPlayerLayer) {
        guard AVPictureInPictureController.isPictureInPictureSupported() else { return }
        let controller = AVPictureInPictureController(playerLayer: layer)
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        self.controller = controller
        isPossible = controller.isPictureInPicturePossible
        observer = NotificationCenter.default.addObserver(
            forName: AVPictureInPictureController.isPictureInPicturePossibleDidChangeNotification,
            object: controller,
            queue: .main
        ) { [weak self] _ in
            self?.isPossible = controller.isPictureInPicturePossible
        }
    }

    func toggle() {
        guard let controller else { return }
        if controller.isPictureInPictureActive {
            controller.stopPictureInPicture()
            isActive = false
        } else {
            controller.startPictureInPicture()
            isActive = true
        }
    }

    deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }
}

struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .white
        view.activeTintColor = UIColor(Theme.pink)
        view.prioritizesVideoDevices = true
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
