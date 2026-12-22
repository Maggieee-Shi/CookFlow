import CookFlowCore
import PhotosUI
import SwiftData
import SwiftUI

/// After the last step: "Dinner's served!" and an optional photo for the covers and
/// the diary. Figma: Screen/CookDone, Screen/CookDone (photo taken).
struct CookDoneView: View {
    @State private var model: CookDoneViewModel
    let onClose: () -> Void
    @Environment(\.modelContext) private var context
    @State private var isUsingCamera = false
    @State private var isPickingFromLibrary = false
    @State private var libraryItem: PhotosPickerItem?
    @FocusState private var isEditingNote: Bool

    init(session: CookSession, minutesLate: Int, onClose: @escaping () -> Void) {
        _model = State(initialValue: CookDoneViewModel(session: session, minutesLate: minutesLate))
        self.onClose = onClose
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                if let photo = model.photo {
                    photoTaken(photo)
                } else {
                    prompt
                }
            }
            .scrollDismissesKeyboard(.interactively)
            buttons
        }
        .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
        .fullScreenCover(isPresented: $isUsingCamera) {
            CameraPicker { model.photo = $0 }.ignoresSafeArea()
        }
        .photosPicker(isPresented: $isPickingFromLibrary, selection: $libraryItem, matching: .images)
        .onChange(of: libraryItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    model.photo = image
                }
                libraryItem = nil
            }
        }
    }

    // MARK: - Before the photo

    private var prompt: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            HStack(spacing: DesignTokens.Spacing.md) {
                ForEach(model.dishes) { Text($0.emoji).font(.system(size: 40)) }
            }
            .padding(.horizontal, DesignTokens.Spacing.xl)
            .padding(.vertical, DesignTokens.Spacing.md)
            .sticker(Capsule(), fill: DesignTokens.Color.accentSoft)
            .accessibilityElement()
            .accessibilityLabel(model.dishes.map(\.title).joined(separator: ", "))
            .padding(.top, DesignTokens.Spacing.xxl)

            Text("Dinner's served!")
                .tokenFont(.largeTitle)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(model.headline)
                .tokenFont(.body)
                .foregroundStyle(DesignTokens.Color.textSecondary)
                .multilineTextAlignment(.center)

            Button(action: takePhoto) {
                VStack(spacing: DesignTokens.Spacing.md) {
                    Text("📸").font(.system(size: 56))
                    Text("Snap your dinner")
                        .tokenFont(.title3)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                    Text("It becomes the cover of these dishes and goes in your diary.")
                        .tokenFont(.footnote)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(DesignTokens.Spacing.xl)
                .frame(maxWidth: .infinity, minHeight: 270)
                .overlay(
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.lg, style: .continuous)
                        .strokeBorder(DesignTokens.Color.outline, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Snap your dinner")
            .accessibilityHint("Takes a photo that becomes the cover of these dishes")
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
    }

    // MARK: - After the photo

    private func photoTaken(_ photo: UIImage) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
            Text("Looks delicious!")
                .tokenFont(.largeTitle)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, DesignTokens.Spacing.lg)
            Color.clear
                .aspectRatio(4 / 3, contentMode: .fit)
                .overlay { Image(uiImage: photo).resizable().scaledToFill() }
                .sticker(cornerRadius: DesignTokens.Radius.lg)
                .accessibilityLabel("Your dinner photo")
            Text("Use as cover for")
                .tokenFont(.subheadline)
                .foregroundStyle(DesignTokens.Color.textSecondary)
            FlowLayout(spacing: DesignTokens.Spacing.sm) {
                ForEach(model.dishes) { recipe in
                    CoverChip(recipe: recipe, isOn: model.coverFor.contains(recipe.id)) { model.toggleCover(recipe) }
                }
            }
            TextField("How did it turn out? (optional)", text: $model.note, axis: .vertical)
                .tokenFont(.body)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .lineLimit(1...3)
                .focused($isEditingNote)
                .submitLabel(.done)
                .padding(DesignTokens.Spacing.lg)
                .frame(minHeight: 60, alignment: .topLeading)
                .sticker(cornerRadius: DesignTokens.Radius.md, fill: DesignTokens.Color.bgSurface, shadowOffset: 0)
                .accessibilityLabel("Note, optional")
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
    }

    // MARK: - Buttons

    private var buttons: some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            if model.photo == nil {
                Button("Skip", action: onClose)
                    .buttonStyle(StickerButtonStyle(kind: .secondary))
                    .accessibilityHint("Finishes without a photo")
                Button(action: takePhoto) { Text("Take photo").frame(maxWidth: .infinity) }
                    .buttonStyle(StickerButtonStyle())
            } else {
                Button("Retake") {
                    model.retake()
                    takePhoto()
                }
                .buttonStyle(StickerButtonStyle(kind: .secondary))
                Button {
                    if model.save(context: context) { onClose() }
                } label: {
                    Text("Save to diary").frame(maxWidth: .infinity)
                }
                .buttonStyle(StickerButtonStyle())
            }
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.vertical, DesignTokens.Spacing.md)
    }

    /// The camera when there is one; the photo library otherwise (the simulator).
    private func takePhoto() {
        isEditingNote = false
        if CameraPicker.isAvailable { isUsingCamera = true } else { isPickingFromLibrary = true }
    }
}

/// A dish pill that picks whether the photo becomes its cover.
private struct CoverChip: View {
    let recipe: Recipe
    let isOn: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: DesignTokens.Spacing.sm) {
                Text(recipe.emoji)
                Text(recipe.title).lineLimit(1)
            }
            .tokenFont(.subheadline)
            .foregroundStyle(isOn ? DesignTokens.Color.bgSurface : DesignTokens.Color.textPrimary)
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .frame(minHeight: 40)
            .background(isOn ? DesignTokens.Color.outline : DesignTokens.Color.bgSurface, in: Capsule())
            .overlay(Capsule().strokeBorder(DesignTokens.Color.outline, lineWidth: 2))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(recipe.title)
        .accessibilityValue(isOn ? "Cover" : "Not cover")
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}

#if DEBUG
#Preview("Dinner's served") {
    let container = PreviewStore.sample()
    let session = (try? container.mainContext.fetch(FetchDescriptor<CookSession>()).first) ?? CookSession(targetServeAt: nil)
    return CookDoneView(session: session, minutesLate: 0) {}
        .modelContainer(container)
}
#endif
