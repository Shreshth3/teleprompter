import SwiftUI
import UIKit

/// A font the prompter can use. All of them are picked for being easy to read.
struct FontOption: Identifiable, Hashable {
    let name: String
    let note: String
    let regular: String   // PostScript name of the regular face
    let bold: String      // PostScript name of the bold face
    var id: String { name }

    static let all: [FontOption] = [
        .init(name: "Atkinson Hyperlegible Next", note: "Clearest letters", regular: "AtkinsonHyperlegibleNext-Regular", bold: "AtkinsonHyperlegibleNext-Bold"),
        .init(name: "Lexend", note: "Made for fast reading", regular: "Lexend-Regular", bold: "Lexend-Bold"),
        .init(name: "Inter", note: "Clean screen font", regular: "Inter-Regular", bold: "Inter-Bold"),
        .init(name: "Open Sans", note: "Friendly", regular: "OpenSans-Regular", bold: "OpenSans-Bold"),
        .init(name: "Roboto", note: "Neutral", regular: "Roboto-Regular", bold: "Roboto-Bold"),
        .init(name: "Source Sans 3", note: "Adobe's reading font", regular: "SourceSans3-Regular", bold: "SourceSans3-Bold"),
        .init(name: "Lato", note: "Warm", regular: "Lato-Regular", bold: "Lato-Bold"),
        .init(name: "Noto Sans", note: "Plain and sturdy", regular: "NotoSans-Regular", bold: "NotoSans-Bold"),
        .init(name: "Nunito Sans", note: "Soft", regular: "NunitoSans-Regular", bold: "NunitoSans-Bold"),
        .init(name: "Andika", note: "Learn-to-read font", regular: "Andika", bold: "Andika-Bold"),
        .init(name: "Montserrat", note: "Wide", regular: "Montserrat-Regular", bold: "Montserrat-Bold"),
        .init(name: "Verdana", note: "Classic wide", regular: "Verdana", bold: "Verdana-Bold"),
        .init(name: "Helvetica Neue", note: "Classic prompter", regular: "HelveticaNeue", bold: "HelveticaNeue-Bold"),
        .init(name: "Merriweather", note: "Serif", regular: "Merriweather-Regular", bold: "Merriweather-Bold"),
        .init(name: "Courier Prime", note: "Typewriter", regular: "CourierPrime-Regular", bold: "CourierPrime-Bold"),
    ]

    static func named(_ name: String) -> FontOption {
        all.first { $0.name == name } ?? all[1]
    }

    func uiFont(size: CGFloat, bold isBold: Bool) -> UIFont {
        UIFont(name: isBold ? bold : regular, size: size)
            ?? .systemFont(ofSize: size, weight: isBold ? .bold : .regular)
    }
}

enum BackgroundMode: String, Codable, CaseIterable {
    case camera, black
}

enum TextAlign: String, Codable, CaseIterable {
    case left, center
}

/// Where the box sits, as fractions of the screen (so it survives different screen sizes).
struct BoxSpot: Codable, Equatable {
    var x: Double, y: Double, w: Double, h: Double
}

struct StoredSettings: Codable, Equatable {
    var script = StoredSettings.sample
    var background = BackgroundMode.camera
    var wpm: Double = 150
    var fontName = "Lexend"
    var size: Double = 34
    var lineSpacing: Double = 1.35
    var align = TextAlign.left
    var bold = false
    var boxDarkness: Double = 0.55
    var countdown = true
    var autoScroll = true
    var mirrorVideo = false
    var grid = true
    var boxes: [String: BoxSpot] = [:]

    static let sample = """
    Hey! This is your teleprompter.

    Tap these words to edit them. Double-tap to replace them with whatever you copied.

    Tap the gear to change the size.

    Hold and drag this box to move it. Drag the bottom-right corner to make it bigger or smaller.

    Tap play to start or stop scrolling. Use minus and plus to change the speed. Speed is in words per minute, and there is no top limit, so you can keep getting faster.

    Drag the thin bar on the right edge to jump forward or back.

    Press the red button to record. The words are only on your screen. They are not in the video.

    Good luck!
    """

    // Fill in any missing fields with defaults, so adding a setting later never wipes old ones.
    init() {}
    init(from decoder: Decoder) throws {
        let d = StoredSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        script = (try? c.decode(String.self, forKey: .script)) ?? d.script
        background = (try? c.decode(BackgroundMode.self, forKey: .background)) ?? d.background
        wpm = (try? c.decode(Double.self, forKey: .wpm)) ?? d.wpm
        fontName = (try? c.decode(String.self, forKey: .fontName)) ?? d.fontName
        size = (try? c.decode(Double.self, forKey: .size)) ?? d.size
        lineSpacing = (try? c.decode(Double.self, forKey: .lineSpacing)) ?? d.lineSpacing
        align = (try? c.decode(TextAlign.self, forKey: .align)) ?? d.align
        bold = (try? c.decode(Bool.self, forKey: .bold)) ?? d.bold
        boxDarkness = (try? c.decode(Double.self, forKey: .boxDarkness)) ?? d.boxDarkness
        countdown = (try? c.decode(Bool.self, forKey: .countdown)) ?? d.countdown
        autoScroll = (try? c.decode(Bool.self, forKey: .autoScroll)) ?? d.autoScroll
        mirrorVideo = (try? c.decode(Bool.self, forKey: .mirrorVideo)) ?? d.mirrorVideo
        grid = (try? c.decode(Bool.self, forKey: .grid)) ?? d.grid
        boxes = (try? c.decode([String: BoxSpot].self, forKey: .boxes)) ?? d.boxes
    }
}

/// Holds the settings and saves them to the phone whenever they change.
@Observable
final class SettingsStore {
    private static let key = "teleprompter.settings.v1"

    var s: StoredSettings {
        didSet { if s != oldValue { persist() } }
    }

    init() {
        if ProcessInfo.processInfo.arguments.contains("-resetSettings") {
            UserDefaults.standard.removeObject(forKey: Self.key)
        }
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(StoredSettings.self, from: data) {
            s = saved
            // Font, alignment and bold are no longer choices: always Lexend, left, not bold.
            s.fontName = "Lexend"; s.align = .left; s.bold = false
        } else {
            s = StoredSettings()
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(s) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    var font: FontOption { FontOption.named(s.fontName) }

    var wordCount: Int {
        max(1, s.script.split(whereSeparator: { $0.isWhitespace }).count)
    }
}
