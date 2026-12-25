import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 62, height: 62)
                Text("WordLens").font(.system(size: 23, weight: .bold, design: .rounded))
                Spacer()
                Toggle(model.status, isOn: $model.enabled).toggleStyle(.switch)
            }.padding(.horizontal, 25).padding(.top, 14)
            Form {
                Section {
                    Picker(String(localized: "Trigger"), selection: $model.combo) {
                        Text(String(localized: "Hold Key")).tag(false)
                        Text(String(localized: "Shortcut")).tag(true)
                    }.pickerStyle(.segmented)
                    if model.combo {
                        LabeledContent(String(localized: "Shortcut")) {
                            Button(model.recording ? String(localized: "Type Shortcut…") : model.shortcut?.label ?? String(localized: "Record Shortcut")) {
                                if model.recording { model.endRecording() } else { model.beginRecording() }
                            }.frame(minWidth: 125)
                        }
                    } else {
                        Picker(String(localized: "Key"), selection: $model.modifier) {
                            ForEach(Modifier.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        Picker(String(localized: "Side"), selection: $model.side) {
                            ForEach(Side.allCases, id: \.self) { Text($0.label).tag($0) }
                        }.pickerStyle(.segmented)
                        LabeledContent(String(localized: "Duration")) {
                            Slider(value: $model.delay, in: 0.2...1.2, step: 0.05).frame(width: 160)
                            Text("\(model.milliseconds) ms").monospacedDigit()
                                .frame(width: 78, alignment: .trailing)
                        }
                    }
                } footer: {
                    if !model.message.isEmpty { Text(model.message).foregroundStyle(.red) }
                }
                Section {
                    Toggle(String(localized: "Auto-play pronunciation"), isOn: $model.speaks)
                    Picker(String(localized: "Voice"), selection: $model.voice) {
                        ForEach(VoiceSource.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    Picker(String(localized: "Accent"), selection: $model.accent) {
                        ForEach(Accent.allCases, id: \.self) { Text($0.label).tag($0) }
                    }.pickerStyle(.segmented)
                    Picker(String(localized: "Play button"), selection: $model.button) {
                        ForEach(ButtonPlace.allCases, id: \.self) { Text($0.label).tag($0) }
                    }.pickerStyle(.segmented)
                } footer: {
                    if let recipient = model.voice.recipient { Text(String(localized: "Words are sent to \(recipient).")) }
                }
                Section {
                    LabeledContent {
                        if model.screenAllowed {
                            Label(String(localized: "Allowed"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        } else if model.screenRequested {
                            Button(String(localized: "Quit & Reopen")) { model.reopen() }.buttonStyle(.borderedProminent)
                        } else {
                            Button(String(localized: "Allow…")) { model.requestScreen() }.buttonStyle(.borderedProminent)
                        }
                    } label: {
                        Label(String(localized: "Screen Recording"), systemImage: "rectangle.dashed.badge.record")
                    }
                    Toggle(String(localized: "Launch at login"), isOn: Binding(get: { model.launch }, set: model.setLogin))
                }
            }.formStyle(.grouped).scrollDisabled(true).fixedSize(horizontal: false, vertical: true)
            Divider()
            HStack(spacing: 10) {
                Image(systemName: "text.magnifyingglass").foregroundStyle(.secondary)
                Text("curiosity").font(.system(size: 19, weight: .medium, design: .serif))
                Spacer()
                Button(String(localized: "Look Up")) {
                    let p = NSEvent.mouseLocation
                    model.show("curiosity", at: CGRect(x: p.x - 32, y: p.y, width: 68, height: 16))
                }
            }.padding(.horizontal, 26).padding(.vertical, 16)
        }.frame(width: 440)
    }
}
