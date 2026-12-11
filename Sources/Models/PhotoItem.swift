import Foundation

enum PhotoFlagStatus: Int, Codable, CaseIterable {
    case unflagged = 0
    case picked = 1
    case rejected = -1
}

struct ExifSummary: Codable, Equatable {
    var cameraModel: String = ""
    var lensModel: String = ""
    var iso: Int?
    var aperture: Double?
    var shutterDisplay: String = ""
    var focalLength: Double?
    var pixelWidth: Int = 0
    var pixelHeight: Int = 0
    var dateTaken: String = ""

    var compactTechnicalLine: String {
        var parts: [String] = []
        if let fl = focalLength, fl > 0 {
            parts.append("\(Int(fl.rounded()))mm")
        }
        if let f = aperture, f > 0 {
            parts.append(String(format: "f/%.1f", f))
        }
        if !shutterDisplay.isEmpty {
            parts.append(shutterDisplay)
        }
        if let iso = iso, iso > 0 {
            parts.append("ISO \(iso)")
        }
        return parts.joined(separator: " • ")
    }

    var resolutionLine: String {
        guard pixelWidth > 0, pixelHeight > 0 else { return "" }
        let mp = Double(pixelWidth * pixelHeight) / 1_000_000.0
        return String(format: "%d×%d (%.1f MP)", pixelWidth, pixelHeight, mp)
    }
}

struct PhotoItem: Identifiable, Codable, Equatable {
    let id: UUID
    var originalFilename: String
    var storedFilename: String
    var thumbnailFilename: String
    var fileExtension: String
    var isRAW: Bool
    var fileSizeBytes: Int64
    var importedAt: Date
    var flag: PhotoFlagStatus = .unflagged
    var rating: Int = 0 // 0...5
    var exif: ExifSummary = ExifSummary()
    var settings: EditSettings = EditSettings()

    var formatBadge: String {
        let ext = fileExtension.uppercased()
        if ext == "CR2" { return "RAW • CR2" }
        if ext == "CR3" { return "RAW • CR3" }
        if isRAW { return "RAW • \(ext)" }
        return ext.isEmpty ? "IMG" : ext
    }

    var isCanonCR2: Bool {
        fileExtension.lowercased() == "cr2"
    }

    static let supportedRAWExtensions: Set<String> = [
        "cr2", "cr3", "crw", "dng", "nef", "nrw", "arw", "srf", "sr2",
        "raf", "orf", "rw2", "pef", "srw", "3fr", "fff", "iiq", "mos", "raw", "rwl"
    ]

    static let supportedImageExtensions: Set<String> = supportedRAWExtensions.union([
        "jpg", "jpeg", "heic", "heif", "png", "tif", "tiff", "webp", "bmp"
    ])
}
