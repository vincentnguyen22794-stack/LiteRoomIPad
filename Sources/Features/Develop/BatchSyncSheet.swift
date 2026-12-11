import SwiftUI

// MARK: - Selective Multi-Photo Sync Sheet (Like Lightroom "Sync Settings")

struct BatchSyncSettingsSheet: View {
    @EnvironmentObject private var store: CatalogStore
    @Environment(\.dismiss) private var dismiss

    @State private var mask = SyncMask()

    private let accentCyan = Color(red: 0.22, green: 0.74, blue: 0.97)

    private var targetCount: Int {
        guard let active = store.activePhotoID else { return store.selectedIDs.count }
        var ids = store.selectedIDs
        ids.remove(active)
        return ids.count
    }

    var body: some View {
        NavigationStack {
            Form {
                if let src = store.activePhoto {
                    Section("Ảnh nguồn sao chép") {
                        HStack {
                            Image(systemName: "photo.fill")
                                .foregroundColor(accentCyan)
                            Text(src.originalFilename)
                                .font(.body.weight(.semibold))
                            Spacer()
                            Text(src.formatBadge)
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.white.opacity(0.12))
                                .cornerRadius(5)
                        }
                    }
                }

                Section("Chọn nhóm thông số muốn đồng bộ") {
                    Toggle("Cân bằng trắng (WB, Temp, Tint)", isOn: $mask.whiteBalance)
                    Toggle("Ánh sáng (Phơi sáng, Tương phản, Sáng/Tối, Trắng/Đen)", isOn: $mask.light)
                    Toggle("Đường cong Tone Curve (RGB / R / G / B)", isOn: $mask.toneCurve)
                    Toggle("Màu sắc, B&W & Bảng trộn màu HSL 8 kênh", isOn: $mask.colorAndHSL)
                    Toggle("Phối màu Vùng tối & Vùng sáng (Color Grading)", isOn: $mask.colorGrading)
                    Toggle("Chi tiết, Khử nhiễu RAW, Vignette & Hạt", isOn: $mask.effectsAndDetail)
                    Toggle("Cắt ảnh & Xoay khung hình (Crop & Rotate)", isOn: $mask.cropAndGeometry)
                }
                .tint(accentCyan)

                Section {
                    HStack {
                        Button("Chọn tất cả") {
                            mask = SyncMask(
                                whiteBalance: true, light: true, toneCurve: true,
                                colorAndHSL: true, colorGrading: true, effectsAndDetail: true, cropAndGeometry: true
                            )
                        }
                        Spacer()
                        Button("Bỏ Cắt khung (Giữ bố cục riêng)") {
                            mask.cropAndGeometry = false
                        }
                    }
                    .font(.footnote.weight(.semibold))
                }
            }
            .navigationTitle("Đồng bộ chỉnh sửa hàng loạt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Đồng bộ (\(targetCount) ảnh)") {
                        store.syncActiveToSelectedPhotos(mask: mask)
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(targetCount == 0)
                }
            }
            .onAppear {
                mask = store.syncMask
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Single & Batch Export Sheet

enum ExportTargetScope: String, CaseIterable, Identifiable {
    case activeOnly = "active"
    case selectedBatch = "selected"
    case allPicked = "picked"
    case entireCatalog = "all"

    var id: String { rawValue }
}

struct BatchExportSheet: View {
    @EnvironmentObject private var store: CatalogStore
    @Environment(\.dismiss) private var dismiss

    @State private var scope: ExportTargetScope = .activeOnly
    @State private var format: ExportFormatOption = .jpeg95
    @State private var sizing: ExportSizingOption = .original

    private let accentCyan = Color(red: 0.22, green: 0.74, blue: 0.97)
    private let rawAmber = Color(red: 0.98, green: 0.75, blue: 0.18)

    private var resolvedPhotos: [PhotoItem] {
        switch scope {
        case .activeOnly:
            if let active = store.activePhoto { return [active] }
            return []
        case .selectedBatch:
            return store.photos.filter { store.selectedIDs.contains($0.id) }
        case .allPicked:
            return store.photos.filter { $0.flag == .picked }
        case .entireCatalog:
            return store.photos
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Phạm vi ảnh xuất") {
                    Picker("Chọn ảnh cần xuất", selection: $scope) {
                        if let active = store.activePhoto {
                            Text("Ảnh đang mở (\(active.originalFilename))")
                                .tag(ExportTargetScope.activeOnly)
                        }
                        if !store.selectedIDs.isEmpty {
                            Text("Các ảnh đã chọn (\(store.selectedIDs.count) ảnh)")
                                .tag(ExportTargetScope.selectedBatch)
                        }
                        let pickedCount = store.photos.filter { $0.flag == .picked }.count
                        if pickedCount > 0 {
                            Text("Tất cả ảnh Đã gắn cờ Pick (\(pickedCount) ảnh)")
                                .tag(ExportTargetScope.allPicked)
                        }
                        Text("Toàn bộ thư viện (\(store.photos.count) ảnh)")
                            .tag(ExportTargetScope.entireCatalog)
                    }
                }

                Section("Định dạng & Chất lượng (Giữ nguyên EXIF)") {
                    Picker("Định dạng file", selection: $format) {
                        ForEach(ExportFormatOption.allCases) { opt in
                            Text(opt.title).tag(opt)
                        }
                    }

                    Picker("Kích thước đầu ra", selection: $sizing) {
                        ForEach(ExportSizingOption.allCases) { opt in
                            Text(opt.title).tag(opt)
                        }
                    }
                }

                Section("Nơi lưu trên iPad") {
                    Button {
                        let batch = resolvedPhotos
                        dismiss()
                        store.exportToPhotosLibrary(photosToExport: batch, format: format, sizing: sizing)
                    } label: {
                        HStack {
                            Image(systemName: "photo.badge.arrow.down.fill")
                                .font(.title3)
                                .foregroundColor(accentCyan)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Lưu vào Thư viện Ảnh iPad (\(resolvedPhotos.count) ảnh)")
                                    .font(.body.weight(.bold))
                                    .foregroundColor(.white)
                                Text("Lưu ảnh độ phân giải cao kèm thông số máy ảnh EXIF")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .disabled(resolvedPhotos.isEmpty)

                    Button {
                        let batch = resolvedPhotos
                        dismiss()
                        store.exportToFilesFolder(photosToExport: batch, format: format, sizing: sizing)
                    } label: {
                        HStack {
                            Image(systemName: "folder.fill.badge.plus")
                                .font(.title3)
                                .foregroundColor(rawAmber)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Xuất ra Thư mục Tệp / USB / Thẻ nhớ (\(resolvedPhotos.count) ảnh)")
                                    .font(.body.weight(.bold))
                                    .foregroundColor(.white)
                                Text("Chọn bất kỳ thư mục nào trong ứng dụng Tệp (Files) trên iPad")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .disabled(resolvedPhotos.isEmpty)
                }
            }
            .navigationTitle("Xuất ảnh chất lượng cao")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .onAppear {
                if !store.selectedIDs.isEmpty && (store.workspaceMode == .library || store.selectedIDs.count > 1) {
                    scope = .selectedBatch
                } else if store.activePhoto != nil {
                    scope = .activeOnly
                } else {
                    scope = .entireCatalog
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
