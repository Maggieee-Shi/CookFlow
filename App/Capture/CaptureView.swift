import CookFlowCore
import PhotosUI
import RecipeAI
import SwiftData
import SwiftUI

extension EnvironmentValues {
    /// The recipe drafter. Previews and tests swap in `MockRecipeGenerator`.
    @Entry var recipeGenerator: any RecipeGenerating = OnDeviceRecipeGenerator()
}

/// Start a recipe from a dish photo, a menu photo, pasted text or a link, or by
/// typing. Figma: Screen/Capture, (AI unavailable), (drafting).
struct CaptureView: View {
    @State private var model: CaptureViewModel
    @State private var reviewDraft: ReviewDraft?
    @State private var isChoosingPhoto = false
    @State private var isPickingFromLibrary = false
    @State private var isUsingCamera = false
    @State private var libraryItem: PhotosPickerItem?
    @Environment(\.dismiss) private var dismiss

    init(generator: any RecipeGenerating) {
        _model = State(initialValue: CaptureViewModel(generator: generator))
    }

    private struct ReviewDraft: Identifiable {
        let id = UUID()
        let draft: RecipeDraft
    }

    private let columns = [GridItem(.flexible(), spacing: DesignTokens.Spacing.md), GridItem(.flexible(), spacing: DesignTokens.Spacing.md)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                    Text("What are you cooking from?")
                        .tokenFont(.title2)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: columns, spacing: DesignTokens.Spacing.md) {
                        tile(.dishPhoto, String(localized: "Dish photo"), "camera")
                        tile(.menuPhoto, String(localized: "Menu photo"), "doc.text.viewfinder")
                        tile(.pasteText, String(localized: "Paste text or link"), "link")
                        tile(.typeIt, String(localized: "Type it"), "pencil")
                    }
                    sourceContent
                    privacyLine
                    if case .failed(let message) = model.phase { InlineError(message: message) }
                }
                .padding(.horizontal, DesignTokens.Spacing.lg)
                .padding(.vertical, DesignTokens.Spacing.md)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) {
                Button {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    Task { if let draft = await model.makeDraft() { reviewDraft = ReviewDraft(draft: draft) } }
                } label: {
                    Text(model.draftButtonTitle).frame(maxWidth: .infinity)
                }
                .buttonStyle(StickerButtonStyle())
                .disabled(!model.canDraft)
                .opacity(model.canDraft ? 1 : 0.5)
                .padding(.horizontal, DesignTokens.Spacing.lg)
                .padding(.bottom, DesignTokens.Spacing.sm)
            }
            .overlay { if model.phase == .drafting { draftingOverlay } }
            .navigationTitle("New recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { model.cancel(); dismiss() } }
            }
            .tint(DesignTokens.Color.accentPrimary)
            .confirmationDialog("Add a photo", isPresented: $isChoosingPhoto) {
                if CameraPicker.isAvailable { Button("Take photo") { isUsingCamera = true } }
                Button("Choose from library") { isPickingFromLibrary = true }
            }
            .photosPicker(isPresented: $isPickingFromLibrary, selection: $libraryItem, matching: .images)
            .onChange(of: libraryItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { model.photo = image }
                    libraryItem = nil
                }
            }
            .fullScreenCover(isPresented: $isUsingCamera) {
                CameraPicker { model.photo = $0 }.ignoresSafeArea()
            }
            .sheet(item: $reviewDraft) { review in
                RecipeEditorView(draft: review.draft) { _ in dismiss() }
            }
        }
    }

    // MARK: Pieces

    private func tile(_ source: CaptureViewModel.Source, _ title: String, _ icon: String) -> some View {
        let enabled = model.isEnabled(source)
        let selected = model.source == source
        return Button { model.select(source) } label: {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(selected ? DesignTokens.Color.accentPrimary : DesignTokens.Color.textPrimary)
                Text(title)
                    .tokenFont(.headline)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .multilineTextAlignment(.leading)
                if !enabled {
                    Text("Needs Apple Intelligence").tokenFont(.footnote).foregroundStyle(DesignTokens.Color.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
            .padding(DesignTokens.Spacing.lg)
            .background(selected ? DesignTokens.Color.accentSoft : DesignTokens.Color.bgSurface,
                        in: RoundedRectangle(cornerRadius: DesignTokens.Radius.lg, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.lg, style: .continuous)
                    .strokeBorder(selected ? DesignTokens.Color.outline : DesignTokens.Color.borderDefault, lineWidth: selected ? 2.5 : 1.5)
            }
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.lg, style: .continuous)
                        .fill(DesignTokens.Color.shadowHard).offset(y: 4)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(enabled ? "" : "Needs Apple Intelligence")
    }

    @ViewBuilder private var sourceContent: some View {
        switch model.source {
        case .dishPhoto, .menuPhoto:
            Button { isChoosingPhoto = true } label: {
                ZStack {
                    if let photo = model.photo {
                        Color.clear.overlay { Image(uiImage: photo).resizable().scaledToFill() }
                    } else {
                        DesignTokens.Color.dish3Soft
                        VStack(spacing: DesignTokens.Spacing.sm) {
                            Image(systemName: "photo").font(.system(size: 30, weight: .semibold))
                            Text(model.source == .menuPhoto ? "Add a photo of the menu" : "Add a photo of the dish").tokenFont(.footnote)
                        }
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                    }
                }
                .frame(height: 170)
                .frame(maxWidth: .infinity)
                .sticker(cornerRadius: DesignTokens.Radius.lg)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.photo == nil ? "Add a photo" : "Change photo")
            TextField(model.source == .menuPhoto ? "Which dish? (optional)" : "Add a note (optional)", text: $model.note, axis: .vertical)
                .tokenFont(.body)
                .lineLimit(2...4)
                .padding(DesignTokens.Spacing.lg)
                .sticker(cornerRadius: DesignTokens.Radius.md, fill: DesignTokens.Color.bgSurface, shadowOffset: 0)
        case .pasteText:
            ZStack(alignment: .topLeading) {
                if model.pastedText.isEmpty {
                    Text("Paste a recipe or a link")
                        .tokenFont(.body)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 8)
                        .accessibilityHidden(true)
                }
                TextEditor(text: $model.pastedText)
                    .tokenFont(.body)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 170)
                    .accessibilityLabel("Recipe text or link")
            }
            .padding(DesignTokens.Spacing.md)
            .sticker(cornerRadius: DesignTokens.Radius.lg, fill: DesignTokens.Color.bgSurface)
            if UIPasteboard.general.hasStrings, model.pastedText.isEmpty {
                PasteButton(payloadType: String.self) { strings in
                    if let text = strings.first { model.pastedText = text }
                }
                .buttonBorderShape(.capsule)
                .tint(DesignTokens.Color.accentPrimary)
            }
        case .typeIt:
            Text("Start from a blank recipe and add ingredients and steps yourself.")
                .tokenFont(.body)
                .foregroundStyle(DesignTokens.Color.textSecondary)
        }
    }

    private var privacyLine: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.sm) {
            Image(systemName: "sparkles").foregroundStyle(DesignTokens.Color.accentHighlight).accessibilityHidden(true)
            Text(model.aiAvailable
                 ? "Made on your iPhone. Nothing is uploaded."
                 : "Apple Intelligence is off, so CookFlow reads pasted recipes line by line. You can fix anything next.")
                .tokenFont(.footnote)
                .foregroundStyle(DesignTokens.Color.textSecondary)
        }
    }

    private var draftingOverlay: some View {
        ZStack {
            DesignTokens.Color.outline.opacity(0.35).ignoresSafeArea()
            VStack(spacing: DesignTokens.Spacing.md) {
                Text("🍳")
                    .font(.system(size: 46))
                    .frame(width: 96, height: 96)
                    .sticker(Circle(), fill: DesignTokens.Color.dish1Soft, shadowOffset: 0)
                    .symbolEffect(.pulse)
                Text("Drafting your recipe…").tokenFont(.title3).foregroundStyle(DesignTokens.Color.textPrimary)
                Text(model.draftingMessage)
                    .tokenFont(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                    .multilineTextAlignment(.center)
                ProgressView()
                Button("Cancel") { model.cancel() }
                    .tokenFont(.body)
                    .foregroundStyle(DesignTokens.Color.accentPrimary)
            }
            .padding(.horizontal, DesignTokens.Spacing.xl)
            .padding(.vertical, 28)
            .frame(maxWidth: 300)
            .sticker(cornerRadius: DesignTokens.Radius.lg, fill: DesignTokens.Color.bgSurface, shadowOffset: 4)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
    }
}

#if DEBUG
#Preview("Available") {
    CaptureView(generator: MockRecipeGenerator(delay: .seconds(2)))
        .modelContainer(PreviewStore.sample())
}

#Preview("AI unavailable") {
    CaptureView(generator: MockRecipeGenerator(isAvailable: false, supportsPhotos: false))
        .modelContainer(PreviewStore.sample())
}
#endif
