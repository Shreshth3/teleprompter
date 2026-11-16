import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(SettingsStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    @State private var engine = ScrollEngine()
    @State private var camera = CameraController()

    @State private var screen: CGSize = .zero
    @State private var box: CGRect = .zero
    @State private var boxAtDragStart: CGRect?
    @State private var cameraOnRight = false

    @State private var showSettings = false
    @State private var editAt: CGPoint?     // where you tapped the words to edit them (nil = not editing)
    @State private var draft = ""
    @State private var showSpeedEntry = false
    @State private var speedText = ""
    @State private var countdown: Int?
    @State private var countdownTask: Task<Void, Never>?
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?

    private let landscapeControlsWidth: CGFloat = 100
    private var landscape: Bool { screen.width > screen.height }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                background

                if box != .zero {
                    PrompterBox(engine: engine, size: box.size, editAt: editAt, draft: $draft,
                                onTap: startEditing, onDoubleTap: pasteClipboard, onDoneEditing: finishEditing,
                                onMove: moveBox, onResize: resizeBox)
                        .position(x: box.midX, y: box.midY)
                }

                if editAt == nil { controls }

                if let countdown {
                    Text("\(countdown)")
                        .font(.system(size: 140, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.6), radius: 20)
                        .frame(width: screen.width, height: screen.height)
                        .allowsHitTesting(false)
                        .accessibilityIdentifier("countdown")
                }

                if let toast {
                    Text(toast)
                        .font(.system(size: 16, weight: .semibold))
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 12))
                        .frame(width: screen.width, height: screen.height)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                        .accessibilityIdentifier("toast")
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .onAppear { screen = geo.size; relayout() }
            .onChange(of: geo.size) { _, new in screen = new; relayout() }
        }
        .ignoresSafeArea()
        .ignoresSafeArea(.keyboard)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .sheet(isPresented: $showSettings, onDismiss: { relayout() }) {
            SettingsView(onResetBox: resetBox)
        }
        .alert("Speed", isPresented: $showSpeedEntry) {
            TextField("Words per minute", text: $speedText)
                .keyboardType(.numberPad)
            Button("Set") {
                if let v = Double(speedText.filter(\.isNumber)), v >= 1 { store.s.wpm = v }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Words per minute. Any number — no top limit.")
        }
        .onAppear(perform: start)
        .onChange(of: store.s.wpm) { _, v in engine.wpm = v }
        .onChange(of: store.s.background) { _, mode in
            if mode == .camera { camera.start() } else { stopEverything(); camera.stop() }
        }
        .onChange(of: camera.message) { _, msg in
            if let msg { showToast(msg); camera.message = nil }
        }
        .onChange(of: camera.isRecording) { _, rec in if !rec { engine.pause() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                UIApplication.shared.isIdleTimerDisabled = true
                if store.s.background == .camera { camera.start() }
                relayout()
            } else {
                finishEditing()
                cancelCountdown()
                engine.pause()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            // Turning the phone all the way around (left ↔ right) doesn't change the screen size, so check again.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { relayout() }
        }
    }

    // MARK: background

    @ViewBuilder private var background: some View {
        if store.s.background == .camera {
            Group {
                if camera.isFake {
                    FakeCameraView().overlay { if store.s.grid { GridLines() } }
                } else {
                    CameraPreview(camera: camera, showGrid: store.s.grid)
                }
            }
            .frame(width: screen.width, height: screen.height)
            .overlay {
                if camera.state == .denied || camera.state == .unavailable { cameraProblem }
            }
        } else {
            Color.black.frame(width: screen.width, height: screen.height)
        }
    }

    private var cameraProblem: some View {
        VStack(spacing: 14) {
            Text(camera.state == .denied ? "Camera access is off" : "Can't open the camera")
                .font(.headline)
            Text(camera.state == .denied ? "Turn on Camera for Teleprompter in the Settings app." : "Try closing other camera apps.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            HStack {
                if camera.state == .denied {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                    .buttonStyle(.borderedProminent)
                }
                Button("Use black screen") { store.s.background = .black }
                    .buttonStyle(.bordered)
            }
        }
        .padding(20)
        .frame(maxWidth: 320)
        .background(Color(white: 0.1), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: controls

    @ViewBuilder private var controls: some View {
        let insets = windowSafeArea()
        let black = store.s.background == .black
        if landscape {
            VStack(spacing: 12) {
                if camera.isRecording { RecordingTimer(start: camera.recordingStartedAt) }
                CircleButton(systemImage: "gearshape", id: "settingsButton", action: openSettings)
                CircleButton(systemImage: "arrow.counterclockwise", id: "restartButton") { engine.restart() }
                if !black { RecordButton(isRecording: camera.isRecording, action: recordTapped) }
                PlayButton(isPlaying: engine.isPlaying, big: black) { engine.toggle() }
                SpeedPill(wpm: store.s.wpm, compact: true, change: changeSpeed, set: { store.s.wpm = $0 }, tapNumber: openSpeedEntry)
            }
            .frame(width: landscapeControlsWidth)
            .frame(maxHeight: .infinity)
            .position(
                x: cameraOnRight
                    ? insets.left + 6 + landscapeControlsWidth / 2
                    : screen.width - insets.right - 6 - landscapeControlsWidth / 2,
                y: screen.height / 2
            )
        } else {
            VStack(spacing: 14) {
                if camera.isRecording { RecordingTimer(start: camera.recordingStartedAt) }
                SpeedPill(wpm: store.s.wpm, compact: false, change: changeSpeed, set: { store.s.wpm = $0 }, tapNumber: openSpeedEntry)
                HStack(spacing: 18) {
                    HStack(spacing: 18) {
                        CircleButton(systemImage: "gearshape", id: "settingsButton", action: openSettings)
                        if !black {
                            CircleButton(systemImage: "arrow.counterclockwise", id: "restartButton") { engine.restart() }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    if black {
                        PlayButton(isPlaying: engine.isPlaying, big: true) { engine.toggle() }
                    } else {
                        RecordButton(isRecording: camera.isRecording, action: recordTapped)
                    }
                    HStack {
                        if black {
                            CircleButton(systemImage: "arrow.counterclockwise", id: "restartButton") { engine.restart() }
                        } else {
                            PlayButton(isPlaying: engine.isPlaying, big: false) { engine.toggle() }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 16)
            .frame(width: screen.width)
            .position(x: screen.width / 2, y: screen.height - insets.bottom - 12 - 70)
        }
    }

    // MARK: actions

    private func start() {
        engine.wpm = store.s.wpm
        UIApplication.shared.isIdleTimerDisabled = true
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        if store.s.background == .camera { camera.start() }
    }

    private func openSettings() {
        if camera.isRecording { showToast("Stop recording first"); return }
        cancelCountdown()
        engine.pause()
        showSettings = true
    }

    private func startEditing(at point: CGPoint) {
        if camera.isRecording { showToast("Stop recording first"); return }
        cancelCountdown()
        engine.pause()
        draft = store.s.script
        editAt = point
    }

    private func finishEditing() {
        guard editAt != nil else { return }
        if draft != store.s.script { store.s.script = draft }
        editAt = nil
    }

    /// Double-tap: swap the whole script for whatever you copied.
    private func pasteClipboard() {
        if camera.isRecording { showToast("Stop recording first"); return }
        guard let text = UIPasteboard.general.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showToast("Clipboard is empty"); return
        }
        cancelCountdown()
        engine.restart()
        store.s.script = text
        showToast("Pasted your clipboard")
    }

    private func openSpeedEntry() {
        speedText = String(Int(store.s.wpm))
        showSpeedEntry = true
    }

    private func changeSpeed(_ delta: Double) {
        store.s.wpm = max(1, (store.s.wpm + delta).rounded())
    }

    private func recordTapped() {
        if countdown != nil { cancelCountdown(); return }
        if camera.isRecording { camera.stopRecording(); engine.pause(); return }
        guard camera.isReady else { showToast("Camera isn't ready yet"); return }
        if store.s.autoScroll && engine.atEnd { engine.restart() }

        let begin = {
            camera.startRecording(mirror: store.s.mirrorVideo)
            if store.s.autoScroll { engine.play() }
        }
        guard store.s.countdown else { begin(); return }
        countdownTask = Task { @MainActor in
            for n in [3, 2, 1] {
                countdown = n
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            countdown = nil
            begin()
        }
    }

    private func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        countdown = nil
    }

    private func stopEverything() {
        cancelCountdown()
        engine.pause()
    }

    private func showToast(_ text: String) {
        toastTask?.cancel()
        withAnimation { toast = text }
        toastTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.2))
            if Task.isCancelled { return }
            withAnimation { toast = nil }
        }
    }

    // MARK: box position

    private var boxKey: String { landscape ? "landscape2" : "portrait" }

    private func windowSafeArea() -> UIEdgeInsets {
        let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene
        return scene?.windows.first?.safeAreaInsets ?? .zero
    }

    private func interfaceOrientation() -> UIInterfaceOrientation {
        (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.effectiveGeometry.interfaceOrientation ?? .portrait
    }

    private func relayout() {
        guard screen.width > 0 else { return }
        // Screen turned so its top points right ("landscape left") → the camera is on the right.
        cameraOnRight = landscape && interfaceOrientation() == .landscapeLeft
        if let spot = store.s.boxes[boxKey] {
            let x = cameraOnRight ? 1 - spot.x - spot.w : spot.x
            box = clamp(CGRect(x: x * screen.width, y: spot.y * screen.height,
                               width: spot.w * screen.width, height: spot.h * screen.height))
        } else {
            box = clamp(defaultBox())
        }
    }

    private func defaultBox() -> CGRect {
        let W = screen.width, H = screen.height
        let safe = windowSafeArea()
        if !landscape {
            // Portrait: right under the camera at the top.
            return CGRect(x: 10, y: safe.top + 4, width: W - 20, height: ((H - safe.top) * 0.36).rounded())
        }
        // Landscape: a tall, narrow box squished against the camera side, so your eyes stay near the lens.
        let w = min(380, ((W - safe.left - safe.right) * 0.45).rounded())
        let h = H - 16
        let x = cameraOnRight ? W - safe.right - w : safe.left
        return CGRect(x: x, y: 8, width: w, height: h)
    }

    private func clamp(_ r: CGRect) -> CGRect {
        let W = screen.width, H = screen.height
        let w = min(max(140, r.width), W)
        let h = min(max(90, r.height), H)
        let x = min(max(0, r.minX), W - w)
        let y = min(max(0, r.minY), H - h)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private func saveBox() {
        let W = screen.width, H = screen.height
        var fx = box.minX / W
        let fw = box.width / W
        // Landscape spots are saved as if the camera were on the left, and flipped when it's on the right.
        if cameraOnRight { fx = 1 - fx - fw }
        store.s.boxes[boxKey] = BoxSpot(x: fx, y: box.minY / H, w: fw, h: box.height / H)
    }

    private func resetBox() {
        store.s.boxes[boxKey] = nil
        relayout()
    }

    private func moveBox(_ t: CGSize, _ done: Bool) {
        let start = boxAtDragStart ?? box
        boxAtDragStart = start
        box = clamp(start.offsetBy(dx: t.width, dy: t.height))
        if done { boxAtDragStart = nil; saveBox() }
    }

    private func resizeBox(_ t: CGSize, _ done: Bool) {
        let start = boxAtDragStart ?? box
        boxAtDragStart = start
        box = clamp(CGRect(x: start.minX, y: start.minY, width: start.width + t.width, height: start.height + t.height))
        if done { boxAtDragStart = nil; saveBox() }
    }
}
