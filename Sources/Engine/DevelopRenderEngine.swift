import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import Metal
import UIKit
import UniformTypeIdentifiers

struct HistogramData: Equatable {
    var red: [Float]
    var green: [Float]
    var blue: [Float]
    var luma: [Float]

    static let empty = HistogramData(
        red: Array(repeating: 0, count: 64),
        green: Array(repeating: 0, count: 64),
        blue: Array(repeating: 0, count: 64),
        luma: Array(repeating: 0, count: 64)
    )
}

enum ExportFormatOption: String, CaseIterable, Identifiable {
    case jpeg95 = "jpg_95"
    case jpeg80 = "jpg_80"
    case png = "png"
    case tiff16 = "tiff_16"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .jpeg95: return "JPEG Chất lượng cao (95%)"
        case .jpeg80: return "JPEG Nhẹ chia sẻ nhanh (80%)"
        case .png: return "PNG Không nén"
        case .tiff16: return "TIFF 16-bit (In ấn / Hậu kỳ)"
        }
    }

    var fileExtension: String {
        switch self {
        case .jpeg95, .jpeg80: return "jpg"
        case .png: return "png"
        case .tiff16: return "tiff"
        }
    }
}

enum ExportSizingOption: String, CaseIterable, Identifiable {
    case original = "original"
    case longEdge4096 = "4096"
    case longEdge2560 = "2560"
    case longEdge1920 = "1920"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .original: return "Độ phân giải gốc (Full RAW/MP)"
        case .longEdge4096: return "Cạnh dài 4096 px (4K)"
        case .longEdge2560: return "Cạnh dài 2560 px (2.5K)"
        case .longEdge1920: return "Cạnh dài 1920 px (Full HD)"
        }
    }

    var maxDimension: CGFloat? {
        switch self {
        case .original: return nil
        case .longEdge4096: return 4096
        case .longEdge2560: return 2560
        case .longEdge1920: return 1920
        }
    }
}

final class DevelopRenderEngine {
    static let shared = DevelopRenderEngine()

    let device: MTLDevice?
    let previewContext: CIContext
    private let workingSpace: CGColorSpace
    private let displaySpace: CGColorSpace
    private let srgbSpace: CGColorSpace

    private init() {
        let dev = MTLCreateSystemDefaultDevice()
        self.device = dev
        let srgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let extSRGB = CGColorSpace(name: CGColorSpace.extendedSRGB) ?? srgb
        let p3 = CGColorSpace(name: CGColorSpace.displayP3) ?? srgb
        self.srgbSpace = srgb
        self.workingSpace = extSRGB
        self.displaySpace = p3

        let opts: [CIContextOption: Any] = [
            .workingColorSpace: extSRGB,
            .outputColorSpace: p3,
            .workingFormat: CIFormat.RGBAh,
            .cacheIntermediates: true
        ]
        if let dev {
            self.previewContext = CIContext(mtlDevice: dev, options: opts)
        } else {
            self.previewContext = CIContext(options: opts)
        }
    }

    func makeExportContext() -> CIContext {
        let opts: [CIContextOption: Any] = [
            .workingColorSpace: workingSpace,
            .outputColorSpace: srgbSpace,
            .workingFormat: CIFormat.RGBAh,
            .cacheIntermediates: false
        ]
        if let dev = device {
            return CIContext(mtlDevice: dev, options: opts)
        }
        return CIContext(options: opts)
    }

    // MARK: - Interactive Preview Rendering

    func renderPreview(
        photo: PhotoItem,
        fileURL: URL,
        settings: EditSettings,
        includeCrop: Bool = true,
        maxDimension: CGFloat = 1900
    ) -> (uiImage: UIImage, histogram: HistogramData, geometryBaseImage: UIImage?)? {
        var clean = settings
        clean.ensureValidHSLCount()

        let knownSize = CGSize(width: photo.exif.pixelWidth, height: photo.exif.pixelHeight)
        guard let decoded = RAWImageDecoder.shared.decodeImage(
            photoID: photo.id,
            url: fileURL,
            isRAW: photo.isRAW,
            knownPixelSize: knownSize,
            settings: clean,
            maxDimension: maxDimension,
            useInteractiveCache: true
        ) else {
            return nil
        }

        let toned = applyColorAndDetailPipeline(
            decoded.image,
            settings: clean,
            appliedRAWStage: decoded.appliedRAWStage
        )

        var uncroppedUIImage: UIImage? = nil
        if !includeCrop {
            let rotatedOnly = applyOrientationOnly(toned, settings: clean)
            let postFX = applyPostCropEffects(rotatedOnly, settings: clean)
            guard let cg = previewContext.createCGImage(postFX, from: postFX.extent) else { return nil }
            let ui = UIImage(cgImage: cg)
            let hist = computeHistogram(from: postFX)
            return (ui, hist, ui)
        }

        let cropped = applyGeometryAndCrop(toned, settings: clean)
        let finalCI = applyPostCropEffects(cropped, settings: clean)
        guard let cg = previewContext.createCGImage(finalCI, from: finalCI.extent) else {
            return nil
        }
        let hist = computeHistogram(from: finalCI)
        return (UIImage(cgImage: cg), hist, uncroppedUIImage)
    }

    func renderOriginalPreview(
        photo: PhotoItem,
        fileURL: URL,
        maxDimension: CGFloat = 1900
    ) -> UIImage? {
        let baseSettings = EditSettings()
        let knownSize = CGSize(width: photo.exif.pixelWidth, height: photo.exif.pixelHeight)
        guard let decoded = RAWImageDecoder.shared.decodeImage(
            photoID: photo.id,
            url: fileURL,
            isRAW: photo.isRAW,
            knownPixelSize: knownSize,
            settings: baseSettings,
            maxDimension: maxDimension,
            useInteractiveCache: false
        ) else {
            return nil
        }
        guard let cg = previewContext.createCGImage(decoded.image, from: decoded.image.extent) else {
            return nil
        }
        return UIImage(cgImage: cg)
    }

    // MARK: - Full Resolution Export (Single & Batch)

    func renderExportData(
        photo: PhotoItem,
        fileURL: URL,
        format: ExportFormatOption,
        sizing: ExportSizingOption
    ) -> Data? {
        return autoreleasepool {
            var clean = photo.settings
            clean.ensureValidHSLCount()

            let knownSize = CGSize(width: photo.exif.pixelWidth, height: photo.exif.pixelHeight)
            guard let decoded = RAWImageDecoder.shared.decodeImage(
                photoID: photo.id,
                url: fileURL,
                isRAW: photo.isRAW,
                knownPixelSize: knownSize,
                settings: clean,
                maxDimension: sizing.maxDimension,
                useInteractiveCache: false
            ) else {
                return nil
            }

            let toned = applyColorAndDetailPipeline(
                decoded.image,
                settings: clean,
                appliedRAWStage: decoded.appliedRAWStage
            )
            let cropped = applyGeometryAndCrop(toned, settings: clean)
            var finalCI = applyPostCropEffects(cropped, settings: clean)

            if let maxDim = sizing.maxDimension {
                let longEdge = max(finalCI.extent.width, finalCI.extent.height)
                if longEdge > maxDim, longEdge > 0 {
                    let s = maxDim / longEdge
                    finalCI = RAWImageDecoder.normalizeOrigin(finalCI.transformed(by: CGAffineTransform(scaleX: s, y: s)))
                }
            }

            let exportCtx = makeExportContext()
            var rawProps = RAWImageDecoder.shared.copyRawPropertiesDictionary(from: fileURL)
            rawProps[kCGImagePropertyOrientation as String] = 1

            switch format {
            case .jpeg95:
                return encodeWithImageIO(ciImage: finalCI, context: exportCtx, utType: UTType.jpeg.identifier, quality: 0.95, metadata: rawProps)
            case .jpeg80:
                return encodeWithImageIO(ciImage: finalCI, context: exportCtx, utType: UTType.jpeg.identifier, quality: 0.80, metadata: rawProps)
            case .png:
                return encodeWithImageIO(ciImage: finalCI, context: exportCtx, utType: UTType.png.identifier, quality: nil, metadata: rawProps)
            case .tiff16:
                return exportCtx.tiffRepresentation(of: finalCI, format: .RGBA16, colorSpace: srgbSpace, options: [:])
            }
        }
    }

    private func encodeWithImageIO(
        ciImage: CIImage,
        context: CIContext,
        utType: String,
        quality: Double?,
        metadata: [String: Any]
    ) -> Data? {
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else {
            return nil
        }
        let outData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(outData, utType as CFString, 1, nil) else {
            return nil
        }
        var props = metadata
        if let q = quality {
            props[kCGImageDestinationLossyCompressionQuality as String] = q
        }
        props[kCGImagePropertyPixelWidth as String] = cgImage.width
        props[kCGImagePropertyPixelHeight as String] = cgImage.height
        CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return outData as Data
    }

    // MARK: - Complete CoreImage + Metal 16-bit Pipeline

    func applyColorAndDetailPipeline(
        _ input: CIImage,
        settings: EditSettings,
        appliedRAWStage: Bool
    ) -> CIImage {
        var img = RAWImageDecoder.normalizeOrigin(input)
        let extent = img.extent
        guard extent.width > 1, extent.height > 1 else { return img }

        // 0. Fallback Exposure, WB & NR for Non-RAW (JPEG / PNG / HEIC)
        if !appliedRAWStage {
            if abs(settings.exposure) > 0.005 {
                let exp = CIFilter.exposureAdjust()
                exp.inputImage = img
                exp.ev = Float(settings.exposure)
                img = exp.outputImage ?? img
            }

            let presetDeltaTemp: Double = {
                guard let targetK = settings.wbPreset.targetKelvin else { return 0 }
                return Double(targetK - 5500) / 36.0
            }()
            let presetDeltaTint: Double = {
                guard let targetT = settings.wbPreset.targetTint else { return 0 }
                return Double(targetT)
            }()
            let totalTemp = settings.temperature + presetDeltaTemp
            let totalTint = settings.tint + presetDeltaTint

            if abs(totalTemp) > 0.1 || abs(totalTint) > 0.1 {
                let wb = CIFilter.temperatureAndTint()
                wb.inputImage = img
                // In CITemperatureAndTint: neutral < targetNeutral warms image, neutral > targetNeutral cools image
                wb.neutral = CIVector(x: CGFloat(6500 - totalTemp * 26.0), y: CGFloat(-totalTint * 0.65))
                wb.targetNeutral = CIVector(x: 6500, y: 0)
                img = wb.outputImage ?? img
            }

            if settings.noiseReductionLuma > 0.5 {
                let nr = CIFilter.noiseReduction()
                nr.inputImage = img
                nr.noiseLevel = Float(settings.noiseReductionLuma / 100.0) * 0.045
                nr.sharpness = 0.40
                img = (nr.outputImage ?? img).cropped(to: extent)
            }
        }

        // 1. Spatial Highlight & Shadow Local Recovery
        if settings.highlights < -0.5 || abs(settings.shadows) > 0.5 {
            let hs = CIFilter.highlightShadowAdjust()
            hs.inputImage = img
            if settings.highlights < 0 {
                hs.highlightAmount = Float(max(0.25, 1.0 + (settings.highlights / 100.0) * 0.65))
            } else {
                hs.highlightAmount = 1.0
            }
            hs.shadowAmount = Float((settings.shadows / 100.0) * 0.48)
            img = hs.outputImage ?? img
        }

        // 2. Parametric Tone Mapping (Highlights, Shadows, Whites, Blacks, Filmic Contrast)
        if abs(settings.contrast) > 0.2 ||
           abs(settings.highlights) > 0.2 ||
           abs(settings.shadows) > 0.2 ||
           abs(settings.whites) > 0.2 ||
           abs(settings.blacks) > 0.2 {
            if let kernel = MetalKernelRegistry.shared.lightroomToneMap {
                let args: [Any] = [
                    img,
                    Float(settings.contrast / 100.0),
                    Float(settings.highlights / 100.0),
                    Float(settings.shadows / 100.0),
                    Float(settings.whites / 100.0),
                    Float(settings.blacks / 100.0)
                ]
                img = kernel.apply(extent: img.extent, arguments: args) ?? img
            } else {
                let cc = CIFilter.colorControls()
                cc.inputImage = img
                cc.contrast = Float(1.0 + (settings.contrast / 100.0) * 0.35)
                cc.brightness = Float((settings.whites + settings.blacks) / 1000.0)
                img = cc.outputImage ?? img
            }
        }

        // 3. Atmospheric Dehaze & Matte Fade
        if abs(settings.dehaze) > 0.2 || settings.fade > 0.2 {
            if let kernel = MetalKernelRegistry.shared.dehazeAndFade {
                let args: [Any] = [
                    img,
                    Float(settings.dehaze / 100.0),
                    Float(settings.fade / 100.0)
                ]
                img = kernel.apply(extent: img.extent, arguments: args) ?? img
            }
        }

        // 4. Tone Curves (Master RGB + R / G / B Channels)
        if !settings.rgbCurve.isLinear {
            img = applySingleToneCurve(img, curve: settings.rgbCurve)
        }
        if !settings.redCurve.isLinear || !settings.greenCurve.isLinear || !settings.blueCurve.isLinear {
            img = applyPerChannelRGBCurves(
                img,
                red: settings.redCurve,
                green: settings.greenCurve,
                blue: settings.blueCurve
            )
        }

        // 5. Texture & Clarity (Resolution-Relative Local Micro & Midtone Contrast)
        let scaleUnit = max(1.0, max(extent.width, extent.height) / 1600.0)
        if abs(settings.texture) > 0.5 {
            if settings.texture > 0 {
                let tex = CIFilter.unsharpMask()
                tex.inputImage = img
                tex.radius = Float(1.8 * scaleUnit)
                tex.intensity = Float((settings.texture / 100.0) * 0.65)
                img = (tex.outputImage ?? img).cropped(to: extent)
            } else {
                // Smooth skin / surface micro-texture gently
                let amt = CGFloat(min(1.0, -settings.texture / 100.0) * 0.42)
                let blurred = img.clampedToExtent()
                    .applyingGaussianBlur(sigma: Double(1.6 * scaleUnit))
                    .cropped(to: extent)
                img = blendImages(base: img, overlay: blurred, opacity: amt)
            }
        }

        if abs(settings.clarity) > 0.5 {
            if settings.clarity > 0 {
                let cl = CIFilter.unsharpMask()
                cl.inputImage = img
                cl.radius = Float(16.0 * scaleUnit)
                cl.intensity = Float((settings.clarity / 100.0) * 0.52)
                img = (cl.outputImage ?? img).cropped(to: extent)
            } else {
                let amt = CGFloat(min(1.0, -settings.clarity / 100.0) * 0.35)
                let soft = img.clampedToExtent()
                    .applyingGaussianBlur(sigma: Double(10.0 * scaleUnit))
                    .cropped(to: extent)
                img = blendImages(base: img, overlay: soft, opacity: amt)
            }
        }

        // 6. Vibrance & Global Saturation
        if !settings.isBlackAndWhite {
            if abs(settings.vibrance) > 0.5 {
                let vib = CIFilter.vibrance()
                vib.inputImage = img
                vib.amount = Float(settings.vibrance / 100.0)
                img = vib.outputImage ?? img
            }
            if abs(settings.saturation) > 0.5 {
                let cc = CIFilter.colorControls()
                cc.inputImage = img
                cc.saturation = Float(max(0.0, 1.0 + settings.saturation / 100.0))
                img = cc.outputImage ?? img
            }
        }

        // 7. 8-Channel HSL Color Mixer & B&W Filter Mix
        if settings.isBlackAndWhite || settings.hasHSLChanges {
            let h = settings.hsl
            if h.count >= 8, let kernel = MetalKernelRegistry.shared.hsl8ChannelMixer {
                let hue1 = CIVector(x: CGFloat(h[0].hue / 100.0), y: CGFloat(h[1].hue / 100.0), z: CGFloat(h[2].hue / 100.0), w: CGFloat(h[3].hue / 100.0))
                let hue2 = CIVector(x: CGFloat(h[4].hue / 100.0), y: CGFloat(h[5].hue / 100.0), z: CGFloat(h[6].hue / 100.0), w: CGFloat(h[7].hue / 100.0))
                let sat1 = CIVector(x: CGFloat(h[0].saturation / 100.0), y: CGFloat(h[1].saturation / 100.0), z: CGFloat(h[2].saturation / 100.0), w: CGFloat(h[3].saturation / 100.0))
                let sat2 = CIVector(x: CGFloat(h[4].saturation / 100.0), y: CGFloat(h[5].saturation / 100.0), z: CGFloat(h[6].saturation / 100.0), w: CGFloat(h[7].saturation / 100.0))
                let lum1 = CIVector(x: CGFloat(h[0].luminance / 100.0), y: CGFloat(h[1].luminance / 100.0), z: CGFloat(h[2].luminance / 100.0), w: CGFloat(h[3].luminance / 100.0))
                let lum2 = CIVector(x: CGFloat(h[4].luminance / 100.0), y: CGFloat(h[5].luminance / 100.0), z: CGFloat(h[6].luminance / 100.0), w: CGFloat(h[7].luminance / 100.0))
                let bwFlag: Float = settings.isBlackAndWhite ? 1.0 : 0.0
                let args: [Any] = [img, hue1, hue2, sat1, sat2, lum1, lum2, bwFlag]
                img = kernel.apply(extent: img.extent, arguments: args) ?? img
            } else if settings.isBlackAndWhite {
                let mono = CIFilter.photoEffectMono()
                mono.inputImage = img
                img = mono.outputImage ?? img
            }
        }

        // 8. Split-Toning / Color Grading
        if settings.shadowTintSat > 0.5 || settings.highlightTintSat > 0.5,
           let kernel = MetalKernelRegistry.shared.splitToneGrading {
            let shRGB = hueToRGB(degrees: settings.shadowTintHue)
            let hiRGB = hueToRGB(degrees: settings.highlightTintHue)
            let shVec = CIVector(x: shRGB.0, y: shRGB.1, z: shRGB.2, w: CGFloat(settings.shadowTintSat / 100.0))
            let hiVec = CIVector(x: hiRGB.0, y: hiRGB.1, z: hiRGB.2, w: CGFloat(settings.highlightTintSat / 100.0))
            let args: [Any] = [img, shVec, hiVec, Float(settings.splitBalance / 100.0)]
            img = kernel.apply(extent: img.extent, arguments: args) ?? img
        }

        // 9. Detail Sharpening
        if settings.sharpening > 0.5 {
            let sharp = CIFilter.unsharpMask()
            sharp.inputImage = img
            sharp.radius = Float(settings.sharpenRadius * Double(scaleUnit))
            sharp.intensity = Float((settings.sharpening / 100.0) * 1.10)
            img = (sharp.outputImage ?? img).cropped(to: extent)
        }

        return RAWImageDecoder.normalizeOrigin(img.cropped(to: extent))
    }

    // MARK: - Geometry, Inscribed Straighten, and Crop

    func applyOrientationOnly(_ input: CIImage, settings: EditSettings) -> CIImage {
        var img = RAWImageDecoder.normalizeOrigin(input)

        if settings.flipHorizontal {
            img = img.transformed(by: CGAffineTransform(scaleX: -1, y: 1))
            img = RAWImageDecoder.normalizeOrigin(img)
        }
        if settings.flipVertical {
            img = img.transformed(by: CGAffineTransform(scaleX: 1, y: -1))
            img = RAWImageDecoder.normalizeOrigin(img)
        }

        let turns = ((settings.quarterTurns % 4) + 4) % 4
        for _ in 0..<turns {
            // 90 degrees clockwise in CoreImage bottom-up coordinates = -pi/2
            img = img.transformed(by: CGAffineTransform(rotationAngle: -.pi / 2))
            img = RAWImageDecoder.normalizeOrigin(img)
        }

        if abs(settings.straightenDegrees) > 0.02 {
            img = applyInscribedStraighten(img, degrees: settings.straightenDegrees)
        }

        return img
    }

    func applyGeometryAndCrop(_ input: CIImage, settings: EditSettings) -> CIImage {
        var img = applyOrientationOnly(input, settings: settings)
        let ext = img.extent
        guard ext.width > 2, ext.height > 2 else { return img }

        let crop = settings.cropRect.clamped()
        if !crop.isFull {
            let cw = max(2.0, ext.width * CGFloat(crop.width))
            let ch = max(2.0, ext.height * CGFloat(crop.height))
            let cx = ext.width * CGFloat(crop.x)
            // UI top-down y -> CoreImage bottom-up y
            let cy = ext.height * CGFloat(1.0 - crop.y - crop.height)
            let rect = CGRect(x: cx, y: cy, width: cw, height: ch).intersection(ext)
            if rect.width > 2, rect.height > 2 {
                img = RAWImageDecoder.normalizeOrigin(img.cropped(to: rect))
            }
        }
        return img
    }

    private func applyInscribedStraighten(_ input: CIImage, degrees: Double) -> CIImage {
        let W = input.extent.width
        let H = input.extent.height
        guard W > 4, H > 4 else { return input }

        let rad = CGFloat(degrees * .pi / 180.0)
        let sinA = abs(sin(rad))
        let cosA = abs(cos(rad))

        let shortSide = min(W, H)
        let longSide = max(W, H)

        let cropW: CGFloat
        let cropH: CGFloat
        if shortSide <= 2.0 * sinA * cosA * longSide || abs(cosA * cosA - sinA * sinA) < 1e-4 {
            let halfShort = 0.5 * shortSide
            if W >= H {
                cropW = halfShort / max(sinA, 1e-4)
                cropH = halfShort / max(cosA, 1e-4)
            } else {
                cropW = halfShort / max(cosA, 1e-4)
                cropH = halfShort / max(sinA, 1e-4)
            }
        } else {
            let cos2A = cosA * cosA - sinA * sinA
            cropW = (W * cosA - H * sinA) / cos2A
            cropH = (H * cosA - W * sinA) / cos2A
        }

        // Rotate around image center
        var t = CGAffineTransform(translationX: W * 0.5, y: H * 0.5)
        t = t.rotated(by: -rad)
        t = t.translatedBy(x: -W * 0.5, y: -H * 0.5)
        let rotated = input.transformed(by: t)

        let safeW = max(4.0, min(W, cropW))
        let safeH = max(4.0, min(H, cropH))
        let cropRect = CGRect(
            x: (W - safeW) * 0.5,
            y: (H - safeH) * 0.5,
            width: safeW,
            height: safeH
        )
        return RAWImageDecoder.normalizeOrigin(rotated.cropped(to: cropRect))
    }

    // MARK: - Post-Crop Vignette & Grain

    func applyPostCropEffects(_ input: CIImage, settings: EditSettings) -> CIImage {
        var img = RAWImageDecoder.normalizeOrigin(input)
        guard abs(settings.vignette) > 0.2 || settings.grain > 0.2 else { return img }

        if let kernel = MetalKernelRegistry.shared.vignetteAndGrain {
            let extVec = CIVector(cgRect: img.extent)
            let args: [Any] = [
                img,
                Float(settings.vignette / 100.0),
                Float(settings.vignetteMidpoint / 100.0),
                Float(settings.grain / 100.0),
                extVec
            ]
            img = kernel.apply(extent: img.extent, arguments: args) ?? img
        } else if abs(settings.vignette) > 0.2 {
            let vig = CIFilter.vignette()
            vig.inputImage = img
            vig.intensity = Float(-settings.vignette / 100.0 * 1.6)
            vig.radius = Float(1.0 + settings.vignetteMidpoint / 50.0)
            img = vig.outputImage ?? img
        }
        return img.cropped(to: input.extent)
    }

    // MARK: - Tone Curve Helpers

    private func applySingleToneCurve(_ image: CIImage, curve: CurvePoints) -> CIImage {
        let tc = CIFilter.toneCurve()
        tc.inputImage = image
        tc.point0 = CGPoint(x: 0.00, y: CGFloat(min(max(curve.p0, 0.0), 1.0)))
        tc.point1 = CGPoint(x: 0.25, y: CGFloat(min(max(curve.p1, 0.0), 1.0)))
        tc.point2 = CGPoint(x: 0.50, y: CGFloat(min(max(curve.p2, 0.0), 1.0)))
        tc.point3 = CGPoint(x: 0.75, y: CGFloat(min(max(curve.p3, 0.0), 1.0)))
        tc.point4 = CGPoint(x: 1.00, y: CGFloat(min(max(curve.p4, 0.0), 1.0)))
        return tc.outputImage ?? image
    }

    private func applyPerChannelRGBCurves(
        _ image: CIImage,
        red: CurvePoints,
        green: CurvePoints,
        blue: CurvePoints
    ) -> CIImage {
        let rCurved = red.isLinear ? image : applySingleToneCurve(image, curve: red)
        let gCurved = green.isLinear ? image : applySingleToneCurve(image, curve: green)
        let bCurved = blue.isLinear ? image : applySingleToneCurve(image, curve: blue)

        let rOnly = isolateChannel(rCurved, r: 1, g: 0, b: 0, keepAlpha: true)
        let gOnly = isolateChannel(gCurved, r: 0, g: 1, b: 0, keepAlpha: false)
        let bOnly = isolateChannel(bCurved, r: 0, g: 0, b: 1, keepAlpha: false)

        let add1 = CIFilter.additionCompositing()
        add1.inputImage = gOnly
        add1.backgroundImage = rOnly
        let rg = add1.outputImage ?? rOnly

        let add2 = CIFilter.additionCompositing()
        add2.inputImage = bOnly
        add2.backgroundImage = rg
        return (add2.outputImage ?? image).cropped(to: image.extent)
    }

    private func isolateChannel(_ image: CIImage, r: CGFloat, g: CGFloat, b: CGFloat, keepAlpha: Bool) -> CIImage {
        let cm = CIFilter.colorMatrix()
        cm.inputImage = image
        cm.rVector = CIVector(x: r, y: 0, z: 0, w: 0)
        cm.gVector = CIVector(x: 0, y: g, z: 0, w: 0)
        cm.bVector = CIVector(x: 0, y: 0, z: b, w: 0)
        cm.aVector = CIVector(x: 0, y: 0, z: 0, w: keepAlpha ? 1 : 0)
        return cm.outputImage ?? image
    }

    private func blendImages(base: CIImage, overlay: CIImage, opacity: CGFloat) -> CIImage {
        let cm = CIFilter.colorMatrix()
        cm.inputImage = overlay
        cm.aVector = CIVector(x: 0, y: 0, z: 0, w: min(max(opacity, 0.0), 1.0))
        guard let faded = cm.outputImage else { return base }
        let comp = CIFilter.sourceOverCompositing()
        comp.inputImage = faded
        comp.backgroundImage = base
        return (comp.outputImage ?? base).cropped(to: base.extent)
    }

    private func hueToRGB(degrees: Double) -> (CGFloat, CGFloat, CGFloat) {
        let h = ((degrees.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360) / 60.0
        let x = 1.0 - abs(h.truncatingRemainder(dividingBy: 2.0) - 1.0)
        let (r, g, b): (Double, Double, Double)
        switch Int(h) {
        case 0: (r, g, b) = (1, x, 0)
        case 1: (r, g, b) = (x, 1, 0)
        case 2: (r, g, b) = (0, 1, x)
        case 3: (r, g, b) = (0, x, 1)
        case 4: (r, g, b) = (x, 0, 1)
        default: (r, g, b) = (1, 0, x)
        }
        return (CGFloat(r), CGFloat(g), CGFloat(b))
    }

    // MARK: - Live RGB Histogram & 1-Tap Auto Tone Analyzer

    func computeHistogram(from image: CIImage) -> HistogramData {
        let ext = image.extent
        guard ext.width > 2, ext.height > 2 else { return .empty }

        let targetW = 128
        let targetH = 96
        let sx = CGFloat(targetW) / ext.width
        let sy = CGFloat(targetH) / ext.height
        let small = RAWImageDecoder.normalizeOrigin(image.transformed(by: CGAffineTransform(scaleX: sx, y: sy)))

        var pixels = [UInt8](repeating: 0, count: targetW * targetH * 4)
        previewContext.render(
            small,
            toBitmap: &pixels,
            rowBytes: targetW * 4,
            bounds: CGRect(x: 0, y: 0, width: targetW, height: targetH),
            format: .RGBA8,
            colorSpace: srgbSpace
        )

        let bins = 64
        var rBins = [Float](repeating: 0, count: bins)
        var gBins = [Float](repeating: 0, count: bins)
        var bBins = [Float](repeating: 0, count: bins)
        var lBins = [Float](repeating: 0, count: bins)

        let totalPixels = targetW * targetH
        for i in 0..<totalPixels {
            let idx = i * 4
            let r = Int(pixels[idx])
            let g = Int(pixels[idx + 1])
            let b = Int(pixels[idx + 2])
            let l = (r * 54 + g * 183 + b * 19) >> 8

            rBins[min(bins - 1, r >> 2)] += 1
            gBins[min(bins - 1, g >> 2)] += 1
            bBins[min(bins - 1, b >> 2)] += 1
            lBins[min(bins - 1, l >> 2)] += 1
        }

        // Smooth & normalize ignoring extreme 0 and 63 clipping spikes for readable waveform
        func smoothAndNormalize(_ raw: [Float]) -> [Float] {
            var sm = raw
            for i in 1..<(bins - 1) {
                sm[i] = raw[i - 1] * 0.25 + raw[i] * 0.5 + raw[i + 1] * 0.25
            }
            let peak = max(sm[1..<(bins - 1)].max() ?? 1.0, 1.0)
            return sm.map { min(1.0, $0 / peak) }
        }

        return HistogramData(
            red: smoothAndNormalize(rBins),
            green: smoothAndNormalize(gBins),
            blue: smoothAndNormalize(bBins),
            luma: smoothAndNormalize(lBins)
        )
    }

    func computeAutoTone(for photo: PhotoItem, fileURL: URL, base: EditSettings) -> EditSettings {
        var out = base
        let neutral = EditSettings()
        let knownSize = CGSize(width: photo.exif.pixelWidth, height: photo.exif.pixelHeight)
        guard let decoded = RAWImageDecoder.shared.decodeImage(
            photoID: photo.id,
            url: fileURL,
            isRAW: photo.isRAW,
            knownPixelSize: knownSize,
            settings: neutral,
            maxDimension: 512,
            useInteractiveCache: false
        ) else {
            return out
        }

        let ext = decoded.image.extent
        guard ext.width > 4, ext.height > 4 else { return out }
        let w = 128
        let h = 96
        let small = RAWImageDecoder.normalizeOrigin(
            decoded.image.transformed(by: CGAffineTransform(scaleX: CGFloat(w) / ext.width, y: CGFloat(h) / ext.height))
        )

        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        previewContext.render(
            small,
            toBitmap: &pixels,
            rowBytes: w * 4,
            bounds: CGRect(x: 0, y: 0, width: w, height: h),
            format: .RGBA8,
            colorSpace: srgbSpace
        )

        var lumas = [Int](repeating: 0, count: 256)
        let count = w * h
        var sumLuma: Double = 0
        for i in 0..<count {
            let idx = i * 4
            let r = Int(pixels[idx])
            let g = Int(pixels[idx + 1])
            let b = Int(pixels[idx + 2])
            let l = min(255, max(0, (r * 54 + g * 183 + b * 19) >> 8))
            lumas[l] += 1
            sumLuma += Double(l) / 255.0
        }

        func percentile(_ p: Double) -> Double {
            let target = Int(Double(count) * p)
            var acc = 0
            for val in 0..<256 {
                acc += lumas[val]
                if acc >= target {
                    return Double(val) / 255.0
                }
            }
            return 1.0
        }

        let mean = sumLuma / Double(max(1, count))
        let p02 = percentile(0.02)
        let p15 = percentile(0.15)
        let p85 = percentile(0.85)
        let p98 = percentile(0.98)

        // Target balanced midtone ~0.48
        let evDelta = min(max(log2(0.48 / max(mean, 0.08)) * 0.55, -1.6), 1.6)
        out.exposure = (evDelta * 20).rounded() / 20.0
        out.contrast = 12
        out.highlights = p98 > 0.88 ? -min(70, ((p98 - 0.82) * 320).rounded()) : -15
        out.shadows = p15 < 0.22 ? min(65, ((0.26 - p15) * 240).rounded()) : 18
        out.whites = p98 < 0.85 ? min(35, ((0.92 - p98) * 140).rounded()) : 8
        out.blacks = p02 > 0.08 ? -min(30, ((p02 - 0.04) * 160).rounded()) : -8
        if abs(out.vibrance) < 1 {
            out.vibrance = 15
        }
        return out
    }
}
