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
        guard link == nil else { return }
        let l = CADisplayLink(target: LinkTarget(self), selector: #selector(LinkTarget.tick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        l.add(to: .main, forMode: .common)
        link = l
        lastTime = 0
    }

    func pause() {
        isPlaying = false
        link?.invalidate()
        link = nil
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
        offset += CGFloat(wpm / 60) * pointsPerWord * CGFloat(dt)
        if offset >= maxOffset {
            offset = maxOffset
            pause()
        }
    }
}

/// CADisplayLink holds its target strongly; this little helper avoids a memory loop.
private final class LinkTarget: NSObject {
    weak var engine: ScrollEngine?
    init(_ engine: ScrollEngine) { self.engine = engine }
    @objc func tick(_ l: CADisplayLink) { engine?.tick(l) }
}
