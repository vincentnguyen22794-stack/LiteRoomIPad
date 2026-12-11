import SwiftUI
import UIKit

enum DevelopInspectorTab: String, CaseIterable, Identifiable {
    case presets = "presets"
    case light = "light"
    case color = "color"
    case detail = "detail"
    case crop = "crop"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .presets: return "Preset"
        case .light: return "Ánh sáng"
        case .color: return "Màu & HSL"
        case .detail: return "Chi tiết"
        case .crop: return "Cắt & Xoay"
        }
    }

    var icon: String {
        switch self {
        case .presets: return "wand.and.stars"
        case .light: return "sun.max.fill"
        case .color: return "paintpalette.fill"
        case .detail: return "sparkles"
        case .crop: return "crop.rotate"
        }
    }
}

enum ToneCurveChannelTab: String, CaseIterable, Identifiable {
    case rgb = "RGB"
    case red = "Đỏ"
    case green = "Lá"
    case blue = "Lam"

    var id: String { rawValue }

    var strokeColor: Color {
        switch self {
        case .rgb: return .white
        case .red: return Color(red: 0.96, green: 0.32, blue: 0.32)
        case .green: return Color(red: 0.30, green: 0.88, blue: 0.45)
        case .blue: return Color(red: 0.32, green: 0.65, blue: 0.98)
        }
    }
}

struct InspectorPanelsView: View {
    @EnvironmentObject private var store: CatalogStore
    let photo: PhotoItem
    let histogram: HistogramData
    @Binding var selectedTab: DevelopInspectorTab

    @State private var activeHSLChannel: HSLChannel = .orange
    @State private var curveChannel: ToneCurveChannelTab = .rgb
    @State private var applyPresetToAllSelected: Bool = false
    @State private var isShowingNewPresetAlert: Bool = false
    @State private var newPresetName: String = ""

    private let panelBg = Color(red: 0.12, green: 0.14, blue: 0.17)
    private let cardBg = Color(red: 0.15, green: 0.17, blue: 0.21)
    private let accentCyan = Color(red: 0.22, green: 0.74, blue: 0.97)
    private let rawAmber = Color(red: 0.98, green: 0.75, blue: 0.18)

    var body: some View {
        VStack(spacing: 0) {
            HistogramAndExifView(photo: photo, histogram: histogram)
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 8)

            // 5-Tab Bar
            HStack(spacing: 4) {
                ForEach(DevelopInspectorTab.allCases) { tab in
                    let active = selectedTab == tab
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            selectedTab = tab
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 14, weight: .semibold))
                            Text(tab.title)
                                .font(.system(size: 10, weight: .semibold))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(active ? accentCyan.opacity(0.18) : Color.clear)
                        .foregroundColor(active ? accentCyan : .white.opacity(0.68))
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(active ? accentCyan.opacity(0.45) : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            Divider().background(Color.white.opacity(0.08))

            ScrollView {
                VStack(spacing: 14) {
                    switch selectedTab {
                    case .presets:
                        presetsPanel
                    case .light:
                        lightAndCurvePanel
                    case .color:
                        colorAndHSLPanel
                    case .detail:
                        detailAndEffectsPanel
                    case .crop:
                        cropAndGeometryPanel
                    }
                }
                .padding(12)
                .padding(.bottom, 20)
            }
        }
        .background(panelBg)
        .alert("Lưu Preset cá nhân", isPresented: $isShowingNewPresetAlert) {
            TextField("Tên Preset (VD: Canon Chân Dung Tiệc)", text: $newPresetName)
            Button("Lưu") {
                store.saveCurrentAsCustomPreset(name: newPresetName)
                newPresetName = ""
            }
            Button("Hủy", role: .cancel) {
                newPresetName = ""
            }
        } message: {
            Text("Lưu toàn bộ thông số ánh sáng và màu sắc hiện tại để dùng lại cho nhiều ảnh sau.")
        }
    }

    // MARK: - 1. Presets Panel

    private var presetsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                newPresetName = ""
                isShowingNewPresetAlert = true
            } label: {
                Label("Lưu công thức hiện tại thành Preset", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(accentCyan)
                    .foregroundColor(.black)
                    .cornerRadius(9)
            }

            if store.selectedIDs.count > 1 {
                Toggle(
                    "Áp Preset cùng lúc cho \(store.selectedIDs.count) ảnh đang chọn",
                    isOn: $applyPresetToAllSelected
                )
                .font(.caption.weight(.semibold))
                .tint(rawAmber)
                .padding(10)
                .background(cardBg)
                .cornerRadius(8)
            }

            let categories = Array(NSOrderedSet(array: store.allPresets.map(\.category))) as? [String] ?? []
            ForEach(categories, id: \.self) { category in
                VStack(alignment: .leading, spacing: 6) {
                    Text(category.uppercased())
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white.opacity(0.5))
                        .padding(.leading, 4)

                    ForEach(store.allPresets.filter { $0.category == category }) { preset in
                        HStack {
                            Button {
                                store.applyPreset(preset, toBatch: applyPresetToAllSelected && store.selectedIDs.count > 1)
                            } label: {
                                HStack {
                                    Image(systemName: preset.isCustom ? "person.crop.circle.fill" : "sparkles")
                                        .foregroundColor(preset.isCustom ? rawAmber : accentCyan)
                                    Text(preset.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundColor(.white)
                                    Spacer()
                                    Text("Áp dụng")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Color.white.opacity(0.08))
                                        .foregroundColor(.white.opacity(0.8))
                                        .cornerRadius(5)
                                }
                            }
                            .buttonStyle(.plain)

                            if preset.isCustom {
                                Button(role: .destructive) {
                                    store.deleteCustomPreset(preset)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption)
                                        .foregroundColor(.red.opacity(0.8))
                                        .padding(6)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(cardBg)
                        .cornerRadius(8)
                    }
                }
            }
        }
    }

    // MARK: - 2. Light & Tone Curve Panel

    private var lightAndCurvePanel: some View {
        VStack(spacing: 14) {
            Button {
                store.autoToneActivePhoto()
            } label: {
                HStack {
                    Image(systemName: "wand.and.rays")
                    Text("Tự động cân chỉnh ánh sáng (Auto Tone)")
                        .font(.subheadline.weight(.bold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.10))
                .foregroundColor(accentCyan)
                .cornerRadius(9)
                .overlay(
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(accentCyan.opacity(0.35), lineWidth: 1)
                )
            }

            inspectorSection(title: "Ánh sáng cơ bản (Light)") {
                sliderBind(\.exposure, title: "Phơi sáng (Exposure)", range: -5.0...5.0, defaultVal: 0, format: "%+.2f EV")
                sliderBind(\.contrast, title: "Tương phản (Contrast)", range: -100...100, defaultVal: 0)
                sliderBind(\.highlights, title: "Vùng sáng (Highlights)", range: -100...100, defaultVal: 0)
                sliderBind(\.shadows, title: "Vùng tối (Shadows)", range: -100...100, defaultVal: 0)
                sliderBind(\.whites, title: "Điểm trắng (Whites)", range: -100...100, defaultVal: 0)
                sliderBind(\.blacks, title: "Điểm đen (Blacks)", range: -100...100, defaultVal: 0)
            }

            inspectorSection(title: "Đường cong Tone Curve") {
                // Channel Picker
                HStack(spacing: 6) {
                    ForEach(ToneCurveChannelTab.allCases) { ch in
                        let sel = curveChannel == ch
                        Button {
                            curveChannel = ch
                        } label: {
                            Text(ch.rawValue)
                                .font(.caption.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(sel ? ch.strokeColor.opacity(0.24) : Color.white.opacity(0.05))
                                .foregroundColor(sel ? ch.strokeColor : .white.opacity(0.7))
                                .cornerRadius(6)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(sel ? ch.strokeColor : Color.clear, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                ToneCurveEditorView(
                    points: activeCurveBinding,
                    strokeColor: curveChannel.strokeColor,
                    onBeginEdit: { store.recordUndoCheckpoint(for: photo.id) },
                    onEndEdit: { store.commitActiveSettingsEdit() }
                )
                .frame(height: 185)

                // Quick Curve Presets
                HStack(spacing: 6) {
                    curvePresetChip("Thẳng gốc", points: .linear)
                    curvePresetChip("Tương phản", points: .mediumContrast)
                    curvePresetChip("Đậm nét", points: .strongContrast)
                    curvePresetChip("Film Mờ", points: .matteFade)
                }
            }
        }
    }

    private var activeCurveBinding: Binding<CurvePoints> {
        switch curveChannel {
        case .rgb:
            return Binding(
                get: { photo.settings.rgbCurve },
                set: { val in store.updateActiveSettingsLive { $0.rgbCurve = val } }
            )
        case .red:
            return Binding(
                get: { photo.settings.redCurve },
                set: { val in store.updateActiveSettingsLive { $0.redCurve = val } }
            )
        case .green:
            return Binding(
                get: { photo.settings.greenCurve },
                set: { val in store.updateActiveSettingsLive { $0.greenCurve = val } }
            )
        case .blue:
            return Binding(
                get: { photo.settings.blueCurve },
                set: { val in store.updateActiveSettingsLive { $0.blueCurve = val } }
            )
        }
    }

    private func curvePresetChip(_ title: String, points: CurvePoints) -> some View {
        Button {
            store.recordUndoCheckpoint(for: photo.id)
            activeCurveBinding.wrappedValue = points
            store.commitActiveSettingsEdit()
        } label: {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.07))
                .foregroundColor(.white.opacity(0.85))
                .cornerRadius(6)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 3. Color, White Balance, 8-Channel HSL & Split Toning Panel

    private var colorAndHSLPanel: some View {
        VStack(spacing: 14) {
            inspectorSection(title: "Cân bằng trắng (White Balance)") {
                HStack {
                    Text("Chế độ WB")
                        .font(.caption.weight(.medium))
                        .foregroundColor(.white.opacity(0.8))
                    Spacer()
                    Picker("Chế độ WB", selection: Binding(
                        get: { photo.settings.wbPreset },
                        set: { newWB in
                            store.recordUndoCheckpoint(for: photo.id)
                            store.updateActiveSettingsLive { $0.wbPreset = newWB }
                            store.commitActiveSettingsEdit()
                        }
                    )) {
                        ForEach(WBPreset.allCases) { wb in
                            Text(wb.title).tag(wb)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(accentCyan)
                }

                sliderBind(
                    \.temperature,
                    title: "Nhiệt độ màu (Temp K)",
                    range: -100...100,
                    defaultVal: 0,
                    trackGradient: [Color.blue.opacity(0.75), Color.orange.opacity(0.85)]
                )
                sliderBind(
                    \.tint,
                    title: "Sắc thái (Tint)",
                    range: -100...100,
                    defaultVal: 0,
                    trackGradient: [Color.green.opacity(0.75), Color.pink.opacity(0.85)]
                )
            }

            inspectorSection(title: "Độ tươi & Bão hòa màu") {
                Toggle("Chế độ Đen Trắng (B&W)", isOn: Binding(
                    get: { photo.settings.isBlackAndWhite },
                    set: { val in
                        store.recordUndoCheckpoint(for: photo.id)
                        store.updateActiveSettingsLive { $0.isBlackAndWhite = val }
                        store.commitActiveSettingsEdit()
                    }
                ))
                .font(.caption.weight(.semibold))
                .tint(accentCyan)

                if !photo.settings.isBlackAndWhite {
                    sliderBind(\.vibrance, title: "Độ tươi tự nhiên (Vibrance)", range: -100...100, defaultVal: 0)
                    sliderBind(\.saturation, title: "Độ bão hòa (Saturation)", range: -100...100, defaultVal: 0)
                }
            }

            inspectorSection(title: photo.settings.isBlackAndWhite ? "Bộ lọc độ sáng 8 kênh Đen Trắng" : "Bảng trộn màu HSL 8 kênh") {
                // 8 Color Swatches
                HStack(spacing: 6) {
                    ForEach(HSLChannel.allCases) { ch in
                        let isSel = activeHSLChannel == ch
                        let hasEdit = photo.settings.hsl.indices.contains(ch.rawValue) && !photo.settings.hsl[ch.rawValue].isZero
                        Button {
                            activeHSLChannel = ch
                        } label: {
                            VStack(spacing: 4) {
                                Circle()
                                    .fill(ch.swatchColor)
                                    .frame(width: isSel ? 26 : 22, height: isSel ? 26 : 22)
                                    .overlay(
                                        Circle()
                                            .stroke(Color.white, lineWidth: isSel ? 2.5 : 0)
                                    )
                                Circle()
                                    .fill(hasEdit ? Color.white : Color.clear)
                                    .frame(width: 4, height: 4)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)

                let idx = activeHSLChannel.rawValue
                if !photo.settings.isBlackAndWhite {
                    LightroomSlider(
                        title: "Sắc độ kênh \(activeHSLChannel.title) (Hue)",
                        value: hslBinding(channel: idx, keyPath: \.hue),
                        range: -100...100,
                        defaultValue: 0,
                        format: "%+.0f",
                        accentColor: activeHSLChannel.swatchColor,
                        onBegin: { store.recordUndoCheckpoint(for: photo.id) },
                        onEnd: { store.commitActiveSettingsEdit() }
                    )

                    LightroomSlider(
                        title: "Bão hòa kênh \(activeHSLChannel.title) (Sat)",
                        value: hslBinding(channel: idx, keyPath: \.saturation),
                        range: -100...100,
                        defaultValue: 0,
                        format: "%+.0f",
                        accentColor: activeHSLChannel.swatchColor,
                        onBegin: { store.recordUndoCheckpoint(for: photo.id) },
                        onEnd: { store.commitActiveSettingsEdit() }
                    )
                }

                LightroomSlider(
                    title: "Độ sáng kênh \(activeHSLChannel.title) (Luminance)",
                    value: hslBinding(channel: idx, keyPath: \.luminance),
                    range: -100...100,
                    defaultValue: 0,
                    format: "%+.0f",
                    accentColor: activeHSLChannel.swatchColor,
                    onBegin: { store.recordUndoCheckpoint(for: photo.id) },
                    onEnd: { store.commitActiveSettingsEdit() }
                )

                if photo.settings.hasHSLChanges {
                    HStack {
                        Button("Reset kênh \(activeHSLChannel.title)") {
                            store.recordUndoCheckpoint(for: photo.id)
                            store.updateActiveSettingsLive { $0.hsl[idx] = HSLAdjustment() }
                            store.commitActiveSettingsEdit()
                        }
                        Spacer()
                        Button("Reset toàn bộ 8 kênh") {
                            store.recordUndoCheckpoint(for: photo.id)
                            store.updateActiveSettingsLive { $0.hsl = Array(repeating: HSLAdjustment(), count: 8) }
                            store.commitActiveSettingsEdit()
                        }
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(accentCyan)
                    .padding(.top, 2)
                }
            }

            inspectorSection(title: "Phối màu Vùng tối & Sáng (Split Tone)") {
                sliderBind(
                    \.shadowTintHue,
                    title: "Màu Vùng tối (Shadow Hue)",
                    range: 0...360,
                    defaultVal: 220,
                    format: "%.0f°",
                    isBipolar: false,
                    trackGradient: [.red, .yellow, .green, .cyan, .blue, .purple, .red]
                )
                sliderBind(\.shadowTintSat, title: "Độ đậm màu Vùng tối", range: 0...100, defaultVal: 0, format: "%.0f", isBipolar: false)

                Divider().background(Color.white.opacity(0.07))

                sliderBind(
                    \.highlightTintHue,
                    title: "Màu Vùng sáng (Highlight Hue)",
                    range: 0...360,
                    defaultVal: 42,
                    format: "%.0f°",
                    isBipolar: false,
                    trackGradient: [.red, .yellow, .green, .cyan, .blue, .purple, .red]
                )
                sliderBind(\.highlightTintSat, title: "Độ đậm màu Vùng sáng", range: 0...100, defaultVal: 0, format: "%.0f", isBipolar: false)
                sliderBind(\.splitBalance, title: "Cân bằng Tối / Sáng", range: -100...100, defaultVal: 0)
            }
        }
    }

    // MARK: - 4. Detail, RAW Noise Reduction & Effects Panel

    private var detailAndEffectsPanel: some View {
        VStack(spacing: 14) {
            inspectorSection(title: "Độ khối & Trong trẻo (Presence)") {
                sliderBind(\.texture, title: "Kết cấu bề mặt (Texture)", range: -100...100, defaultVal: 0)
                sliderBind(\.clarity, title: "Độ rõ trung vùng (Clarity)", range: -100...100, defaultVal: 0)
                sliderBind(\.dehaze, title: "Khử sương mù (Dehaze)", range: -100...100, defaultVal: 0)
            }

            inspectorSection(title: "Làm nét & Khử nhiễu RAW") {
                sliderBind(\.sharpening, title: "Làm nét (Sharpening)", range: 0...150, defaultVal: 0, format: "%.0f", isBipolar: false)
                sliderBind(\.sharpenRadius, title: "Bán kính nét (Radius)", range: 0.5...3.0, defaultVal: 1.0, format: "%.1f px", isBipolar: false)
                sliderBind(\.noiseReductionLuma, title: "Khử nhiễu hạt (Luminance NR)", range: 0...100, defaultVal: 0, format: "%.0f", isBipolar: false)
                sliderBind(\.noiseReductionColor, title: "Khử nhiễu màu RAW (Color NR)", range: 0...100, defaultVal: 0, format: "%.0f", isBipolar: false)
            }

            inspectorSection(title: "Hiệu ứng Góc ảnh & Hạt Film") {
                sliderBind(\.vignette, title: "Tối / Sáng góc (Vignette)", range: -100...100, defaultVal: 0)
                sliderBind(\.vignetteMidpoint, title: "Tâm Vignette (Midpoint)", range: 0...100, defaultVal: 50, format: "%.0f", isBipolar: false)
                sliderBind(\.grain, title: "Hạt Film mịn (Grain)", range: 0...100, defaultVal: 0, format: "%.0f", isBipolar: false)
                sliderBind(\.fade, title: "Mờ chân đen (Matte Fade)", range: 0...100, defaultVal: 0, format: "%.0f", isBipolar: false)
            }
        }
    }

    // MARK: - 5. Crop & Geometry Panel

    private var cropAndGeometryPanel: some View {
        VStack(spacing: 14) {
            inspectorSection(title: "Xoay & Lật ảnh") {
                HStack(spacing: 8) {
                    geometryActionButton(title: "Xoay trái", icon: "rotate.left") {
                        store.recordUndoCheckpoint(for: photo.id)
                        store.updateActiveSettingsLive { $0.quarterTurns = ($0.quarterTurns + 3) % 4 }
                        store.commitActiveSettingsEdit()
                    }
                    geometryActionButton(title: "Xoay phải", icon: "rotate.right") {
                        store.recordUndoCheckpoint(for: photo.id)
                        store.updateActiveSettingsLive { $0.quarterTurns = ($0.quarterTurns + 1) % 4 }
                        store.commitActiveSettingsEdit()
                    }
                    geometryActionButton(
                        title: "Lật ngang",
                        icon: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                        active: photo.settings.flipHorizontal
                    ) {
                        store.recordUndoCheckpoint(for: photo.id)
                        store.updateActiveSettingsLive { $0.flipHorizontal.toggle() }
                        store.commitActiveSettingsEdit()
                    }
                    geometryActionButton(
                        title: "Lật dọc",
                        icon: "arrow.up.and.down.righttriangle.up.righttriangle.down",
                        active: photo.settings.flipVertical
                    ) {
                        store.recordUndoCheckpoint(for: photo.id)
                        store.updateActiveSettingsLive { $0.flipVertical.toggle() }
                        store.commitActiveSettingsEdit()
                    }
                }

                sliderBind(
                    \.straightenDegrees,
                    title: "Cân đường chân trời (Góc nghiêng)",
                    range: -45...45,
                    defaultVal: 0,
                    format: "%+.1f°"
                )
            }

            inspectorSection(title: "Tỉ lệ khung cắt (Aspect Ratio)") {
                let cols = [GridItem(.adaptive(minimum: 72), spacing: 8)]
                LazyVGrid(columns: cols, spacing: 8) {
                    ForEach(CropAspectPreset.allCases) { preset in
                        let active = photo.settings.cropAspect == preset
                        Button {
                            applyAspectRatioPreset(preset)
                        } label: {
                            Text(preset.title)
                                .font(.caption.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(active ? accentCyan : Color.white.opacity(0.08))
                                .foregroundColor(active ? .black : .white)
                                .cornerRadius(7)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if photo.settings.hasGeometryChanges {
                Button {
                    store.recordUndoCheckpoint(for: photo.id)
                    store.updateActiveSettingsLive {
                        $0.quarterTurns = 0
                        $0.flipHorizontal = false
                        $0.flipVertical = false
                        $0.straightenDegrees = 0
                        $0.cropAspect = .original
                        $0.cropRect = .full
                    }
                    store.commitActiveSettingsEdit()
                } label: {
                    Label("Đặt lại khung cắt & góc xoay về gốc", systemImage: "arrow.counterclockwise")
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.09))
                        .foregroundColor(rawAmber)
                        .cornerRadius(8)
                }
            }
        }
    }

    // MARK: - Helpers

    private func applyAspectRatioPreset(_ preset: CropAspectPreset) {
        store.recordUndoCheckpoint(for: photo.id)
        store.updateActiveSettingsLive { s in
            s.cropAspect = preset
            if preset == .original {
                s.cropRect = .full
                return
            }
            guard preset != .free else { return }
            var w = Double(max(photo.exif.pixelWidth, 1000))
            var h = Double(max(photo.exif.pixelHeight, 1000))
            if s.quarterTurns % 2 != 0 { swap(&w, &h) }
            guard let targetRatio = preset.ratio(for: CGSize(width: w, height: h)) else { return }

            let currentAspect = w / h
            let normRatio = Double(targetRatio) / currentAspect // desired (cropW / cropH)
            if normRatio >= 1.0 {
                let cw = 1.0
                let ch = min(1.0, max(0.12, 1.0 / normRatio))
                s.cropRect = NormalizedCropRect(x: 0, y: (1.0 - ch) * 0.5, width: cw, height: ch)
            } else {
                let ch = 1.0
                let cw = min(1.0, max(0.12, normRatio))
                s.cropRect = NormalizedCropRect(x: (1.0 - cw) * 0.5, y: 0, width: cw, height: ch)
            }
        }
        store.commitActiveSettingsEdit()
    }

    private func geometryActionButton(title: String, icon: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(active ? accentCyan.opacity(0.24) : Color.white.opacity(0.07))
            .foregroundColor(active ? accentCyan : .white)
            .cornerRadius(8)
        }
        .buttonStyle(.plain)
    }

    private func inspectorSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white.opacity(0.55))
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBg)
        .cornerRadius(10)
    }

    private func sliderBind(
        _ keyPath: WritableKeyPath<EditSettings, Double>,
        title: String,
        range: ClosedRange<Double>,
        defaultVal: Double,
        format: String = "%+.0f",
        isBipolar: Bool = true,
        trackGradient: [Color]? = nil
    ) -> some View {
        LightroomSlider(
            title: title,
            value: Binding(
                get: { photo.settings[keyPath: keyPath] },
                set: { newVal in
                    store.updateActiveSettingsLive { $0[keyPath: keyPath] = newVal }
                }
            ),
            range: range,
            defaultValue: defaultVal,
            format: format,
            isBipolar: isBipolar,
            trackGradient: trackGradient,
            accentColor: accentCyan,
            onBegin: { store.recordUndoCheckpoint(for: photo.id) },
            onEnd: { store.commitActiveSettingsEdit() }
        )
    }

    private func hslBinding(channel: Int, keyPath: WritableKeyPath<HSLAdjustment, Double>) -> Binding<Double> {
        Binding(
            get: {
                guard photo.settings.hsl.indices.contains(channel) else { return 0 }
                return photo.settings.hsl[channel][keyPath: keyPath]
            },
            set: { newVal in
                store.updateActiveSettingsLive { s in
                    s.ensureValidHSLCount()
                    s.hsl[channel][keyPath: keyPath] = newVal
                }
            }
        )
    }
}

// MARK: - Custom Lightroom Precision Slider (Double-Tap or Tap Reset Dot to Snap to 0!)

struct LightroomSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let defaultValue: Double
    var format: String = "%+.0f"
    var isBipolar: Bool = true
    var trackGradient: [Color]? = nil
    var accentColor: Color = Color(red: 0.22, green: 0.74, blue: 0.97)
    let onBegin: () -> Void
    let onEnd: () -> Void

    private var isModified: Bool {
        abs(value - defaultValue) > 0.015
    }

    private var formattedValue: String {
        if abs(value) < 0.005 {
            if format.contains("EV") { return "0.00 EV" }
            if format.contains("°") { return "0.0°" }
            return "0"
        }
        return String(format: format, value)
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(isModified ? .white : .white.opacity(0.75))

                Spacer()

                if isModified {
                    Button {
                        onBegin()
                        value = defaultValue
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onEnd()
                    } label: {
                        Image(systemName: "arrow.uturn.backward.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(.white.opacity(0.45))
                    }
                    .buttonStyle(.plain)
                }

                Text(formattedValue)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(isModified ? accentColor : .white.opacity(0.5))
                    .frame(minWidth: 48, alignment: .trailing)
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                if isModified {
                    onBegin()
                    value = defaultValue
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onEnd()
                }
            }

            ZStack {
                if let grad = trackGradient {
                    LinearGradient(colors: grad, startPoint: .leading, endPoint: .trailing)
                        .frame(height: 4)
                        .cornerRadius(2)
                        .allowsHitTesting(false)
                } else if isBipolar {
                    // Subtle center 0 tick mark
                    Rectangle()
                        .fill(Color.white.opacity(0.32))
                        .frame(width: 1.5, height: 10)
                        .allowsHitTesting(false)
                }

                Slider(
                    value: $value,
                    in: range,
                    onEditingChanged: { editing in
                        if editing {
                            onBegin()
                        } else {
                            onEnd()
                        }
                    }
                )
                .tint(trackGradient != nil ? .white : accentColor)
            }
        }
    }
}

// MARK: - Interactive 5-Point Draggable Tone Curve Control

struct ToneCurveEditorView: View {
    @Binding var points: CurvePoints
    let strokeColor: Color
    let onBeginEdit: () -> Void
    let onEndEdit: () -> Void

    @State private var activeNodeIndex: Int? = nil

    private let xPositions: [Double] = [0.0, 0.25, 0.50, 0.75, 1.0]

    private var yValues: [Double] {
        [points.p0, points.p1, points.p2, points.p3, points.p4]
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.black.opacity(0.5))

                Canvas { ctx, size in
                    // 4x4 grid
                    for i in 1..<4 {
                        let gx = size.width * CGFloat(i) / 4.0
                        let gy = size.height * CGFloat(i) / 4.0
                        var g = Path()
                        g.move(to: CGPoint(x: gx, y: 0))
                        g.addLine(to: CGPoint(x: gx, y: size.height))
                        g.move(to: CGPoint(x: 0, y: gy))
                        g.addLine(to: CGPoint(x: size.width, y: gy))
                        ctx.stroke(g, with: .color(.white.opacity(0.08)), lineWidth: 1)
                    }

                    // Baseline diagonal
                    var diag = Path()
                    diag.move(to: CGPoint(x: 0, y: size.height))
                    diag.addLine(to: CGPoint(x: size.width, y: 0))
                    ctx.stroke(diag, with: .color(.white.opacity(0.18)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                    // Smooth Catmull-Rom / cubic curve through the 5 control points
                    let pts: [CGPoint] = (0..<5).map { idx in
                        CGPoint(
                            x: CGFloat(xPositions[idx]) * size.width,
                            y: (1.0 - CGFloat(yValues[idx])) * size.height
                        )
                    }

                    var curve = Path()
                    curve.move(to: pts[0])
                    for i in 0..<(pts.count - 1) {
                        let p0 = pts[max(0, i - 1)]
                        let p1 = pts[i]
                        let p2 = pts[i + 1]
                        let p3 = pts[min(pts.count - 1, i + 2)]

                        let c1 = CGPoint(
                            x: p1.x + (p2.x - p0.x) / 6.0,
                            y: min(max(p1.y + (p2.y - p0.y) / 6.0, 0), size.height)
                        )
                        let c2 = CGPoint(
                            x: p2.x - (p3.x - p1.x) / 6.0,
                            y: min(max(p2.y - (p3.y - p1.y) / 6.0, 0), size.height)
                        )
                        curve.addCurve(to: p2, control1: c1, control2: c2)
                    }
                    ctx.stroke(curve, with: .color(strokeColor), lineWidth: 2.2)
                }

                // 5 Draggable Control Points
                ForEach(0..<5, id: \.self) { idx in
                    let px = CGFloat(xPositions[idx]) * w
                    let py = (1.0 - CGFloat(yValues[idx])) * h
                    Circle()
                        .fill(strokeColor)
                        .frame(width: 18, height: 18)
                        .overlay(Circle().stroke(Color.black, lineWidth: 2))
                        .shadow(color: .black.opacity(0.5), radius: 2)
                        .position(x: px, y: py)
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { val in
                                    if activeNodeIndex == nil {
                                        activeNodeIndex = idx
                                        onBeginEdit()
                                    }
                                    let normY = Double(1.0 - min(max(val.location.y / max(h, 1), 0.0), 1.0))
                                    setPoint(index: idx, value: normY)
                                }
                                .onEnded { _ in
                                    activeNodeIndex = nil
                                    onEndEdit()
                                }
                        )
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )
        }
    }

    private func setPoint(index: Int, value: Double) {
        let clamped = min(max(value, 0.0), 1.0)
        switch index {
        case 0: points.p0 = clamped
        case 1: points.p1 = clamped
        case 2: points.p2 = clamped
        case 3: points.p3 = clamped
        default: points.p4 = clamped
        }
    }
}
