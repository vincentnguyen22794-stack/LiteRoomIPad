import Foundation

struct PresetItem: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var category: String
    var isCustom: Bool
    var settings: EditSettings

    static let builtInPresets: [PresetItem] = [
        PresetItem(
            id: "canon_natural_clean",
            name: "Canon Trong Trẻo",
            category: "Cơ bản & RAW",
            isCustom: false,
            settings: {
                var s = EditSettings()
                s.exposure = 0.15
                s.contrast = 14
                s.highlights = -35
                s.shadows = 28
                s.whites = 12
                s.blacks = -10
                s.vibrance = 18
                s.clarity = 8
                s.sharpening = 35
                return s
            }()
        ),
        PresetItem(
            id: "portrait_soft_skin",
            name: "Chân Dung Da Hồng Sáng",
            category: "Chân dung",
            isCustom: false,
            settings: {
                var s = EditSettings()
                s.exposure = 0.25
                s.contrast = -8
                s.highlights = -28
                s.shadows = 32
                s.whites = 10
                s.temperature = 6
                s.tint = 5
                s.vibrance = 14
                s.saturation = -4
                s.texture = -14
                s.sharpening = 25
                // Orange skin channel: slightly brighter, gentle warmth
                s.hsl[HSLChannel.orange.rawValue] = HSLAdjustment(hue: 4, saturation: -8, luminance: 18)
                s.hsl[HSLChannel.red.rawValue] = HSLAdjustment(hue: 6, saturation: -4, luminance: 8)
                return s
            }()
        ),
        PresetItem(
            id: "landscape_hdr_raw",
            name: "Phong Cảnh Cứu Trời (CR2/RAW)",
            category: "Phong cảnh",
            isCustom: false,
            settings: {
                var s = EditSettings()
                s.contrast = 18
                s.highlights = -68
                s.shadows = 52
                s.whites = 18
                s.blacks = -16
                s.vibrance = 28
                s.saturation = 6
                s.clarity = 22
                s.dehaze = 18
                s.sharpening = 48
                s.hsl[HSLChannel.blue.rawValue] = HSLAdjustment(hue: -4, saturation: 22, luminance: -18)
                s.hsl[HSLChannel.green.rawValue] = HSLAdjustment(hue: 8, saturation: 12, luminance: 6)
                return s
            }()
        ),
        PresetItem(
            id: "golden_hour_warm",
            name: "Nắng Chiều Vàng Ấm",
            category: "Màu nghệ thuật",
            isCustom: false,
            settings: {
                var s = EditSettings()
                s.temperature = 22
                s.tint = 6
                s.exposure = 0.10
                s.contrast = 12
                s.highlights = -30
                s.shadows = 26
                s.vibrance = 20
                s.highlightTintHue = 42
                s.highlightTintSat = 22
                s.shadowTintHue = 215
                s.shadowTintSat = 10
                s.vignette = -18
                return s
            }()
        ),
        PresetItem(
            id: "classic_chrome_street",
            name: "Phố Nhật Classic Chrome",
            category: "Màu nghệ thuật",
            isCustom: false,
            settings: {
                var s = EditSettings()
                s.contrast = 20
                s.highlights = -25
                s.shadows = 15
                s.blacks = -12
                s.saturation = -14
                s.vibrance = 10
                s.rgbCurve = .matteFade
                s.fade = 14
                s.hsl[HSLChannel.blue.rawValue] = HSLAdjustment(hue: -14, saturation: -18, luminance: -14)
                s.hsl[HSLChannel.green.rawValue] = HSLAdjustment(hue: -18, saturation: -28, luminance: -10)
                s.hsl[HSLChannel.orange.rawValue] = HSLAdjustment(hue: 0, saturation: -6, luminance: 8)
                s.grain = 16
                return s
            }()
        ),
        PresetItem(
            id: "moody_cinema_teal_orange",
            name: "Điện Ảnh Teal & Orange",
            category: "Màu nghệ thuật",
            isCustom: false,
            settings: {
                var s = EditSettings()
                s.contrast = 24
                s.highlights = -32
                s.shadows = 18
                s.blacks = -14
                s.saturation = -8
                s.clarity = 14
                s.shadowTintHue = 198
                s.shadowTintSat = 26
                s.highlightTintHue = 36
                s.highlightTintSat = 20
                s.hsl[HSLChannel.blue.rawValue] = HSLAdjustment(hue: -24, saturation: 14, luminance: -16)
                s.hsl[HSLChannel.aqua.rawValue] = HSLAdjustment(hue: -12, saturation: 18, luminance: -8)
                s.hsl[HSLChannel.orange.rawValue] = HSLAdjustment(hue: 4, saturation: 12, luminance: 10)
                s.vignette = -24
                return s
            }()
        ),
        PresetItem(
            id: "cool_architecture",
            name: "Kiến Trúc Sắc Nét",
            category: "Phong cảnh",
            isCustom: false,
            settings: {
                var s = EditSettings()
                s.temperature = -10
                s.contrast = 22
                s.highlights = -40
                s.shadows = 24
                s.whites = 16
                s.blacks = -18
                s.texture = 24
                s.clarity = 28
                s.sharpening = 55
                s.saturation = -6
                return s
            }()
        ),
        PresetItem(
            id: "bw_fine_art",
            name: "Đen Trắng Tương Phản Cao",
            category: "Đen trắng",
            isCustom: false,
            settings: {
                var s = EditSettings()
                s.isBlackAndWhite = true
                s.contrast = 28
                s.highlights = -25
                s.shadows = 14
                s.whites = 20
                s.blacks = -22
                s.clarity = 22
                s.sharpening = 40
                s.hsl[HSLChannel.blue.rawValue] = HSLAdjustment(hue: 0, saturation: 0, luminance: -28)
                s.hsl[HSLChannel.orange.rawValue] = HSLAdjustment(hue: 0, saturation: 0, luminance: 16)
                s.vignette = -20
                s.grain = 18
                return s
            }()
        ),
        PresetItem(
            id: "bw_matte_classic",
            name: "Đen Trắng Film Mờ (Ilford)",
            category: "Đen trắng",
            isCustom: false,
            settings: {
                var s = EditSettings()
                s.isBlackAndWhite = true
                s.contrast = 14
                s.rgbCurve = .matteFade
                s.fade = 22
                s.grain = 30
                s.vignette = -16
                return s
            }()
        )
    ]
}
