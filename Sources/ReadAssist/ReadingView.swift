import SwiftUI
import ReadAssistCore

private let ink = Color(nsColor: NSColor(name: nil) { appearance in
    appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        ? NSColor(red: 0.42, green: 0.79, blue: 0.70, alpha: 1)
        : NSColor(red: 0.16, green: 0.43, blue: 0.39, alpha: 1)
})

struct ReadingView: View {
    @ObservedObject var model: ReadingModel
    let settings: () -> Void
    let close: () -> Void
    @State private var sourceExpanded = false

    private var hasResponse: Bool { model.busy || !model.answer.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(model.source.isEmpty ? "Read Assist" : model.mode == .word ? "Word meaning" : "Passage explanation")
                    .font(.callout.weight(.medium))
                Spacer()
                Button(action: settings) { Image(systemName: "gearshape") }
                    .buttonStyle(.plain).help("Settings").accessibilityLabel("Settings")
            }.padding(.horizontal, 14).padding(.vertical, 10)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !model.configured {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "key").foregroundStyle(ink)
                            Text("Connect your OpenAI key to get explanations.")
                                .font(.callout).foregroundStyle(.secondary)
                            Spacer(minLength: 0)
                            Button("Set up", action: settings).controlSize(.small)
                        }
                    }
                    if let error = model.error {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(error, systemImage: "exclamationmark.circle")
                                .font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                            if model.needsSelectionAccess { Button("Enable selection access", action: settings) }
                            if model.validText && (model.mode == .passage || model.selected != nil) && model.configured {
                                Button("Try again") { model.explain(more: model.detailed) }
                            }
                        }
                    }
                    if hasResponse {
                        explanation
                        if model.tokens.count == 1 && model.mode == .word {
                            Text("General meaning · No sentence provided")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        DisclosureGroup(isExpanded: $sourceExpanded) {
                            sourceControls.padding(.top, 6)
                        } label: {
                            Text(model.mode == .word ? "Selected word" : "Original passage")
                                .font(.caption).foregroundStyle(.secondary)
                        }.tint(ink)
                    } else {
                        sourceControls
                    }
                    if model.source.isEmpty && model.error == nil {
                        Text("Select text in your reader, then click Read Assist or press ⌃⌥R.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if !model.shortcutAvailable {
                        Text("⌃⌥R is in use. Choose Read Selected Text from the menu-bar icon.")
                            .font(.caption).foregroundStyle(.orange)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
            }
            Divider()
            HStack(spacing: 10) {
                if model.busy {
                    Button("Stop", action: model.stop).buttonStyle(.borderless)
                } else if model.complete {
                    if !model.detailed {
                        Button("Explain more") { model.explain(more: true) }.buttonStyle(.borderless).tint(ink)
                    }
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(model.answer, forType: .string)
                    } label: { Image(systemName: "doc.on.doc") }
                        .buttonStyle(.borderless).help("Copy explanation").accessibilityLabel("Copy explanation")
                }
                Spacer(minLength: 4)
                Text("AI can be wrong").font(.caption2).foregroundStyle(.secondary)
                    .help("GPT-5.6 Luna · Thinking off · No saved reading history")
                Button("Done", action: close).keyboardShortcut(.cancelAction).controlSize(.small)
            }.font(.caption).padding(.horizontal, 14).padding(.vertical, 9)
        }.frame(minWidth: 320, minHeight: 220).background(Color(nsColor: .windowBackgroundColor))
            .onExitCommand(perform: close)
            .onChange(of: model.source) { _, _ in sourceExpanded = false }
            .onChange(of: model.selected) { _, _ in sourceExpanded = false }
            .onChange(of: model.mode) { _, _ in sourceExpanded = false }
    }

    private var explanation: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text(model.mode == .word ? model.selected?.word ?? "Meaning" : "In plain language")
                    .font(.system(size: 20, weight: .medium, design: .serif))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                if model.busy { ProgressView().controlSize(.small) }
            }
            if model.answer.isEmpty {
                Text(model.mode == .word ? "Finding the meaning…" : "Explaining the passage…")
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                Text(model.answer).font(.system(size: 14)).lineSpacing(4).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var sourceControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(model.editing ? "Your text" : model.mode == .word ? "Selected word" : "Selected passage")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                if !model.editing {
                    Button("Edit") { model.resetAnswer(); model.editing = true }.buttonStyle(.link)
                }
                Button("Paste", action: model.paste).buttonStyle(.link)
                    .help("Read text from your clipboard now")
            }.font(.caption)
            if model.editing {
                ZStack(alignment: .topLeading) {
                    if model.source.isEmpty {
                        Text("Paste a word, sentence or paragraph…")
                            .font(.callout).foregroundStyle(.tertiary).padding(.top, 8).padding(.leading, 5)
                    }
                    TextEditor(text: $model.source).font(.system(size: 14, design: .serif))
                        .scrollContentBackground(.hidden).frame(height: 88)
                        .accessibilityLabel("Sentence or paragraph to explain")
                }.padding(4).background(.background, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.primary.opacity(0.1)))
                HStack {
                    Text("\(model.source.count.formatted()) / 12,000")
                        .font(.caption2).foregroundStyle(model.validText || model.source.isEmpty ? Color.secondary : Color.red)
                    Spacer()
                    Button("Explain", action: model.useText)
                        .buttonStyle(.borderedProminent).tint(ink).controlSize(.small).disabled(!model.validText)
                }
            } else {
                ScrollView {
                    Text(model.source).font(.system(size: 14, design: .serif)).lineSpacing(3)
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }.frame(maxHeight: 116).clipped()
                if !hasResponse && model.error == nil {
                    Button("Explain", action: model.useText)
                        .buttonStyle(.borderedProminent).tint(ink).controlSize(.small)
                }
            }
        }
    }
}
