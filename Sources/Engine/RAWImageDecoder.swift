import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UIKit

struct RAWStageCacheKey: Equatable {
    let photoID: UUID
    let scaleBucket: Int
    let exposureMilli: Int
    let wbPreset: WBPreset
    let tempDeci: Int
    let tintDeci: Int
    let nrLumaDeci: Int
    let nrColorDeci: Int

    init(photoID: UUID, scaleFactor: Float, settings: EditSettings) {
        self.photoID = photoID
        self.scaleBucket = Int((scaleFactor * 1000).rounded())
        self.exposureMilli = Int((settings.exposure * 1000).rounded())
        self.wbPreset = settings.wbPreset
        self.tempDeci = Int((settings.temperature * 10).rounded())
        self.tintDeci = Int((settings.tint * 10).rounded())
        self.nrLumaDeci = Int((settings.noiseReductionLuma * 10).rounded())
        self.nrColorDeci = Int((settings.noiseReductionColor * 10).rounded())
    }
}

final class RAWImageDecoder {
    static let shared = RAWImageDecoder()

    private let lock = NSLock()
    private var cachedFilterURL: URL?
    private var cachedRAWFilter: CIRAWFilter?
    private var cachedAsShotTemp: Float = 5500
    private var cachedAsShotTint: Float = 0

    private var cachedOutputKey: RAWStageCacheKey?
    private var cachedOutputImage: CIImage?

    private init() {}

    func clearCache() {
        lock.lock()
        cachedFilterURL = nil
        cachedRAWFilter = nil
        cachedOutputKey = nil
        cachedOutputImage = nil
        lock.unlock()
    }

    // MARK: - Fast EXIF & Sensor Metadata Extraction (Zero Full Decode)

    func extractMetadata(from url: URL) -> ExifSummary {
        var summary = ExifSummary()
        let opts: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let src = CGImageSourceCreateWithURL(url as CFURL, opts as CFDictionary),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, opts as CFDictionary) as? [CFString: Any] else {
            return summary
        }

        var w = (props[kCGImagePropertyPixelWidth] as? Int) ?? 0
        var h = (props[kCGImagePropertyPixelHeight] as? Int) ?? 0
        if let orient = props[kCGImagePropertyOrientation] as? UInt32,
           orient >= 5 && orient <= 8 {
            swap(&w, &h)
        }
        summary.pixelWidth = w
        summary.pixelHeight = h

        if let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            let make = (tiff[kCGImagePropertyTIFFMake] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let model = (tiff[kCGImagePropertyTIFFModel] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !model.isEmpty {
                if !make.isEmpty && !model.lowercased().hasPrefix(make.lowercased()) {
                    summary.cameraModel = "\(make) \(model)"
                } else {
                    summary.cameraModel = model
                }
            } else {
                summary.cameraModel = make
            }
            if let dt = tiff[kCGImagePropertyTIFFDateTime] as? String {
                summary.dateTaken = dt
            }
        }

        if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            if let lens = exif[kCGImagePropertyExifLensModel] as? String {
                summary.lensModel = lens.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if let isos = exif[kCGImagePropertyExifISOSpeedRatings] as? [Int], let firstISO = isos.first {
                summary.iso = firstISO
            } else if let isoNum = exif[kCGImagePropertyExifISOSpeedRatings] as? Int {
                summary.iso = isoNum
            }
            if let fn = exif[kCGImagePropertyExifFNumber] as? Double {
                summary.aperture = fn
            }
            if let fl = exif[kCGImagePropertyExifFocalLength] as? Double {
                summary.focalLength = fl
            }
            if let expTime = exif[kCGImagePropertyExifExposureTime] as? Double, expTime > 0 {
                if expTime >= 1.0 {
                    summary.shutterDisplay = String(format: "%.1fs", expTime)
                } else {
                    let denom = Int((1.0 / expTime).rounded())
                    summary.shutterDisplay = "1/\(max(1, denom))s"
                }
            }
            if let dto = exif[kCGImagePropertyExifDateTimeOriginal] as? String, !dto.isEmpty {
                summary.dateTaken = dto
            }
        }

        return summary
    }

    func copyRawPropertiesDictionary(from url: URL) -> [String: Any] {
        let opts: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let src = CGImageSourceCreateWithURL(url as CFURL, opts as CFDictionary),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, opts as CFDictionary) as? [String: Any] else {
            return [:]
        }
        return props
    }

    // MARK: - Ultra-Fast CR2 / RAW Thumbnail Extraction

    func generateThumbnail(from url: URL, maxPixelSize: Int = 520) -> UIImage? {
        let srcOpts: [CFString: Any] = [kCGImageSourceShouldCache: false]
        if let src = CGImageSourceCreateWithURL(url as CFURL, srcOpts as CFDictionary) {
            // 1. Embedded preview extraction (instant <15ms for Canon .CR2 / .CR3 / .NEF / .ARW)
            let fastOpts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
            ]
            if let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, fastOpts as CFDictionary) {
                return UIImage(cgImage: cg)
            }

            // 2. Full decode thumbnail via ImageIO
            let fullOpts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
            ]
            if let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, fullOpts as CFDictionary) {
                return UIImage(cgImage: cg)
            }
        }

        // 3. CIRAWFilter low-scale GPU fallback
        if let rawFilter = CIRAWFilter(imageURL: url) {
            rawFilter.scaleFactor = 0.18
            if let ci = rawFilter.outputImage {
                let normalized = Self.normalizeOrigin(ci)
                if let cg = DevelopRenderEngine.shared.previewContext.createCGImage(normalized, from: normalized.extent) {
                    return UIImage(cgImage: cg)
                }
            }
        }

        return nil
    }

    // MARK: - 16-bit Linear CR2 & RAW Decoding via CIRAWFilter

    func decodeImage(
        photoID: UUID,
        url: URL,
        isRAW: Bool,
        knownPixelSize: CGSize,
        settings: EditSettings,
        maxDimension: CGFloat?,
        useInteractiveCache: Bool
    ) -> (image: CIImage, appliedRAWStage: Bool)? {
        let longEdge: CGFloat = {
            let known = max(knownPixelSize.width, knownPixelSize.height)
            if known > 100 { return known }
            let meta = extractMetadata(from: url)
            let fallback = CGFloat(max(meta.pixelWidth, meta.pixelHeight))
            return fallback > 100 ? fallback : 4000
        }()

        let desiredScale: Float = {
            guard let maxDim = maxDimension, longEdge > maxDim else { return 1.0 }
            return Float(min(1.0, max(0.20, maxDim / longEdge)))
        }()

        // Try native CIRAWFilter first for Canon .CR2 and all Camera RAW formats
        if isRAW || PhotoItem.supportedRAWExtensions.contains(url.pathExtension.lowercased()) {
            if useInteractiveCache {
                let key = RAWStageCacheKey(photoID: photoID, scaleFactor: desiredScale, settings: settings)
                lock.lock()
                if cachedOutputKey == key, let hit = cachedOutputImage {
                    lock.unlock()
                    return (hit, true)
                }
                lock.unlock()

                if let decoded = decodeWithCIRAWFilter(
                    url: url,
                    scaleFactor: desiredScale,
                    settings: settings,
                    reuseCachedFilter: true
                ) {
                    lock.lock()
                    cachedOutputKey = key
                    cachedOutputImage = decoded
                    lock.unlock()
                    return (decoded, true)
                }
            } else {
                if let decoded = decodeWithCIRAWFilter(
                    url: url,
                    scaleFactor: desiredScale,
                    settings: settings,
                    reuseCachedFilter: false
                ) {
                    return (decoded, true)
                }
            }
        }

        // Standard / Fallback decoder (JPEG, HEIC, PNG, TIFF, or fallback RAW)
        if let maxDim = maxDimension {
            let srcOpts: [CFString: Any] = [kCGImageSourceShouldCache: false]
            if let src = CGImageSourceCreateWithURL(url as CFURL, srcOpts as CFDictionary) {
                let thumbOpts: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceShouldCacheImmediately: true,
                    kCGImageSourceThumbnailMaxPixelSize: Int(maxDim)
                ]
                if let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, thumbOpts as CFDictionary) {
                    return (Self.normalizeOrigin(CIImage(cgImage: cg)), false)
                }
            }
        }

        if let ci = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) {
            var out = Self.normalizeOrigin(ci)
            if let maxDim = maxDimension {
                let curLong = max(out.extent.width, out.extent.height)
                if curLong > maxDim, curLong > 0 {
                    let s = maxDim / curLong
                    out = Self.normalizeOrigin(out.transformed(by: CGAffineTransform(scaleX: s, y: s)))
                }
            }
            return (out, false)
        }

        return nil
    }

    private func decodeWithCIRAWFilter(
        url: URL,
        scaleFactor: Float,
        settings: EditSettings,
        reuseCachedFilter: Bool
    ) -> CIImage? {
        let filter: CIRAWFilter
        var asShotTemp: Float = 5500
        var asShotTint: Float = 0

        if reuseCachedFilter {
            lock.lock()
            if cachedFilterURL == url, let existing = cachedRAWFilter {
                filter = existing
                asShotTemp = cachedAsShotTemp
                asShotTint = cachedAsShotTint
                lock.unlock()
            } else {
                lock.unlock()
                guard let fresh = CIRAWFilter(imageURL: url) else { return nil }
                let initTemp = fresh.neutralTemperature > 1000 ? fresh.neutralTemperature : 5500
                let initTint = fresh.neutralTint
                lock.lock()
                cachedFilterURL = url
                cachedRAWFilter = fresh
                cachedAsShotTemp = initTemp
                cachedAsShotTint = initTint
                filter = fresh
                asShotTemp = initTemp
                asShotTint = initTint
                lock.unlock()
            }
        } else {
            guard let fresh = CIRAWFilter(imageURL: url) else { return nil }
            filter = fresh
            asShotTemp = fresh.neutralTemperature > 1000 ? fresh.neutralTemperature : 5500
            asShotTint = fresh.neutralTint
        }

        filter.scaleFactor = scaleFactor
        filter.exposure = Float(settings.exposure)

        let baseTemp = settings.wbPreset.targetKelvin ?? asShotTemp
        let baseTint = settings.wbPreset.targetTint ?? asShotTint
        filter.neutralTemperature = min(max(baseTemp + Float(settings.temperature) * 36.0, 2000.0), 25000.0)
        filter.neutralTint = min(max(baseTint + Float(settings.tint) * 1.25, -150.0), 150.0)

        if filter.isLuminanceNoiseReductionSupported {
            filter.luminanceNoiseReductionAmount = Float(min(max(settings.noiseReductionLuma / 100.0, 0.0), 1.0))
        }
        if filter.isColorNoiseReductionSupported {
            if settings.noiseReductionColor > 0.1 {
                filter.colorNoiseReductionAmount = Float(min(max(settings.noiseReductionColor / 100.0, 0.0), 1.0))
            }
        }

        guard let out = filter.outputImage, out.extent.width > 0, out.extent.height > 0 else {
            return nil
        }
        return Self.normalizeOrigin(out)
    }

    static func normalizeOrigin(_ image: CIImage) -> CIImage {
        let ext = image.extent
        guard !ext.isInfinite, (abs(ext.origin.x) > 0.001 || abs(ext.origin.y) > 0.001) else {
            return image
        }
        return image.transformed(by: CGAffineTransform(translationX: -ext.origin.x, y: -ext.origin.y))
    }
}
