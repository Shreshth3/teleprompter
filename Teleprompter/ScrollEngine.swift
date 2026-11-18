import QuartzCore
import SwiftUI

/// Moves the script up at a steady words-per-minute speed, once per screen refresh.
@Observable
final class ScrollEngine {
    /// How far the text has moved up, in points.
    var offset: CGFloat = 0
    private(set) var isPlaying = false
    private(set) var maxOffset: CGFloat = 1

    @ObservationIgnored var wpm: Double = 150
    @ObservationIgnored private var pointsPerWord: CGFloat = 1
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var lastTime: CFTimeInterval = 0
    /// True while a finger is scrolling the words. Auto-scroll waits until you let go.
    @ObservationIgnored var touching = false
    /// Leftover speed after a flick, in points per second. Slows down to zero.
    @ObservationIgnored private var flingSpeed: CGFloat = 0

    var progress: CGFloat { min(1, max(0, offset / maxOffset)) }
    var atEnd: Bool { offset >= maxOffset - 0.5 }

    /// Call when the text's size changes (new font, new box width…). Keeps your place.
    func updateMetrics(contentHeight: CGFloat, lineHeight: CGFloat, words: Int) {
        let p = progress
        pointsPerWord = contentHeight / CGFloat(max(1, words))
        maxOffset = max(1, contentHeight - lineHeight)
        offset = p * maxOffset
    }

    func toggle() { isPlaying ? pause() : play() }

    func play() {
        if atEnd { offset = 0 }
        isPlaying = true
        startLink()
    }

    func pause() {
        isPlaying = false
        if flingSpeed == 0 { stopLink() }
    }

    private func startLink() {
        guard link == nil else { return }
        let l = CADisplayLink(target: LinkTarget(self), selector: #selector(LinkTarget.tick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        l.add(to: .main, forMode: .common)
        link = l
        lastTime = 0
    }

    private func stopLink() {
        link?.invalidate()
        link = nil
    }

    /// Finger touched the words: stop any flick that's still gliding.
    func beginTouch() {
        touching = true
        flingSpeed = 0
    }

    /// Finger let go. `speed` is how fast the words were moving (points per second, up = positive).
    func endTouch(speed: CGFloat) {
        touching = false
        flingSpeed = abs(speed) > 150 ? max(-4000, min(4000, speed)) : 0
        if flingSpeed != 0 { startLink() }
    }

    func restart() {
        pause()
        offset = 0
    }

    func seek(to fraction: CGFloat) {
        offset = min(1, max(0, fraction)) * maxOffset
    }

    func nudge(by points: CGFloat) {
        offset = min(maxOffset, max(0, offset + points))
    }

    fileprivate func tick(_ l: CADisplayLink) {
        if lastTime == 0 { lastTime = l.timestamp; return }
        let dt = min(0.1, l.timestamp - lastTime)
        lastTime = l.timestamp
        var next = offset
        if isPlaying && !touching { next += CGFloat(wpm / 60) * pointsPerWord * CGFloat(dt) }
        if flingSpeed != 0 {
            next += flingSpeed * CGFloat(dt)
            flingSpeed *= CGFloat(pow(0.04, dt))          // glides to a stop in about a second
            if abs(flingSpeed) < 20 || next <= 0 || next >= maxOffset { flingSpeed = 0 }
        }
        offset = min(maxOffset, max(0, next))
        if isPlaying && offset >= maxOffset { isPlaying = false }
        if !isPlaying && flingSpeed == 0 { stopLink() }
    }
}

/// CADisplayLink holds its target strongly; this little helper avoids a memory loop.
private final class LinkTarget: NSObject {
    weak var engine: ScrollEngine?
    init(_ engine: ScrollEngine) { self.engine = engine }
    @objc func tick(_ l: CADisplayLink) { engine?.tick(l) }
}
