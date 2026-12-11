import SwiftUI
import UIKit

struct LibraryGridView: View {
    @EnvironmentObject private var store: CatalogStore

    let onRequestImportFiles: () -> Void
    let onRequestImportFolder: () -> Void
    let onRequestImportPhotos: () -> Void
    let onRequestBatchSync: () -> Void
    let onRequestBatchExport: () -> Void

    @State private var cardMinWidth: CGFloat = 210
    @State private var isShowingPresetQuickSheet: Bool = false
    @State private var isConfirmingDelete: Bool = false

    private let studioBg = Color(red: 0.08, green: 0.09, blue: 0.11)
    private let panelBg = Color(red: 0.12, green: 0.14, blue: 0.17)
    private let accentCyan = Color(red: 0.22, green: 0.74, blue: 0.97)
    private let rawAmber = Color(red: 0.98, green: 0.75, blue: 0.18)

    var body: some View {
        VStack(spacing: 0) {
            filterAndGridControlBar

            if store.isMultiSelectMode || !store.selectedIDs.isEmpty {
                batchActionBanner
            }

            if store.photos.isEmpty {
                emptyLibraryState
            } else if store.filteredPhotos.isEmpty {
                filteredEmptyState
            } else {
                ScrollView {
                    let columns = [GridItem(.adaptive(minimum: cardMinWidth, maximum: cardMinWidth + 110), spacing: 14)]
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(store.filteredPhotos) { photo in
                            LibraryPhotoCard(
                                photo: photo,
                                thumbURL: store.thumbnailURL(for: photo),
                                thumbVersion: store.thumbnailVersion[photo.id, default: 0],
                                isSelected: store.selectedIDs.contains(photo.id),
                                isActive: store.activePhotoID == photo.id,
                                isMultiSelectMode: store.isMultiSelectMode,
                                onTap: {
                                    if store.isMultiSelectMode {
                                        store.toggleSelection(for: photo.id)
                                    } else {
                                        store.openInDevelop(photo)
                                    }
                                },
                                onToggleSelect: {
                                    if !store.isMultiSelectMode {
                                        store.isMultiSelectMode = true
                                    }
                                    store.toggleSelection(for: photo.id)
                                }
                            )
                            .contextMenu {
                                Button {
                                    store.openInDevelop(photo)
                                } label: {
                                    Label("Mở chỉnh sửa (Develop)", systemImage: "slider.horizontal.3")
                                }

                                Button {
                                    if !store.isMultiSelectMode { store.isMultiSelectMode = true }
                                    store.toggleSelection(for: photo.id)
                                } label: {
                                    Label(store.selectedIDs.contains(photo.id) ? "Bỏ chọn ảnh này" : "Chọn nhiều ảnh", systemImage: "checkmark.circle")
                                }

                                Divider()

                                Button {
                                    store.clipboardSettings = photo.settings
                                    store.showToast("Đã sao chép thông số từ \(photo.originalFilename)")
                                } label: {
                                    Label("Sao chép thông số (Copy)", systemImage: "doc.on.doc")
                                }

                                if store.clipboardSettings != nil {
                                    Button {
                                        store.applySettingsWithUndo(
                                            for: photo.id,
                                            newSettings: photo.settings.applying(from: store.clipboardSettings!, mask: store.syncMask),
                                            toast: "Đã dán thông số chỉnh sửa"
                                        )
                                    } label: {
                                        Label("Dán thông số (Paste)", systemImage: "doc.on.clipboard")
                                    }
                                }

                                Divider()

                                Button {
                                    store.setFlag(.picked, for: [photo.id])
                                } label: {
                                    Label(photo.flag == .picked ? "Bỏ gắn cờ Pick" : "Gắn cờ chọn (Pick)", systemImage: "flag.fill")
                                }

                                Menu("Xếp hạng Sao") {
                                    ForEach(1...5, id: \.self) { stars in
                                        Button("\(stars) Sao ★") {
                                            store.setRating(stars, for: [photo.id])
                                        }
                                    }
                                    Button("Xóa xếp sao") {
                                        store.setRating(0, for: [photo.id])
                                    }
                                }

                                if photo.settings.isModified {
                                    Button {
                                        store.applySettingsWithUndo(for: photo.id, newSettings: EditSettings(), toast: "Đã đặt lại gốc")
                                    } label: {
                                        Label("Đặt lại ảnh gốc (Reset)", systemImage: "arrow.counterclockwise")
                                    }
                                }

                                Divider()

                                Button(role: .destructive) {
                                    store.deletePhotos(ids: [photo.id])
                                } label: {
                                    Label("Xóa khỏi thư viện", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
        .background(studioBg)
        .sheet(isPresented: $isShowingPresetQuickSheet) {
            BatchPresetPickerSheet()
                .environmentObject(store)
        }
        .confirmationDialog(
            "Xóa các ảnh đã chọn khỏi thư viện LiteRoom?",
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button("Xóa \(store.targetBatchIDs.count) ảnh", role: .destructive) {
                store.deletePhotos(ids: Set(store.targetBatchIDs))
            }
            Button("Hủy", role: .cancel) {}
        }
    }

    // MARK: - Top Filter & Grid Sizing Bar

    private var filterAndGridControlBar: some View {
        HStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(LibraryFilterTab.allCases) { tab in
                        let active = store.filterTab == tab
                        let count = countForFilter(tab)
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                store.filterTab = tab
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: tab.icon)
                                    .font(.caption.weight(.semibold))
                                Text(tab.title)
                                    .font(.subheadline.weight(.semibold))
                                Text("\(count)")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(active ? Color.black.opacity(0.28) : Color.white.opacity(0.08))
                                    .clipShape(Capsule())
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(active ? accentCyan : Color.white.opacity(0.06))
                            .foregroundColor(active ? .black : .white.opacity(0.88))
                            .clipShape(Capsule())
                        }
                    }
                }
            }

            Spacer(minLength: 8)

            // Multi-select toggle
            Button {
                withAnimation(.easeInOut(duration: 0.15)) {
                    store.isMultiSelectMode.toggle()
                    if !store.isMultiSelectMode {
                        store.clearSelection()
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: store.isMultiSelectMode ? "checkmark.circle.fill" : "checkmark.circle")
                    Text(store.isMultiSelectMode ? "Đang chọn (\(store.selectedIDs.count))" : "Chọn nhiều ảnh")
                        .font(.subheadline.weight(.semibold))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(store.isMultiSelectMode ? rawAmber : Color.white.opacity(0.09))
                .foregroundColor(store.isMultiSelectMode ? .black : .white)
                .clipShape(Capsule())
            }

            // Grid Size Slider on wide iPad screens
            HStack(spacing: 6) {
                Image(systemName: "square.grid.4x3.fill")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Slider(value: $cardMinWidth, in: 150...320)
                    .frame(width: 95)
                    .tint(accentCyan)
                Image(systemName: "square.grid.2x2.fill")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 8)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(panelBg)
    }

    // MARK: - Multi-Photo Batch Edit Banner

    private var batchActionBanner: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Button {
                    store.selectAllFiltered()
                } label: {
                    Label("Chọn tất cả (\(store.filteredPhotos.count))", systemImage: "checkmark.rectangle.stack")
                }
                .buttonStyle(BatchChipStyle())

                if !store.selectedIDs.isEmpty {
                    Button {
                        store.clearSelection()
                    } label: {
                        Label("Bỏ chọn", systemImage: "xmark.circle")
                    }
                    .buttonStyle(BatchChipStyle())
                }

                Divider().frame(height: 22)

                Button {
                    if let firstID = store.selectedIDs.first,
                       let item = store.photos.first(where: { $0.id == firstID }) {
                        store.clipboardSettings = item.settings
                        store.activePhotoID = item.id
                        store.showToast("Đã sao chép thông số từ \(item.originalFilename)")
                    } else {
                        store.copyActiveSettings()
                    }
                } label: {
                    Label("Sao chép mẫu", systemImage: "doc.on.doc")
                }
                .buttonStyle(BatchChipStyle())

                Button {
                    store.pasteSettingsToTargetPhotos(useMask: true)
                } label: {
                    Label("Dán hàng loạt (\(store.selectedIDs.count))", systemImage: "doc.on.clipboard.fill")
                }
                .buttonStyle(BatchChipStyle(highlight: accentCyan))
                .disabled(store.clipboardSettings == nil || store.selectedIDs.isEmpty)

                Button {
                    if store.activePhotoID == nil || !store.selectedIDs.contains(store.activePhotoID!) {
                        store.activePhotoID = store.selectedIDs.first
                    }
                    onRequestBatchSync()
                } label: {
                    Label("Đồng bộ (Sync...)", systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(BatchChipStyle(highlight: accentCyan))
                .disabled(store.selectedIDs.count < 2 && store.activePhotoID == nil)

                Button {
                    isShowingPresetQuickSheet = true
                } label: {
                    Label("Áp Preset hàng loạt", systemImage: "wand.and.stars")
                }
                .buttonStyle(BatchChipStyle())
                .disabled(store.selectedIDs.isEmpty)

                Divider().frame(height: 22)

                Button {
                    store.setFlag(.picked, for: Array(store.selectedIDs))
                } label: {
                    Label("Gắn cờ Pick", systemImage: "flag.fill")
                }
                .buttonStyle(BatchChipStyle())
                .disabled(store.selectedIDs.isEmpty)

                Button {
                    onRequestBatchExport()
                } label: {
                    Label("Xuất \(store.selectedIDs.count) ảnh", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(BatchChipStyle(highlight: rawAmber))
                .disabled(store.selectedIDs.isEmpty)

                Button {
                    store.batchResetSelected()
                } label: {
                    Label("Reset gốc", systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(BatchChipStyle())
                .disabled(store.selectedIDs.isEmpty)

                Button {
                    isConfirmingDelete = true
                } label: {
                    Label("Xóa (\(store.selectedIDs.count))", systemImage: "trash")
                }
                .buttonStyle(BatchChipStyle(isDestructive: true))
                .disabled(store.selectedIDs.isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
        }
        .background(Color(red: 0.15, green: 0.18, blue: 0.23))
        .overlay(Divider().background(Color.white.opacity(0.08)), alignment: .bottom)
    }

    // MARK: - Empty States

    private var emptyLibraryState: some View {
        VStack(spacing: 22) {
            Spacer()
            ZStack {
                Circle()
                    .fill(accentCyan.opacity(0.12))
                    .frame(width: 108, height: 108)
                Image(systemName: "camera.aperture")
                    .font(.system(size: 48, weight: .light))
                    .foregroundColor(accentCyan)
            }

            VStack(spacing: 8) {
                Text("LiteRoom Studio cho iPad")
                    .font(.title2.weight(.bold))
                    .foregroundColor(.white)
                Text("Hỗ trợ giải mã trực tiếp Canon .CR2, .CR3, .DNG, .NEF, .ARW 16-bit và chỉnh sửa, đồng bộ màu hàng loạt nhiều ảnh cùng lúc.")
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.68))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 540)
            }

            HStack(spacing: 14) {
                Button(action: onRequestImportFiles) {
                    Label("Nhập file CR2 / RAW từ Tệp", systemImage: "folder.badge.plus")
                        .font(.headline)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 14)
                        .background(accentCyan)
                        .foregroundColor(.black)
                        .cornerRadius(12)
                }

                Button(action: onRequestImportFolder) {
                    Label("Nhập cả Thư mục / Thẻ nhớ", systemImage: "externaldrive.badge.plus")
                        .font(.headline)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .background(Color.white.opacity(0.11))
                        .foregroundColor(.white)
                        .cornerRadius(12)
                }

                Button(action: onRequestImportPhotos) {
                    Label("Thư viện Ảnh", systemImage: "photo.on.rectangle.angled")
                        .font(.headline)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .background(Color.white.opacity(0.11))
                        .foregroundColor(.white)
                        .cornerRadius(12)
                }
            }

            Button {
                store.generateDemoSamplePhotos()
            } label: {
                Label("Tạo 3 ảnh mẫu để thử nhanh công cụ chỉnh màu & đồng bộ hàng loạt", systemImage: "sparkles")
                    .font(.footnote.weight(.medium))
                    .foregroundColor(rawAmber)
                    .padding(.top, 6)
            }

            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var filteredEmptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "line.3.horizontal.decrease.circle")
                .font(.system(size: 40))
                .foregroundColor(.secondary)
            Text("Không có ảnh nào khớp bộ lọc \"\(store.filterTab.title)\"")
                .font(.headline)
                .foregroundColor(.white.opacity(0.8))
            Button("Xem tất cả ảnh (\(store.photos.count))") {
                store.filterTab = .all
            }
            .buttonStyle(.borderedProminent)
            .tint(accentCyan)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func countForFilter(_ tab: LibraryFilterTab) -> Int {
        switch tab {
        case .all: return store.photos.count
        case .rawOnly: return store.photos.filter(\.isRAW).count
        case .picked: return store.photos.filter { $0.flag == .picked }.count
        case .rated: return store.photos.filter { $0.rating >= 1 }.count
        case .edited: return store.photos.filter { $0.settings.isModified }.count
        }
    }
}

// MARK: - Individual Photo Grid Card

struct LibraryPhotoCard: View {
    let photo: PhotoItem
    let thumbURL: URL
    let thumbVersion: Int
    let isSelected: Bool
    let isActive: Bool
    let isMultiSelectMode: Bool
    let onTap: () -> Void
    let onToggleSelect: () -> Void

    @State private var thumbImage: UIImage?

    private let accentCyan = Color(red: 0.22, green: 0.74, blue: 0.97)
    private let rawAmber = Color(red: 0.98, green: 0.75, blue: 0.18)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                Color(red: 0.11, green: 0.12, blue: 0.15)
                    .aspectRatio(4.0 / 3.0, contentMode: .fit)
                    .overlay {
                        if let img = thumbImage {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFit()
                                .padding(4)
                        } else {
                            ProgressView()
                                .tint(.white.opacity(0.6))
                        }
                    }

                // Top Badges Row
                HStack(spacing: 6) {
                    Text(photo.formatBadge)
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(photo.isRAW ? rawAmber.opacity(0.92) : Color.black.opacity(0.68))
                        .foregroundColor(photo.isRAW ? .black : .white.opacity(0.9))
                        .cornerRadius(5)

                    if photo.settings.isModified {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 10, weight: .bold))
                            .padding(4)
                            .background(accentCyan.opacity(0.92))
                            .foregroundColor(.black)
                            .clipShape(Circle())
                    }

                    Spacer()

                    Button(action: onToggleSelect) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundColor(isSelected ? accentCyan : .white.opacity(isMultiSelectMode ? 0.85 : 0.45))
                            .shadow(color: .black.opacity(0.5), radius: 2)
                    }
                    .buttonStyle(.plain)
                }
                .padding(8)
            }

            // Metadata Footer
            HStack(spacing: 6) {
                Text(photo.originalFilename)
                    .font(.caption.weight(.medium))
                    .foregroundColor(.white.opacity(0.9))
                    .lineLimit(1)

                Spacer(minLength: 4)

                if photo.flag == .picked {
                    Image(systemName: "flag.fill")
                        .font(.caption2)
                        .foregroundColor(.green)
                }

                if photo.rating > 0 {
                    HStack(spacing: 1) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9))
                            .foregroundColor(rawAmber)
                        Text("\(photo.rating)")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(rawAmber)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color(red: 0.14, green: 0.16, blue: 0.19))
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(
                    isSelected ? accentCyan : (isActive ? Color.white.opacity(0.35) : Color.white.opacity(0.08)),
                    lineWidth: isSelected ? 2.5 : 1
                )
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .task(id: "\(photo.id.uuidString)_\(thumbVersion)") {
            loadThumb()
        }
    }

    private func loadThumb() {
        let url = thumbURL
        Task.detached(priority: .utility) {
            if let data = try? Data(contentsOf: url), let img = UIImage(data: data) {
                await MainActor.run {
                    self.thumbImage = img
                }
            }
        }
    }
}

struct BatchChipStyle: ButtonStyle {
    var highlight: Color? = nil
    var isDestructive: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(
                isDestructive ? Color.red.opacity(0.22) :
                (highlight != nil ? highlight! : Color.white.opacity(0.10))
            )
            .foregroundColor(
                isDestructive ? Color(red: 1.0, green: 0.45, blue: 0.45) :
                (highlight != nil ? .black : .white)
            )
            .cornerRadius(8)
            .opacity(configuration.isPressed ? 0.72 : 1.0)
    }
}

struct BatchPresetPickerSheet: View {
    @EnvironmentObject private var store: CatalogStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.allPresets) { preset in
                    Button {
                        store.applyPreset(preset, toBatch: true)
                        dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(preset.name)
                                    .font(.body.weight(.semibold))
                                    .foregroundColor(.white)
                                Text(preset.category)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Áp Preset cho \(store.targetBatchIDs.count) ảnh")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
