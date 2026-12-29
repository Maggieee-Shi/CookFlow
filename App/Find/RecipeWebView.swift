import CookFlowCore
import RecipeAI
import SwiftUI
import WebKit

/// The web inside the app: the cook picks a recipe page and CookFlow reads it.
/// Figma: Screen/RecipeWeb.
struct RecipeWebView: View {
    let start: URL?
    let finder: DishFinder
    let onRead: (RecipeDraft) -> Void
    @State private var page = WebPage()
    @State private var isPasting = false
    @State private var couldNotOpen = false
    @Environment(\.recipeGenerator) private var generator
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            WebView(page)
                .webViewBackForwardNavigationGestures(.enabled)
                .ignoresSafeArea(edges: .bottom)
                .safeAreaInset(edge: .bottom) { bar }
                .overlay(alignment: .top) {
                    if page.isLoading {
                        ProgressView(value: page.estimatedProgress).tint(DesignTokens.Color.accentHighlight).accessibilityLabel("Loading")
                    }
                }
                .overlay { if couldNotOpen { failed } }
                .navigationTitle("Find a recipe page")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Close") { finder.cancel(); dismiss() } }
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button("Previous page", systemImage: "chevron.left") { if let item = page.backForwardList.backList.last { page.load(item) } }
                            .disabled(page.backForwardList.backList.isEmpty)
                    }
                }
                .tint(DesignTokens.Color.accentPrimary)
        }
        .overlay {
            if case .working(let title, let message) = finder.phase { WorkingOverlay(title: title, message: message) { finder.cancel() } }
        }
        .task { if page.url == nil { await open() } }
        .onChange(of: page.url) { finder.clearFailure() }
        .sheet(isPresented: $isPasting) { CaptureView(generator: generator, pasting: true) }
    }

    private var bar: some View {
        VStack(spacing: DesignTokens.Spacing.sm) {
            if case .failed(let message) = finder.phase {
                InlineError(message: message)
                Button("Paste the recipe text") { isPasting = true }
                    .tokenFont(.headline)
                    .foregroundStyle(DesignTokens.Color.accentPrimary)
                    .frame(minHeight: 44)
            } else {
                Text("Open a recipe you like, then tap below.").tokenFont(.footnote).foregroundStyle(DesignTokens.Color.textSecondary)
            }
            Button {
                Task { await read() }
            } label: {
                Text("Use this recipe").frame(maxWidth: .infinity)
            }
            .buttonStyle(StickerButtonStyle())
            .disabled(page.url == nil || couldNotOpen || finder.isWorking)
        }
        .padding(DesignTokens.Spacing.lg)
        .sticker(cornerRadius: DesignTokens.Radius.lg, fill: DesignTokens.Color.bgSurface)
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.bottom, DesignTokens.Spacing.sm)
    }

    private var failed: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            Text("Couldn't open the page. Check your internet connection.")
                .tokenFont(.body)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .multilineTextAlignment(.center)
            Button("Try again") { Task { await open() } }.buttonStyle(StickerButtonStyle(kind: .secondary))
        }
        .padding(DesignTokens.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DesignTokens.Color.bgPrimary)
    }

    /// Opens the search, and says so if there's no connection instead of staying blank.
    private func open() async {
        guard let start else { return }
        couldNotOpen = false
        do { for try await _ in page.load(URLRequest(url: start)) {} } catch WebPage.NavigationError.failedProvisionalNavigation { couldNotOpen = page.url == nil || page.title.isEmpty } catch {}
    }

    private func read() async {
        guard let url = page.url else { return }
        let html = (try? await page.callJavaScript("return document.documentElement.outerHTML")) as? String ?? ""
        guard let draft = await finder.read(html: html, url: url) else { return }
        dismiss()
        onRead(draft)
    }
}
