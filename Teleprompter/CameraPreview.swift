import AVFoundation
import SwiftUI

/// Shows the live front camera, mirrored like a selfie.
struct CameraPreview: UIViewRepresentable {
    let camera: CameraController
    var showGrid = true

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.backgroundColor = .black
        // Show the whole picture (no cropping), so the preview matches the saved video exactly.
        view.previewLayer.videoGravity = .resizeAspect
        camera.attach(previewLayer: view.previewLayer)
        view.showGrid = showGrid
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.showGrid = showGrid
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

        /// 3×3 grid lines drawn over the picture only (not the black bars). They are not in the video.
        private let gridLayer = CAShapeLayer()
        private var formatObserver: NSObjectProtocol?

        var showGrid = true {
            didSet { if showGrid != oldValue { updateGrid() } }
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            gridLayer.strokeColor = UIColor.white.withAlphaComponent(0.45).cgColor
            gridLayer.fillColor = nil
            gridLayer.lineWidth = 1
            gridLayer.shadowColor = UIColor.black.cgColor
            gridLayer.shadowOpacity = 0.35
            gridLayer.shadowRadius = 1
            gridLayer.shadowOffset = .zero
            layer.addSublayer(gridLayer)
            // The picture's size is only known once the camera starts, so redraw then.
            formatObserver = NotificationCenter.default.addObserver(
                forName: AVCaptureInput.Port.formatDescriptionDidChangeNotification, object: nil, queue: .main
            ) { [weak self] _ in self?.updateGrid() }
        }

        required init?(coder: NSCoder) { fatalError("not used") }

        deinit {
            if let formatObserver { NotificationCenter.default.removeObserver(formatObserver) }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            updateGrid()
            // After turning the phone, the picture turns a moment later; draw again once it has.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.updateGrid() }
        }

        private func updateGrid() {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            defer { CATransaction.commit() }
            gridLayer.frame = bounds
            guard showGrid else { gridLayer.path = nil; return }
            var r = previewLayer.layerRectConverted(fromMetadataOutputRect: CGRect(x: 0, y: 0, width: 1, height: 1))
            if r.isNull || r.isEmpty || !r.width.isFinite || !r.height.isFinite { r = bounds }
            r = r.intersection(bounds)
            gridLayer.path = GridLines.path(in: r).cgPath
        }
    }
}

/// 3×3 grid lines, like the iPhone Camera app's grid.
struct GridLines: View {
    var body: some View {
        GeometryReader { geo in
            Path(GridLines.path(in: CGRect(origin: .zero, size: geo.size)).cgPath)
                .stroke(.white.opacity(0.45), lineWidth: 1)
                .shadow(color: .black.opacity(0.35), radius: 1)
        }
        .allowsHitTesting(false)
    }

    static func path(in r: CGRect) -> UIBezierPath {
        let p = UIBezierPath()
        for i in 1...2 {
            let x = r.minX + r.width * CGFloat(i) / 3
            p.move(to: CGPoint(x: x, y: r.minY)); p.addLine(to: CGPoint(x: x, y: r.maxY))
            let y = r.minY + r.height * CGFloat(i) / 3
            p.move(to: CGPoint(x: r.minX, y: y)); p.addLine(to: CGPoint(x: r.maxX, y: y))
        }
        return p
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
