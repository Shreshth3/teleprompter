import AVFoundation
import SwiftUI

/// Shows the live front camera, mirrored like a selfie.
struct CameraPreview: UIViewRepresentable {
    let camera: CameraController

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.backgroundColor = .black
        view.previewLayer.videoGravity = .resizeAspectFill
        camera.attach(previewLayer: view.previewLayer)
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}

/// Stand-in for the camera when there isn't one (the Simulator).
struct FakeCameraView: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.35), Color(white: 0.12)], startPoint: .top, endPoint: .bottom)
            Image(systemName: "person.fill")
                .font(.system(size: 220))
                .foregroundStyle(.white.opacity(0.18))
                .offset(y: 120)
        }
    }
}
