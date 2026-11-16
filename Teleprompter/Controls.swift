import SwiftUI

struct CircleButton: View {
    let systemImage: String
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 50, height: 50)
                .background(.black.opacity(0.5), in: Circle())
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

struct RecordButton: View {
    let isRecording: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(.white, lineWidth: 4)
                RoundedRectangle(cornerRadius: isRecording ? 7 : 30)
                    .fill(Color.red)
                    .frame(width: isRecording ? 30 : 60, height: isRecording ? 30 : 60)
            }
            .frame(width: 76, height: 76)
            // Make the whole circle tappable, not just the ring and the red square (the gap between them was dead).
            .contentShape(Circle())
            .animation(.easeInOut(duration: 0.2), value: isRecording)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("recordButton")
        .accessibilityLabel(isRecording ? "Stop recording" : "Record")
    }
}

struct PlayButton: View {
    let isPlaying: Bool
    let big: Bool
    let action: () -> Void

    var body: some View {
        let size: CGFloat = big ? 76 : 50
        Button(action: action) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: big ? 30 : 21, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(.black.opacity(0.5), in: Circle())
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("playButton")
        .accessibilityLabel(isPlaying ? "Pause" : "Play")
    }
}

/// − 150 wpm +
/// Tap − or + for 5. Hold them and it speeds up (5s, then 25s, then 50s).
/// Slide your finger left/right on the number for big jumps. Tap the number to type any speed.
struct SpeedPill: View {
    let wpm: Double
    let compact: Bool
    let change: (Double) -> Void   // add this much
    let set: (Double) -> Void      // jump to this value
    let tapNumber: () -> Void

    @State private var dragStartWpm: Double?

    var body: some View {
        HStack(spacing: 0) {
            RepeatButton(systemImage: "minus", id: "speedDown", width: compact ? 30 : 46) { n in change(-Self.step(n)) }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(verbatim: String(Int(wpm)))
                    .font(.system(size: compact ? 17 : 20, weight: .semibold).monospacedDigit())
                if !compact {
                    Text("wpm").font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            .foregroundStyle(.white)
            .frame(minWidth: compact ? 38 : 70)
            .frame(height: 42)
            .overlay(alignment: .bottom) {
                // little hint that the number can be slid
                Image(systemName: "arrow.left.and.right")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.white.opacity(dragStartWpm == nil ? 0.35 : 0.9))
                    .offset(y: -2)
            }
            .scaleEffect(dragStartWpm == nil ? 1 : 1.15)
            .contentShape(Rectangle())
            .onTapGesture(perform: tapNumber)
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { v in
                        let start = dragStartWpm ?? wpm
                        dragStartWpm = start
                        // 1 point of finger movement = 2 wpm (a thumb-width swipe ≈ 300 wpm)
                        set(max(1, ((start + v.translation.width * 2) / 5).rounded() * 5))
                    }
                    .onEnded { _ in dragStartWpm = nil }
            )
            .animation(.easeOut(duration: 0.15), value: dragStartWpm == nil)
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("speedValue")
            .accessibilityValue(String(Int(wpm)))
            .accessibilityAction { tapNumber() }
            RepeatButton(systemImage: "plus", id: "speedUp", width: compact ? 30 : 46) { n in change(Self.step(n)) }
        }
        .background(.black.opacity(0.5), in: Capsule())
        .background(.ultraThinMaterial, in: Capsule())
    }

    /// How big each step is, based on how long you've been holding.
    static func step(_ repeats: Int) -> Double {
        switch repeats {
        case ..<8: return 5
        case ..<16: return 25
        default: return 50
        }
    }
}

/// A button that keeps firing while you hold it. Tells the action how many times it has fired.
struct RepeatButton: View {
    let systemImage: String
    let id: String
    let width: CGFloat
    let action: (Int) -> Void

    @State private var timer: Timer?
    @State private var count = 0

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: width, height: 42)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard timer == nil else { return }
                        count = 0
                        action(count)
                        // short wait, then repeat quickly
                        timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { _ in
                            timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
                                count += 1
                                action(count)
                            }
                        }
                    }
                    .onEnded { _ in stop() }
            )
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(id)
            .accessibilityAction { action(0) }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
    }
}

struct RecordingTimer: View {
    let start: Date?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
            let secs = max(0, Int(ctx.date.timeIntervalSince(start ?? ctx.date)))
            HStack(spacing: 6) {
                Circle().fill(.red).frame(width: 9, height: 9)
                    .opacity(secs % 2 == 0 ? 1 : 0.3)
                Text(String(format: "%d:%02d", secs / 60, secs % 60))
                    .font(.system(size: 15, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.black.opacity(0.6), in: Capsule())
        }
        .accessibilityIdentifier("recordingTimer")
    }
}
