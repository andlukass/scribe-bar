import SwiftUI
import UniformTypeIdentifiers

struct Panel: View {
    static let symbolName = "waveform"
    private let rowHeight: CGFloat = 42
    @ObservedObject var model: Session
    var busy: Bool { model.stage != nil }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: Self.symbolName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
                Text("Scribe Bar").font(.system(size: 14, weight: .semibold))
                Spacer()
                Menu {
                    if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                        Text("Scribe Bar \(version)")
                    }
                    Button("Check for Updates…") { model.updates.check() }.disabled(busy)
                    Divider()
                    Button("Quit Scribe Bar") { NSApp.terminate(nil) }.disabled(busy).keyboardShortcut("q")
                } label: { Image(systemName: "ellipsis").frame(width: 22, height: 22) }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Options")
            }
            if let text = model.result {
                transcript(text)
            } else {
                form.padding(.top, 10)
            }
        }.padding(12).frame(width: 260).onAppear { model.refresh() }
            .onDrop(of: [.fileURL, .url], isTargeted: nil) { providers in
                guard !busy, let provider = providers.first else { return false }
                let type = provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
                    ? UTType.fileURL : UTType.url
                provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, _ in
                    guard let data, let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                    DispatchQueue.main.async {
                        guard model.stage == nil else { return }
                        model.input = url.isFileURL ? url.path : url.absoluteString
                    }
                }
                return true
            }
    }

    @ViewBuilder func transcript(_ text: String) -> some View {
        HStack(spacing: 6) {
            Button { model.input = "" } label: { Label("Back", systemImage: "chevron.left") }
                .buttonStyle(.link)
            Text("Transcript").fontWeight(.semibold)
            Spacer()
            Text(model.origin).font(.system(size: 11)).foregroundStyle(.secondary)
        }.frame(height: 36)
        ScrollView {
            Text(verbatim: text).textSelection(.enabled).lineSpacing(2)
                .frame(maxWidth: .infinity, alignment: .leading).padding(10)
        }.frame(height: 240).background(.background, in: RoundedRectangle(cornerRadius: 8))
        Button(action: { model.copy() }) {
            Text(model.copied ? "✓ Copied" : "Copy transcript")
                .fontWeight(.semibold).frame(maxWidth: .infinity)
        }.buttonStyle(.borderedProminent).controlSize(.regular).frame(height: 26).padding(.top, 10)
    }

    var form: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "link").foregroundStyle(.secondary)
                TextField("Paste a video URL", text: $model.input).textFieldStyle(.plain)
                    .onSubmit { model.start() }
                if !model.input.isEmpty {
                    Button { model.input = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .buttonStyle(.plain).help("Clear")
                }
            }.padding(.horizontal, 8).frame(height: 30)
                .background(.background, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(.quaternary))
                .disabled(busy)
            HStack {
                Button("Choose file…", action: model.choose).buttonStyle(.link)
                Spacer()
                Picker("Language", selection: $model.language) {
                    ForEach(["pt","en","es","fr","de","it","ja","zh"], id: \.self) {
                        Text(Locale(identifier: "en").localizedString(forLanguageCode: $0) ?? $0).tag($0)
                    }
                }.labelsHidden().pickerStyle(.menu).buttonStyle(.borderless).fixedSize()
                    .help("Preferred caption and speech language. English captions are the next choice.")
            }.frame(height: 32).disabled(busy)
            actions
            HStack {
                Text("Recent videos").fontWeight(.semibold)
                Spacer()
            }.padding(.top, 12).padding(.bottom, 6)
            if model.items.isEmpty {
                Text("Cached videos will appear here.").foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).frame(height: rowHeight).background(.background, in: RoundedRectangle(cornerRadius: 8))
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.items) { item in
                            Button { model.start(item) } label: {
                                HStack(spacing: 8) {
                                    if let icon = NSImage(named: item.service.lowercased()) {
                                        Image(nsImage: icon).resizable().scaledToFit().frame(width: 16, height: 16)
                                    } else {
                                        Image(systemName: "link").frame(width: 16)
                                    }
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.title).fontWeight(.medium).lineLimit(1)
                                        Text(item.details).font(.system(size: 11)).foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                                }.padding(.horizontal, 8).frame(height: rowHeight - 1).contentShape(Rectangle())
                            }.buttonStyle(.plain).help(item.originalURL ?? "Transcribe from cache")
                                .contextMenu {
                                    if let url = item.originalURL {
                                        Text(url)
                                        Button("Copy original URL") {
                                            NSPasteboard.general.clearContents()
                                            NSPasteboard.general.setString(url, forType: .string)
                                        }
                                        Divider()
                                    }
                                    Button(role: .destructive) {
                                        model.removeFromRecents(item)
                                    } label: {
                                        Label("Remove from Recents", systemImage: "trash")
                                    }.disabled(busy)
                                }
                            Divider().frame(height: 1)
                        }
                    }
                }.frame(height: CGFloat(min(4, model.items.count)) * rowHeight)
                    .background(.background).clipShape(RoundedRectangle(cornerRadius: 8)).disabled(busy)
            }
        }
    }

    @ViewBuilder var actions: some View {
        if let stage = model.stage {
            HStack {
                ProgressView().controlSize(.small)
                Text(stage).fontWeight(.medium)
                Spacer()
                Button("Cancel", action: model.cancel)
            }.frame(height: 26)
        } else {
            if let error = model.error {
                Text(error).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true).padding(.bottom, 8)
            }
            Button { model.start() } label: {
                Text(model.error == nil ? "Transcribe" : "Try again")
                    .fontWeight(.semibold).frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent).controlSize(.regular).frame(height: 26).disabled(model.source.isEmpty)
        }
    }
}
