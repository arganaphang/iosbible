import SwiftUI

/// Preview of the story card with a style picker, and buttons to share it.
struct ShareCardScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var store: Store<ShareCardFeature>
    /// The rendered card; derived from the state and re-rendered when the style changes.
    @State private var image: UIImage?
    let instagramAvailable: Bool

    init(store: Store<ShareCardFeature>, instagramAvailable: Bool) {
        _store = State(initialValue: store)
        self.instagramAvailable = instagramAvailable
    }

    private var state: ShareCardState { store.state }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                preview
                stylePicker
                actions
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
            .navigationTitle("Share")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task { store.send(.load) }
            .task(id: state.style) { image = ShareCardRenderer.image(state.content, style: state.style) }
        }
    }

    private var preview: some View {
        GeometryReader { proxy in
            let size = ShareCardView.size
            let scale = min(proxy.size.width / size.width, proxy.size.height / size.height)
            ShareCardView(content: state.content, style: state.style)
                .scaleEffect(scale)
                .frame(width: size.width * scale, height: size.height * scale)
                .clipShape(.rect(cornerRadius: 16))
                .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Preview")
    }

    private var stylePicker: some View {
        HStack(spacing: 16) {
            ForEach(ShareCardStyle.allCases) { style in
                Button { store.send(.selectStyle(style)) } label: {
                    VStack(spacing: 6) {
                        style.swatch
                            .frame(width: 44, height: 44)
                            .overlay {
                                RoundedRectangle(cornerRadius: 8)
                                    .strokeBorder(style == state.style ? Color.accentColor : .secondary.opacity(0.3),
                                                  lineWidth: style == state.style ? 3 : 1)
                            }
                        Text(style.name)
                            .font(.caption)
                            .foregroundStyle(style == state.style ? Color.accentColor : .primary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(style.name))
                .accessibilityAddTraits(style == state.style ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var actions: some View {
        VStack(spacing: 10) {
            if instagramAvailable {
                Button {
                    if let png = image?.pngData() { store.send(.shareToInstagram(png)) }
                } label: {
                    Label("Instagram Story", systemImage: "camera")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(image == nil)
            }
            if let image {
                ShareLink(
                    item: Image(uiImage: image),
                    preview: SharePreview(state.content.reference, image: Image(uiImage: image))
                ) {
                    Label("Share Image", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            ShareLink(item: state.content.shareText) {
                Label("Share Text", systemImage: "text.quote")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            if state.instagramFailed {
                Text("Instagram isn’t installed. Use Share Image instead.")
                    .font(.footnote)
                    .foregroundStyle(.red)
            } else if !instagramAvailable {
                Text("To post as a story, tap Share Image, choose Instagram, then Story.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }
}
