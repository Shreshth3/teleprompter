import SwiftUI

/// The see-through box with the scrolling words.
/// Tap it to edit the words. Double-tap to paste your clipboard in.
/// Swipe up/down to scroll the words. Swipe sideways, or hold still for a moment and then drag, to move the box.
/// Drag the corner to resize. Drag the right edge bar to jump around.
struct PrompterBox: View {
    @Environment(SettingsStore.self) private var store
    let engine: ScrollEngine
    let size: CGSize
    let editAt: CGPoint?                    // where you tapped to start editing (nil = not editing)
    @Binding var draft: String              // the words while you're editing them
    var onTap: (CGPoint) -> Void
    var onDoubleTap: () -> Void
    var onDoneEditing: () -> Void
    var onMove: (CGSize, Bool) -> Void      // (how far moved, finished?)
    var onResize: (CGSize, Bool) -> Void    // (how far dragged, finished?)

    @State private var dragging = false

    private let leftPad: CGFloat = 18
    private let rightPad: CGFloat = 34
    private let corner: CGFloat = 18

    var body: some View {
        let s = store.s
        let uiFont = store.font.uiFont(size: s.size, bold: s.bold)
        let extraSpacing = max(0, s.size * s.lineSpacing - uiFont.lineHeight)
        let lineHeight = uiFont.lineHeight + extraSpacing
        let textWidth = max(40, size.width - leftPad - rightPad)
        let topPad = (size.height * 0.16).rounded()
        let editing = editAt != nil

        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: corner)
                .fill(Color.black.opacity(s.background == .black ? 1 : s.boxDarkness))

            if let editAt {
                ScriptEditor(text: $draft, font: uiFont, spacing: extraSpacing, align: s.align,
                             insets: UIEdgeInsets(top: topPad, left: leftPad, bottom: 0, right: size.width - leftPad - textWidth),
                             startOffset: engine.offset, tapAt: editAt)
                    .frame(width: size.width, height: size.height)

                Button("Done", action: onDoneEditing)
                    .font(.system(size: 15, weight: .semibold))
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(.yellow, in: Capsule())
                    .foregroundStyle(.black)
                    .frame(width: size.width - 10, alignment: .trailing)
                    .offset(y: 8)
                    .accessibilityIdentifier("editDoneButton")
            } else {
                ScriptText(text: s.script, font: uiFont, spacing: extraSpacing, align: s.align, width: textWidth)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in
                        engine.updateMetrics(contentHeight: h, lineHeight: lineHeight, words: store.wordCount)
                    }
                    .padding(.leading, leftPad)
                    .offset(y: topPad - engine.offset)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                    .clipped()
                    .mask(
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black, location: 0.07),
                            .init(color: .black, location: 0.82),
                            .init(color: .clear, location: 1),
                        ], startPoint: .top, endPoint: .bottom)
                    )
                    .allowsHitTesting(false)
            }

            if !editing {
                TouchPad(onTap: onTap, onDoubleTap: onDoubleTap,
                         onHold: { dragging = $0 },
                         onScroll: { engine.nudge(by: -$0) },
                         onScrollStart: { engine.beginTouch() },
                         onScrollEnd: { engine.endTouch(speed: -$0) },
                         onMove: { t, done in dragging = !done; onMove(t, done) })
                    .frame(width: size.width, height: size.height)

                ScrubBar(engine: engine)
                    .frame(width: 30, height: max(20, size.height - 14 - 46))
                    .offset(x: size.width - 30, y: 14)

                ResizeHandle()
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
                    .offset(x: size.width - 48, y: size.height - 48)
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .global)
                            .onChanged { v in dragging = true; onResize(v.translation, false) }
                            .onEnded { v in dragging = false; onResize(v.translation, true) }
                    )
                    .accessibilityIdentifier("resizeHandle")
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: corner))
        .overlay(
            RoundedRectangle(cornerRadius: corner)
                .strokeBorder(dragging || editing ? Color.yellow.opacity(0.8) : Color.white.opacity(0.15),
                              lineWidth: dragging || editing ? 2 : 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("prompterBox")
        .accessibilityValue("\(Int(engine.offset))")
    }
}

/// The script itself. Kept separate so moving the text doesn't redo the text layout every frame.
private struct ScriptText: View, Equatable {
    let text: String
    let font: UIFont
    let spacing: CGFloat
    let align: TextAlign
    let width: CGFloat

    var body: some View {
        Text(text)
            .font(Font(font))
            .lineSpacing(spacing)
            .multilineTextAlignment(align == .center ? .center : .leading)
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.6), radius: 1.5, x: 0, y: 1)
            .frame(width: width, alignment: align == .center ? .top : .topLeading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The words as an editable text box. Laid out just like ScriptText and starts scrolled to the same spot,
/// so nothing jumps when you tap — the cursor lands right where your finger was.
private struct ScriptEditor: UIViewRepresentable {
    @Binding var text: String
    let font: UIFont
    let spacing: CGFloat
    let align: TextAlign
    let insets: UIEdgeInsets
    let startOffset: CGFloat
    let tapAt: CGPoint

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.backgroundColor = .clear
        tv.tintColor = .systemYellow
        tv.keyboardAppearance = .dark
        tv.textContainerInset = insets
        tv.textContainer.lineFragmentPadding = 0
        tv.contentInsetAdjustmentBehavior = .never
        tv.alwaysBounceVertical = true
        tv.delegate = context.coordinator

        let para = NSMutableParagraphStyle()
        para.lineSpacing = spacing
        para.alignment = align == .center ? .center : .natural
        let shadow = NSShadow()
        shadow.shadowColor = UIColor.black.withAlphaComponent(0.6)
        shadow.shadowBlurRadius = 1.5
        shadow.shadowOffset = CGSize(width: 0, height: 1)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.white, .paragraphStyle: para, .shadow: shadow]
        tv.typingAttributes = attrs
        tv.attributedText = NSAttributedString(string: text, attributes: attrs)
        tv.accessibilityIdentifier = "inlineEditor"

        context.coordinator.watchKeyboard(tv)
        DispatchQueue.main.async {
            tv.layoutIfNeeded()
            tv.contentOffset.y = max(0, min(startOffset, tv.contentSize.height - tv.bounds.height))
            let p = CGPoint(x: tapAt.x, y: tapAt.y + tv.contentOffset.y)
            if let pos = tv.closestPosition(to: p) { tv.selectedTextRange = tv.textRange(from: pos, to: pos) }
            tv.becomeFirstResponder()
        }
        return tv
    }

    func updateUIView(_ tv: UITextView, context: Context) {}

    final class Coordinator: NSObject, UITextViewDelegate {
        let text: Binding<String>
        private var observer: NSObjectProtocol?
        init(text: Binding<String>) { self.text = text }
        deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

        func textViewDidChange(_ tv: UITextView) { text.wrappedValue = tv.text }

        /// The app ignores the keyboard for layout, so make room for it here — otherwise it would hide what you type.
        func watchKeyboard(_ tv: UITextView) {
            observer = NotificationCenter.default.addObserver(
                forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main
            ) { [weak tv] note in
                guard let tv, let window = tv.window,
                      let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
                let mine = tv.convert(tv.bounds, to: window)
                let covered = max(0, mine.maxY - window.convert(end, from: nil).minY)
                tv.contentInset.bottom = covered
                tv.verticalScrollIndicatorInsets.bottom = covered
                tv.scrollRangeToVisible(tv.selectedRange)
            }
        }
    }
}

/// Catches touches on the words and decides what you meant:
/// - quick tap → edit, double tap → paste
/// - drag that starts mostly up/down → scroll the words (with a flick that glides)
/// - drag that starts mostly sideways → move the box
/// - hold still ~0.3 s first, then drag any way → move the box (the border turns yellow when it's "picked up")
private struct TouchPad: UIViewRepresentable {
    var onTap: (CGPoint) -> Void
    var onDoubleTap: () -> Void
    var onHold: (Bool) -> Void
    var onScroll: (CGFloat) -> Void          // how far the finger moved down since last time
    var onScrollStart: () -> Void
    var onScrollEnd: (CGFloat) -> Void       // finger speed down, points per second
    var onMove: (CGSize, Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .clear
        v.isAccessibilityElement = true
        v.accessibilityIdentifier = "touchPad"
        let c = context.coordinator
        let pan = HoldAwarePan(target: c, action: #selector(Coordinator.pan(_:)))
        pan.maximumNumberOfTouches = 1
        pan.onDown = { [weak c] in c?.skipTap = false }
        pan.onHold = { [weak c] in c?.skipTap = true; c?.parent.onHold(true) }
        pan.onLift = { [weak c] in c?.liftedWithoutDrag() }
        let double = UITapGestureRecognizer(target: c, action: #selector(Coordinator.doubleTap(_:)))
        double.numberOfTapsRequired = 2
        let single = UITapGestureRecognizer(target: c, action: #selector(Coordinator.tap(_:)))
        single.require(toFail: double)
        [pan, double, single].forEach(v.addGestureRecognizer)
        return v
    }

    func updateUIView(_ v: UIView, context: Context) { context.coordinator.parent = self }

    final class Coordinator: NSObject {
        var parent: TouchPad!
        private enum Mode { case scroll, move }
        private var mode: Mode?
        private var lastY: CGFloat = 0
        var skipTap = false                   // a long hold isn't a tap

        @objc func tap(_ g: UITapGestureRecognizer) { if !skipTap { parent.onTap(g.location(in: g.view)) } }
        @objc func doubleTap(_ g: UITapGestureRecognizer) { parent.onDoubleTap() }

        func liftedWithoutDrag() { if mode == nil { parent.onHold(false) } }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            let t = g.translation(in: nil)       // whole-screen space, so moving the box doesn't confuse it
            switch g.state {
            case .began:
                let held = (g as? HoldAwarePan)?.wasHeld ?? false
                mode = held || abs(t.x) > abs(t.y) * 1.2 ? .move : .scroll
                if mode == .scroll {
                    parent.onHold(false)
                    parent.onScrollStart()
                    parent.onScroll(t.y)
                    lastY = t.y
                } else {
                    parent.onMove(CGSize(width: t.x, height: t.y), false)
                }
            case .changed:
                if mode == .scroll {
                    parent.onScroll(t.y - lastY)
                    lastY = t.y
                } else {
                    parent.onMove(CGSize(width: t.x, height: t.y), false)
                }
            default:                              // ended / cancelled / failed
                if mode == .scroll {
                    parent.onScrollEnd(g.state == .ended ? g.velocity(in: nil).y : 0)
                } else if mode == .move {
                    parent.onMove(CGSize(width: t.x, height: t.y), true)
                }
                mode = nil
            }
        }
    }
}

/// A normal drag recognizer that also remembers if the finger sat still for a moment before moving.
private final class HoldAwarePan: UIPanGestureRecognizer {
    static let holdTime: TimeInterval = 0.3
    private(set) var wasHeld = false
    var onDown: (() -> Void)?
    var onHold: (() -> Void)?
    var onLift: (() -> Void)?
    private var timer: Timer?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        wasHeld = false
        onDown?()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: Self.holdTime, repeats: false) { [weak self] _ in
            guard let self, self.state == .possible else { return }
            self.wasHeld = true
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            self.onHold?()
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        if state != .possible { timer?.invalidate() }
    }

    override func reset() {
        super.reset()
        timer?.invalidate()
        if wasHeld { onLift?() }
        wasHeld = false
    }
}

/// Thin bar on the right edge. Drag it to jump through the script.
private struct ScrubBar: View {
    let engine: ScrollEngine

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            ZStack(alignment: .top) {
                Capsule().fill(Color.white.opacity(0.15))
                    .frame(width: 3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Capsule().fill(Color.white.opacity(0.75))
                    .frame(width: 9, height: 30)
                    .offset(y: engine.progress * h - 15)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in engine.seek(to: v.location.y / max(1, h)) }
            )
        }
        .accessibilityIdentifier("scrubBar")
    }
}

/// The corner grip in the bottom-right.
private struct ResizeHandle: View {
    var body: some View {
        Path { p in
            p.move(to: CGPoint(x: 34, y: 18))
            p.addLine(to: CGPoint(x: 34, y: 28))
            p.addQuadCurve(to: CGPoint(x: 28, y: 34), control: CGPoint(x: 34, y: 34))
            p.addLine(to: CGPoint(x: 18, y: 34))
        }
        .stroke(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
    }
}
