import AVKit
import SwiftUI

final class PiPManager: ObservableObject {
    @Published var isPossible = false
    @Published var isActive = false

    private var controller: AVPictureInPictureController?

    func attach(layer: AVPlayerLayer) {
        guard AVPictureInPictureController.isPictureInPictureSupported() else { return }
        guard let controller = AVPictureInPictureController(playerLayer: layer) else { return }
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        self.controller = controller
        isPossible = controller.isPictureInPicturePossible
    }

    func refresh() {
        isPossible = controller?.isPictureInPicturePossible ?? false
        isActive = controller?.isPictureInPictureActive ?? false
    }

    func toggle() {
        guard let controller else { return }
        if controller.isPictureInPictureActive {
            controller.stopPictureInPicture()
            isActive = false
        } else if controller.isPictureInPicturePossible {
            controller.startPictureInPicture()
            isActive = true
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
