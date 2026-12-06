import PaletteKit
import SwiftUI
import UIKit

/// Shows an image next to the ``ThumbnailMesh`` placeholder fitted to it.
struct ThumbnailMeshLabView: View {
    let imageData: Data
    let originalImage: UIImage

    @State private var grid: Grid = .fourByFour
    @State private var mesh: ThumbnailMesh?
    @State private var fitDuration: Duration?
    @State private var errorMessage: String?

    enum Grid: String, CaseIterable, Identifiable {
        case threeByThree = "3×3"
        case fourByThree = "4×3"
        case fourByFour = "4×4"
        case sixBySix = "6×6"

        var id: String { rawValue }

        /// Control points along the image's longer and shorter sides.
        var sides: (long: Int, short: Int) {
            switch self {
            case .threeByThree: return (3, 3)
            case .fourByThree: return (4, 3)
            case .fourByFour: return (4, 4)
            case .sixBySix: return (6, 6)
            }
        }
    }

    private var aspectRatio: CGFloat {
        originalImage.size.height > 0 ? originalImage.size.width / originalImage.size.height : 1
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 12) {
                    tile("Original") {
                        Image(uiImage: originalImage).resizable()
                    }
                    tile("Placeholder") {
                        if let mesh {
                            ThumbnailMeshGraphic(mesh)
                        } else {
                            Color.secondary.opacity(0.15)
                        }
                    }
                }

                Picker("Grid size", selection: $grid) {
                    ForEach(Grid.allCases) { grid in
                        Text(grid.rawValue).tag(grid)
                    }
                }
                .pickerStyle(.segmented)

                if let mesh {
                    details(for: mesh)
                }
                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            .padding()
        }
        .navigationTitle("Thumbnail Mesh")
        .task(id: grid) { await fit() }
    }

    private func tile(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 6) {
            content()
                .aspectRatio(aspectRatio, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func details(for mesh: ThumbnailMesh) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            LabeledContent("Size", value: "\(mesh.data.count) bytes")
            if let fitDuration {
                LabeledContent("Fit time") {
                    Text(fitDuration.formatted(.units(allowed: [.milliseconds], fractionalPart: .show(length: 1))))
                        .monospacedDigit()
                }
            }
            let encoded = mesh.data.base64EncodedString()
            Text(encoded)
                .font(.caption.monospaced())
                .textSelection(.enabled)
            Button {
                UIPasteboard.general.string = encoded
            } label: {
                Label("Copy Base64", systemImage: "doc.on.doc")
            }
        }
        .font(.footnote)
        .padding()
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }

    private func fit() async {
        let isLandscape = originalImage.size.width >= originalImage.size.height
        let sides = grid.sides
        do {
            let clock = ContinuousClock()
            let start = clock.now
            let fitted = try await ThumbnailMesh(
                fitting: .data(imageData),
                columns: isLandscape ? sides.long : sides.short,
                rows: isLandscape ? sides.short : sides.long
            )
            let duration = start.duration(to: clock.now)
            try Task.checkCancellation()
            mesh = fitted
            fitDuration = duration
            errorMessage = nil
        } catch is CancellationError {
            // Superseded by a newer grid size.
        } catch {
            errorMessage = "Could not fit a mesh: \(error)"
        }
    }
}
