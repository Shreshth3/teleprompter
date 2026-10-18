import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(SettingsStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var onResetBox: () -> Void

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $store.s.script)
                        .frame(minHeight: 200)
                        .accessibilityIdentifier("scriptEditor")
                    Button("Paste from clipboard (replaces script)") {
                        if let text = UIPasteboard.general.string, !text.isEmpty { store.s.script = text }
                    }
                } header: {
                    Text("Script")
                } footer: {
                    Text(readTimeText)
                }

                Section("Background") {
                    Picker("Background", selection: $store.s.background) {
                        Text("Camera").tag(BackgroundMode.camera)
                        Text("Black").tag(BackgroundMode.black)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                Section {
                    HStack {
                        Text("Speed")
                        Spacer()
                        TextField("wpm", value: $store.s.wpm, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                            .accessibilityIdentifier("speedField")
                        Text("wpm").foregroundStyle(.secondary)
                    }
                    Slider(value: $store.s.wpm, in: 40...max(500, store.s.wpm), step: 5)
                } header: {
                    Text("Speed")
                } footer: {
                    Text("Words per minute. No top limit — type any number.")
                }

                Section("Font") {
                    ForEach(FontOption.all) { f in
                        Button {
                            store.s.fontName = f.name
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(f.name).font(Font(f.uiFont(size: 22, bold: store.s.bold)))
                                    Text(f.note).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if f.name == store.font.name {
                                    Image(systemName: "checkmark").foregroundStyle(.yellow).fontWeight(.bold)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                Section("Text") {
                    LabeledSlider(title: "Size", value: $store.s.size, range: 16...110, step: 1) { "\(Int($0)) pt" }
                    LabeledSlider(title: "Line spacing", value: $store.s.lineSpacing, range: 1...2.2, step: 0.05) { String(format: "%.2f", $0) }
                    Picker("Alignment", selection: $store.s.align) {
                        Text("Left").tag(TextAlign.left)
                        Text("Center").tag(TextAlign.center)
                    }
                    .pickerStyle(.segmented)
                    Toggle("Bold", isOn: $store.s.bold)
                }

                Section("Box") {
                    LabeledSlider(title: "Darkness", value: $store.s.boxDarkness, range: 0...1, step: 0.05) { "\(Int($0 * 100))%" }
                    Button("Reset box position") { onResetBox() }
                }

                Section {
                    Toggle("3-second countdown", isOn: $store.s.countdown)
                    Toggle("Start scrolling when recording starts", isOn: $store.s.autoScroll)
                    Toggle("Mirror the saved video", isOn: $store.s.mirrorVideo)
                } header: {
                    Text("Recording")
                } footer: {
                    Text("Videos save to your Photos automatically when you stop recording.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("doneButton")
                }
            }
            .onChange(of: store.s.wpm) { _, v in if v < 1 { store.s.wpm = 1 } }
        }
        .preferredColorScheme(.dark)
    }

    private var readTimeText: String {
        let words = store.wordCount
        let secs = Int((Double(words) / max(1, store.s.wpm) * 60).rounded())
        let time = secs >= 60 ? "\(secs / 60) min \(secs % 60) sec" : "\(secs) sec"
        return "\(words) words · about \(time) at \(Int(store.s.wpm)) wpm"
    }
}

private struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let label: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(label(value)).foregroundStyle(.secondary).monospacedDigit()
            }
            Slider(value: $value, in: range, step: step)
        }
    }
}
