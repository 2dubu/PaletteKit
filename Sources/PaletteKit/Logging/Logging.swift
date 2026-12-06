import Foundation
import os

enum PaletteKitLog {
    static let subsystem = "com.paletteKit"
    static let extraction = Logger(subsystem: subsystem, category: "extraction")
    static let signposter = OSSignposter(subsystem: subsystem, category: .pointsOfInterest)
}
