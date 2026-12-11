import CoreGraphics
import Foundation
import SwiftUI

enum WBPreset: String, Codable, CaseIterable, Identifiable {
    case asShot = "as_shot"
    case daylight = "daylight"
    case cloudy = "cloudy"
    case shade = "shade"
    case tungsten = "tungsten"
    case fluorescent = "fluorescent"
    case flash = "flash"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .asShot: return "Theo máy (RAW)"
        case .daylight: return "Ban ngày (5500K)"
        case .cloudy: return "Trời mây (6500K)"
        case .shade: return "Bóng râm (7500K)"
        case .tungsten: return "Đèn vàng (3200K)"
        case .fluorescent: return "Huỳnh quang (4000K)"
        case .flash: return "Đèn Flash (5800K)"
        }
    }

    var targetKelvin: Float? {
        switch self {
        case .asShot: return nil
        case .daylight: return 5500
        case .cloudy: return 6500
        case .shade: return 7500
        case .tungsten: return 3200
        case .fluorescent: return 4000
        case .flash: return 5800
        }
    }

    var targetTint: Float? {
        switch self {
        case .asShot: return nil
        case .daylight: return 0
        case .cloudy: return 8
        case .shade: return 12
        case .tungsten: return 0
        case .fluorescent: return 18
        case .flash: return 4
        }
    }
}

enum HSLChannel: Int, Codable, CaseIterable, Identifiable {
    case red = 0
    case orange = 1
    case yellow = 2
    case green = 3
    case aqua = 4
    case blue = 5
    case purple = 6
    case magenta = 7

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .red: return "Đỏ"
        case .orange: return "Cam"
        case .yellow: return "Vàng"
        case .green: return "Lá"
        case .aqua: return "Ngọc"
        case .blue: return "Lam"
        case .purple: return "Tím"
        case .magenta: return "Hồng"
        }
    }

    var swatchColor: Color {
        switch self {
        case .red: return Color(red: 0.94, green: 0.27, blue: 0.27)
        case .orange: return Color(red: 0.98, green: 0.55, blue: 0.18)
        case .yellow: return Color(red: 0.95, green: 0.82, blue: 0.18)
        case .green: return Color(red: 0.24, green: 0.78, blue: 0.38)
        case .aqua: return Color(red: 0.16, green: 0.80, blue: 0.78)
        case .blue: return Color(red: 0.24, green: 0.52, blue: 0.96)
        case .purple: return Color(red: 0.62, green: 0.36, blue: 0.95)
        case .magenta: return Color(red: 0.92, green: 0.30, blue: 0.72)
        }
    }
}

struct HSLAdjustment: Codable, Equatable {
    var hue: Double = 0
    var saturation: Double = 0
    var luminance: Double = 0

    var isZero: Bool {
        abs(hue) < 0.01 && abs(saturation) < 0.01 && abs(luminance) < 0.01
    }
}

struct CurvePoints: Codable, Equatable {
    var p0: Double = 0.00
    var p1: Double = 0.25
    var p2: Double = 0.50
    var p3: Double = 0.75
    var p4: Double = 1.00

    static let linear = CurvePoints()

    static let mediumContrast = CurvePoints(p0: 0.0, p1: 0.21, p2: 0.50, p3: 0.79, p4: 1.0)
    static let strongContrast = CurvePoints(p0: 0.0, p1: 0.17, p2: 0.50, p3: 0.83, p4: 1.0)
    static let matteFade = CurvePoints(p0: 0.07, p1: 0.25, p2: 0.51, p3: 0.78, p4: 0.97)

    var isLinear: Bool {
        abs(p0 - 0.00) < 0.002 &&
        abs(p1 - 0.25) < 0.002 &&
        abs(p2 - 0.50) < 0.002 &&
        abs(p3 - 0.75) < 0.002 &&
        abs(p4 - 1.00) < 0.002
    }
}

enum CropAspectPreset: String, Codable, CaseIterable, Identifiable {
    case original = "original"
    case free = "free"
    case threeTwo = "3:2"
    case fourThree = "4:3"
    case sixteenNine = "16:9"
    case fourFive = "4:5"
    case square = "1:1"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .original: return "Gốc"
        case .free: return "Tự do"
        case .threeTwo: return "3:2"
        case .fourThree: return "4:3"
        case .sixteenNine: return "16:9"
        case .fourFive: return "4:5"
        case .square: return "1:1"
        }
    }

    func ratio(for sourceSize: CGSize) -> CGFloat? {
        switch self {
        case .original:
            guard sourceSize.height > 0 else { return nil }
            return sourceSize.width / sourceSize.height
        case .free:
            return nil
        case .threeTwo:
            return sourceSize.width >= sourceSize.height ? (3.0 / 2.0) : (2.0 / 3.0)
        case .fourThree:
            return sourceSize.width >= sourceSize.height ? (4.0 / 3.0) : (3.0 / 4.0)
        case .sixteenNine:
            return sourceSize.width >= sourceSize.height ? (16.0 / 9.0) : (9.0 / 16.0)
        case .fourFive:
            return sourceSize.width >= sourceSize.height ? (5.0 / 4.0) : (4.0 / 5.0)
        case .square:
            return 1.0
        }
    }
}

struct NormalizedCropRect: Codable, Equatable {
    var x: Double = 0.0
    var y: Double = 0.0
    var width: Double = 1.0
    var height: Double = 1.0

    static let full = NormalizedCropRect()

    var isFull: Bool {
        abs(x) < 0.001 && abs(y) < 0.001 && abs(width - 1.0) < 0.001 && abs(height - 1.0) < 0.001
    }

    func clamped() -> NormalizedCropRect {
        let w = min(max(width, 0.10), 1.0)
        let h = min(max(height, 0.10), 1.0)
        let cx = min(max(x, 0.0), 1.0 - w)
        let cy = min(max(y, 0.0), 1.0 - h)
        return NormalizedCropRect(x: cx, y: cy, width: w, height: h)
    }
}

struct SyncMask: Codable, Equatable {
    var whiteBalance: Bool = true
    var light: Bool = true
    var toneCurve: Bool = true
    var colorAndHSL: Bool = true
    var colorGrading: Bool = true
    var effectsAndDetail: Bool = true
    var cropAndGeometry: Bool = false
}

struct EditSettings: Codable, Equatable {
    // 1. White Balance
    var wbPreset: WBPreset = .asShot
    var temperature: Double = 0
    var tint: Double = 0

    // 2. Light / Tone
    var exposure: Double = 0
    var contrast: Double = 0
    var highlights: Double = 0
    var shadows: Double = 0
    var whites: Double = 0
    var blacks: Double = 0

    // 3. Tone Curve (RGB + R/G/B)
    var rgbCurve: CurvePoints = .linear
    var redCurve: CurvePoints = .linear
    var greenCurve: CurvePoints = .linear
    var blueCurve: CurvePoints = .linear

    // 4. Color & 8-Channel HSL
    var isBlackAndWhite: Bool = false
    var vibrance: Double = 0
    var saturation: Double = 0
    var hsl: [HSLAdjustment] = Array(repeating: HSLAdjustment(), count: 8)

    // 5. Color Grading (Split Toning)
    var shadowTintHue: Double = 220
    var shadowTintSat: Double = 0
    var highlightTintHue: Double = 42
    var highlightTintSat: Double = 0
    var splitBalance: Double = 0

    // 6. Effects & Detail
    var texture: Double = 0
    var clarity: Double = 0
    var dehaze: Double = 0
    var sharpening: Double = 0
    var sharpenRadius: Double = 1.0
    var noiseReductionLuma: Double = 0
    var noiseReductionColor: Double = 0
    var vignette: Double = 0
    var vignetteMidpoint: Double = 50
    var grain: Double = 0
    var fade: Double = 0

    // 7. Crop & Geometry
    var quarterTurns: Int = 0
    var flipHorizontal: Bool = false
    var flipVertical: Bool = false
    var straightenDegrees: Double = 0
    var cropAspect: CropAspectPreset = .original
    var cropRect: NormalizedCropRect = .full

    var isModified: Bool {
        self != EditSettings()
    }

    var hasHSLChanges: Bool {
        hsl.contains(where: { !$0.isZero })
    }

    var hasGeometryChanges: Bool {
        (quarterTurns % 4 != 0) ||
        flipHorizontal ||
        flipVertical ||
        abs(straightenDegrees) > 0.01 ||
        !cropRect.isFull
    }

    mutating func ensureValidHSLCount() {
        if hsl.count < 8 {
            hsl.append(contentsOf: Array(repeating: HSLAdjustment(), count: 8 - hsl.count))
        } else if hsl.count > 8 {
            hsl = Array(hsl.prefix(8))
        }
    }

    func applying(from source: EditSettings, mask: SyncMask) -> EditSettings {
        var out = self
        if mask.whiteBalance {
            out.wbPreset = source.wbPreset
            out.temperature = source.temperature
            out.tint = source.tint
        }
        if mask.light {
            out.exposure = source.exposure
            out.contrast = source.contrast
            out.highlights = source.highlights
            out.shadows = source.shadows
            out.whites = source.whites
            out.blacks = source.blacks
        }
        if mask.toneCurve {
            out.rgbCurve = source.rgbCurve
            out.redCurve = source.redCurve
            out.greenCurve = source.greenCurve
            out.blueCurve = source.blueCurve
        }
        if mask.colorAndHSL {
            out.isBlackAndWhite = source.isBlackAndWhite
            out.vibrance = source.vibrance
            out.saturation = source.saturation
            out.hsl = source.hsl
        }
        if mask.colorGrading {
            out.shadowTintHue = source.shadowTintHue
            out.shadowTintSat = source.shadowTintSat
            out.highlightTintHue = source.highlightTintHue
            out.highlightTintSat = source.highlightTintSat
            out.splitBalance = source.splitBalance
        }
        if mask.effectsAndDetail {
            out.texture = source.texture
            out.clarity = source.clarity
            out.dehaze = source.dehaze
            out.sharpening = source.sharpening
            out.sharpenRadius = source.sharpenRadius
            out.noiseReductionLuma = source.noiseReductionLuma
            out.noiseReductionColor = source.noiseReductionColor
            out.vignette = source.vignette
            out.vignetteMidpoint = source.vignetteMidpoint
            out.grain = source.grain
            out.fade = source.fade
        }
        if mask.cropAndGeometry {
            out.quarterTurns = source.quarterTurns
            out.flipHorizontal = source.flipHorizontal
            out.flipVertical = source.flipVertical
            out.straightenDegrees = source.straightenDegrees
            out.cropAspect = source.cropAspect
            out.cropRect = source.cropRect
        }
        return out
    }
}
