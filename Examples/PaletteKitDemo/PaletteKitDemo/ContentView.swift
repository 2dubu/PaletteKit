import PaletteKit
import PhotosUI
import SwiftUI
import UIKit

struct ContentView: View {
    @State private var pickedItem: PhotosPickerItem?
    @State private var uiImage: UIImage?
    @State private var imageData: Data?
    @State private var palette: Palette?
    @State private var swatches: SwatchMap?
    @State private var errorMessage: String?
    @State private var isExtracting = false

    @State private var configuration = PaletteExtractor.Configuration()
    @State private var extractionDuration: Duration?
    @State private var showOptionsSheet = false

    @State private var extractionTask: Task<Void, Never>?

    private let extractor = PaletteExtractor()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    photoPicker

                    if let uiImage {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 260)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }

                    // A mesh needs no palette, so it stays reachable while an
                    // extraction runs or after one fails.
                    if let imageData, let uiImage {
                        sectionTitle("Placeholder")
                        thumbnailMeshEntry(imageData: imageData, image: uiImage)
                    }

                    resultStack
                        .opacity(isExtracting && hasResultToShow ? 0.5 : 1.0)

                    if let errorMessage {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .font(.footnote)
                    }
                }
                .padding()
            }
            .navigationTitle("PaletteKit Demo")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showOptionsSheet = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Extraction options")
                    .disabled(isExtracting || imageData == nil)
                }
            }
        }
        .onChange(of: pickedItem) { _, newValue in
            Task { await loadImage(from: newValue) }
        }
        .sheet(isPresented: $showOptionsSheet) {
            ExtractionOptionsSheet(initialConfiguration: configuration) { updated in
                configuration = updated
                triggerExtraction()
            }
        }
    }

    private var hasResultToShow: Bool {
        palette != nil || swatches != nil
    }

    @ViewBuilder
    private var resultStack: some View {
        if isExtracting && !hasResultToShow {
            ProgressView("Extracting palette…")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
        } else if hasResultToShow {
            VStack(alignment: .leading, spacing: 20) {
                if isExtracting {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Re-extracting…").font(.caption).foregroundStyle(.secondary)
                    }
                }

                if let swatches {
                    SwatchesView(swatches: swatches)
                }

                if let palette, !palette.isEmpty {
                    PaletteGrid(palette: palette)
                }

                if let palette, let dominant = palette.dominant {
                    DominantColorView(color: dominant)
                }

                if let extractionDuration {
                    LabeledContent("Extraction time") {
                        Text(extractionDuration.formatted(.units(allowed: [.milliseconds], fractionalPart: .show(length: 1))))
                            .monospacedDigit()
                    }
                    .font(.footnote)
                }

                if let palette, !palette.isEmpty {
                    sectionTitle("Palette graphics")
                    cardEntry(palette: palette)
                }

                if #available(iOS 18.0, *), let palette, !palette.isEmpty {
                    meshEntry(palette: palette)
                }

                if let palette, !palette.isEmpty {
                    animatedEntry(palette: palette)
                }

                if #available(iOS 26, *), let palette, !palette.isEmpty {
                    insightsEntry(palette: palette)
                }
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.headline)
            .padding(.top, 4)
    }

    @ViewBuilder
    private func thumbnailMeshEntry(imageData: Data, image: UIImage) -> some View {
        NavigationLink {
            ThumbnailMeshLabView(imageData: imageData, originalImage: image)
        } label: {
            HStack {
                Image(systemName: "square.grid.3x3.square")
                Text("Thumbnail Mesh")
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
            }
            .padding()
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func cardEntry(palette: Palette) -> some View {
        NavigationLink {
            CardLabView(palette: palette, swatches: swatches)
        } label: {
            HStack {
                Image(systemName: "wand.and.rays")
                Text("Generate Graphic")
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
            }
            .padding()
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func animatedEntry(palette: Palette) -> some View {
        NavigationLink {
            AnimatedLabView(palette: palette)
        } label: {
            HStack {
                Image(systemName: "sparkles")
                Text("Animate Graphic")
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
            }
            .padding()
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    @available(iOS 18.0, *)
    @ViewBuilder
    private func meshEntry(palette: Palette) -> some View {
        NavigationLink {
            MeshLabView(palette: palette)
        } label: {
            HStack {
                Image(systemName: "circle.grid.3x3.fill")
                Text("Generate Mesh Graphic")
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
            }
            .padding()
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    @available(iOS 26, *)
    @ViewBuilder
    private func insightsEntry(palette: Palette) -> some View {
        NavigationLink {
            InsightsLabView(palette: palette)
        } label: {
            HStack {
                Image(systemName: "text.bubble")
                Text("Generate Insights")
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
            }
            .padding()
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    private var photoPicker: some View {
        PhotosPicker(
            selection: $pickedItem,
            matching: .images,
            photoLibrary: .shared()
        ) {
            PhotoPickerLabel(hasImage: uiImage != nil)
        }
        .disabled(isExtracting)
    }

    private func loadImage(from item: PhotosPickerItem?) async {
        guard let item else { return }
        errorMessage = nil

        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                errorMessage = "Could not decode the selected photo."
                return
            }
            self.uiImage = image
            self.imageData = data
            triggerExtraction()
        } catch {
            errorMessage = "Could not load the selected photo: \(error)"
        }
    }

    private func triggerExtraction() {
        extractionTask?.cancel()
        extractionTask = Task { await runExtraction() }
    }

    private func runExtraction() async {
        guard let imageData else { return }
        isExtracting = true
        defer { isExtracting = false }
        errorMessage = nil

        do {
            let clock = ContinuousClock()
            let start = clock.now
            let result = try await extractor.paletteAndSwatches(from: .data(imageData), configuration: configuration)
            let duration = start.duration(to: clock.now)
            try Task.checkCancellation()

            self.palette = result.palette
            self.swatches = result.swatches
            self.extractionDuration = duration
        } catch is CancellationError {
            // Superseded by a newer extraction; keep previous state visible.
        } catch {
            errorMessage = "Extraction failed: \(error)"
        }
    }
}
