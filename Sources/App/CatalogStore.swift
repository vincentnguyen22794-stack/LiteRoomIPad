import CoreGraphics
import Foundation
import PhotosUI
import SwiftUI
import UIKit

enum WorkspaceMode: String, CaseIterable {
    case library = "library"
    case develop = "develop"
}

enum LibraryFilterTab: String, CaseIterable, Identifiable {
    case all = "all"
    case rawOnly = "raw"
    case picked = "picked"
    case rated = "rated"
    case edited = "edited"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "Tất cả ảnh"
        case .rawOnly: return "RAW / CR2"
        case .picked: return "Đã gắn cờ"
        case .rated: return "Có xếp sao"
        case .edited: return "Đã chỉnh sửa"
        }
    }

    var icon: String {
        switch self {
        case .all: return "photo.on.rectangle.angled"
        case .rawOnly: return "camera.aperture"
        case .picked: return "flag.fill"
        case .rated: return "star.fill"
        case .edited: return "slider.horizontal.3"
        }
    }
}

@MainActor
final class CatalogStore: ObservableObject {
    @Published var photos: [PhotoItem] = []
    @Published var workspaceMode: WorkspaceMode = .library
    @Published var filterTab: LibraryFilterTab = .all

    // Selection & Active Photo
    @Published var activePhotoID: UUID?
    @Published var isMultiSelectMode: Bool = false
    @Published var selectedIDs: Set<UUID> = []

    // Copy / Paste / Sync Settings
    @Published var clipboardSettings: EditSettings?
    @Published var syncMask: SyncMask = SyncMask()

    // Presets
    @Published var customPresets: [PresetItem] = []

    // Progress & Toast Feedback
    @Published var batchProgress: BatchProgressState?
    @Published var toastMessage: String?
    @Published var exportedFileURLsForDocumentExporter: [URL] = []
    @Published var isShowingDocumentExporter: Bool = false

    // Thumbnail Refresh Counter to trigger SwiftUI reloads
    @Published var thumbnailVersion: [UUID: Int] = [:]

    // Undo / Redo Stacks per active session
    private var undoStacks: [UUID: [EditSettings]] = [:]
    private var redoStacks: [UUID: [EditSettings]] = [:]

    let catalogRootDir: URL
    let originalsDir: URL
    let thumbnailsDir: URL
    private let catalogJSONURL: URL
    private let presetsJSONURL: URL

    private let thumbRenderQueue = DispatchQueue(label: "com.literoom.thumbrefresh", qos: .utility)
    private var toastTask: Task<Void, Never>?

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let root = docs.appendingPathComponent("LiteRoomCatalog", isDirectory: true)
        let orig = root.appendingPathComponent("Originals", isDirectory: true)
        let thumbs = root.appendingPathComponent("Thumbnails", isDirectory: true)

        try? FileManager.default.createDirectory(at: orig, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: thumbs, withIntermediateDirectories: true)

        self.catalogRootDir = root
        self.originalsDir = orig
        self.thumbnailsDir = thumbs
        self.catalogJSONURL = root.appendingPathComponent("catalog.json")
        self.presetsJSONURL = root.appendingPathComponent("custom_presets.json")

        loadCatalog()
        loadCustomPresets()
    }

    // MARK: - Computed Helpers

    var filteredPhotos: [PhotoItem] {
        switch filterTab {
        case .all:
            return photos
        case .rawOnly:
            return photos.filter { $0.isRAW }
        case .picked:
            return photos.filter { $0.flag == .picked }
        case .rated:
            return photos.filter { $0.rating >= 1 }
        case .edited:
            return photos.filter { $0.settings.isModified }
        }
    }

    var activePhotoIndex: Int? {
        guard let id = activePhotoID else { return nil }
        return photos.firstIndex(where: { $0.id == id })
    }

    var activePhoto: PhotoItem? {
        guard let idx = activePhotoIndex else { return nil }
        return photos[idx]
    }

    var allPresets: [PresetItem] {
        customPresets + PresetItem.builtInPresets
    }

    var targetBatchIDs: [UUID] {
        if !selectedIDs.isEmpty {
            return photos.map(\.id).filter { selectedIDs.contains($0) }
        }
        if let active = activePhotoID {
            return [active]
        }
        return []
    }

    func originalURL(for photo: PhotoItem) -> URL {
        originalsDir.appendingPathComponent(photo.storedFilename)
    }

    func thumbnailURL(for photo: PhotoItem) -> URL {
        thumbnailsDir.appendingPathComponent(photo.thumbnailFilename)
    }

    // MARK: - Persistence

    func loadCatalog() {
        guard let data = try? Data(contentsOf: catalogJSONURL),
              let decoded = try? JSONDecoder().decode([PhotoItem].self, from: data) else {
            return
        }
        self.photos = decoded.filter { item in
            FileManager.default.fileExists(atPath: originalsDir.appendingPathComponent(item.storedFilename).path)
        }
        if activePhotoID == nil {
            activePhotoID = photos.first?.id
        }
    }

    func saveCatalog() {
        guard let data = try? JSONEncoder().encode(photos) else { return }
        try? data.write(to: catalogJSONURL, options: .atomic)
    }

    func loadCustomPresets() {
        guard let data = try? Data(contentsOf: presetsJSONURL),
              let decoded = try? JSONDecoder().decode([PresetItem].self, from: data) else {
            return
        }
        self.customPresets = decoded
    }

    func saveCustomPresets() {
        guard let data = try? JSONEncoder().encode(customPresets) else { return }
        try? data.write(to: presetsJSONURL, options: .atomic)
    }

    // MARK: - Import Actions

    func handleImportedFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        Task {
            let newItems = await BatchImportExportService.importFileURLs(
                urls,
                originalsDir: originalsDir,
                thumbnailsDir: thumbnailsDir
            ) { [weak self] state in
                self?.batchProgress = state
            }
            self.batchProgress = nil
            guard !newItems.isEmpty else {
                showToast("Không tìm thấy file RAW/CR2 hoặc ảnh hợp lệ.")
                return
            }
            self.photos.insert(contentsOf: newItems, at: 0)
            if self.activePhotoID == nil {
                self.activePhotoID = newItems.first?.id
            }
            self.saveCatalog()
            let rawCount = newItems.filter(\.isRAW).count
            if rawCount > 0 {
                showToast("Đã nhập \(newItems.count) ảnh (\(rawCount) file RAW/CR2)")
            } else {
                showToast("Đã nhập \(newItems.count) ảnh vào thư viện")
            }
        }
    }

    func handleImportedPHPickerResults(_ results: [PHPickerResult]) {
        guard !results.isEmpty else { return }
        Task {
            let newItems = await BatchImportExportService.importPHPickerResults(
                results,
                originalsDir: originalsDir,
                thumbnailsDir: thumbnailsDir
            ) { [weak self] state in
                self?.batchProgress = state
            }
            self.batchProgress = nil
            guard !newItems.isEmpty else { return }
            self.photos.insert(contentsOf: newItems, at: 0)
            if self.activePhotoID == nil {
                self.activePhotoID = newItems.first?.id
            }
            self.saveCatalog()
            let rawCount = newItems.filter(\.isRAW).count
            if rawCount > 0 {
                showToast("Đã nhập \(newItems.count) ảnh (\(rawCount) file RAW gốc)")
            } else {
                showToast("Đã nhập \(newItems.count) ảnh từ Thư viện")
            }
        }
    }

    func generateDemoSamplePhotos() {
        Task {
            var createdURLs: [URL] = []
            let specs: [(name: String, top: UIColor, mid: UIColor, bot: UIColor, sun: UIColor)] = [
                ("Sunset_Coast_Sample.jpg",
                 UIColor(red: 0.14, green: 0.34, blue: 0.68, alpha: 1),
                 UIColor(red: 0.94, green: 0.52, blue: 0.24, alpha: 1),
                 UIColor(red: 0.10, green: 0.16, blue: 0.26, alpha: 1),
                 UIColor(red: 1.00, green: 0.86, blue: 0.52, alpha: 1)),
                ("Forest_Mist_Sample.jpg",
                 UIColor(red: 0.58, green: 0.76, blue: 0.84, alpha: 1),
                 UIColor(red: 0.18, green: 0.46, blue: 0.32, alpha: 1),
                 UIColor(red: 0.08, green: 0.18, blue: 0.14, alpha: 1),
                 UIColor(red: 0.92, green: 0.96, blue: 0.88, alpha: 1)),
                ("Portrait_Studio_Sample.jpg",
                 UIColor(red: 0.22, green: 0.24, blue: 0.30, alpha: 1),
                 UIColor(red: 0.84, green: 0.62, blue: 0.48, alpha: 1),
                 UIColor(red: 0.15, green: 0.14, blue: 0.18, alpha: 1),
                 UIColor(red: 0.98, green: 0.76, blue: 0.62, alpha: 1))
            ]

            let size = CGSize(width: 1800, height: 1200)
            for spec in specs {
                let renderer = UIGraphicsImageRenderer(size: size)
                let img = renderer.image { ctx in
                    let cg = ctx.cgContext
                    let colors = [spec.top.cgColor, spec.mid.cgColor, spec.bot.cgColor] as CFArray
                    let locs: [CGFloat] = [0.0, 0.56, 1.0]
                    if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: locs) {
                        cg.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
                    }
                    cg.setFillColor(spec.sun.cgColor)
                    cg.fillEllipse(in: CGRect(x: size.width * 0.62, y: size.height * 0.22, width: 260, height: 260))

                    // Mountain silhouettes for realistic contrast/shadow testing
                    cg.setFillColor(UIColor(white: 0.10, alpha: 0.85).cgColor)
                    cg.move(to: CGPoint(x: 0, y: size.height))
                    cg.addLine(to: CGPoint(x: 0, y: size.height * 0.68))
                    cg.addLine(to: CGPoint(x: size.width * 0.34, y: size.height * 0.46))
                    cg.addLine(to: CGPoint(x: size.width * 0.64, y: size.height * 0.64))
                    cg.addLine(to: CGPoint(x: size.width * 0.88, y: size.height * 0.50))
                    cg.addLine(to: CGPoint(x: size.width, y: size.height * 0.60))
                    cg.addLine(to: CGPoint(x: size.width, y: size.height))
                    cg.closePath()
                    cg.fillPath()
                }
                if let data = img.jpegData(compressionQuality: 0.95) {
                    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(spec.name)
                    try? data.write(to: tmp)
                    createdURLs.append(tmp)
                }
            }
            handleImportedFiles(createdURLs)
        }
    }

    // MARK: - Selection & Navigation

    func openInDevelop(_ photo: PhotoItem) {
        activePhotoID = photo.id
        workspaceMode = .develop
    }

    func toggleSelection(for id: UUID) {
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
        }
    }

    func selectAllFiltered() {
        let ids = filteredPhotos.map(\.id)
        selectedIDs = Set(ids)
        if !isMultiSelectMode {
            isMultiSelectMode = true
        }
    }

    func clearSelection() {
        selectedIDs.removeAll()
    }

    // MARK: - Editing, Undo / Redo & Live Thumbnail Refresh

    func canUndo(for id: UUID) -> Bool {
        !(undoStacks[id]?.isEmpty ?? true)
    }

    func canRedo(for id: UUID) -> Bool {
        !(redoStacks[id]?.isEmpty ?? true)
    }

    func recordUndoCheckpoint(for id: UUID) {
        guard let idx = photos.firstIndex(where: { $0.id == id }) else { return }
        let current = photos[idx].settings
        var stack = undoStacks[id] ?? []
        if stack.last != current {
            stack.append(current)
            if stack.count > 35 {
                stack.removeFirst()
            }
            undoStacks[id] = stack
            redoStacks[id] = []
        }
    }

    func updateActiveSettingsLive(_ transform: (inout EditSettings) -> Void) {
        guard let idx = activePhotoIndex else { return }
        var updated = photos[idx].settings
        transform(&updated)
        updated.ensureValidHSLCount()
        photos[idx].settings = updated
    }

    func commitActiveSettingsEdit() {
        saveCatalog()
        if let photo = activePhoto {
            refreshThumbnailAsync(for: photo)
        }
    }

    func applySettingsWithUndo(for id: UUID, newSettings: EditSettings, toast: String? = nil) {
        guard let idx = photos.firstIndex(where: { $0.id == id }) else { return }
        recordUndoCheckpoint(for: id)
        var clean = newSettings
        clean.ensureValidHSLCount()
        photos[idx].settings = clean
        saveCatalog()
        refreshThumbnailAsync(for: photos[idx])
        if let toast {
            showToast(toast)
        }
    }

    func undoActive() {
        guard let idx = activePhotoIndex else { return }
        let id = photos[idx].id
        guard var stack = undoStacks[id], let prev = stack.popLast() else { return }
        undoStacks[id] = stack
        var rStack = redoStacks[id] ?? []
        rStack.append(photos[idx].settings)
        redoStacks[id] = rStack

        photos[idx].settings = prev
        saveCatalog()
        refreshThumbnailAsync(for: photos[idx])
        showToast("Đã hoàn tác (Undo)")
    }

    func redoActive() {
        guard let idx = activePhotoIndex else { return }
        let id = photos[idx].id
        guard var rStack = redoStacks[id], let next = rStack.popLast() else { return }
        redoStacks[id] = rStack
        var uStack = undoStacks[id] ?? []
        uStack.append(photos[idx].settings)
        undoStacks[id] = uStack

        photos[idx].settings = next
        saveCatalog()
        refreshThumbnailAsync(for: photos[idx])
        showToast("Đã làm lại (Redo)")
    }

    func resetActivePhoto() {
        guard let id = activePhotoID else { return }
        applySettingsWithUndo(for: id, newSettings: EditSettings(), toast: "Đã đặt lại ảnh gốc")
    }

    func autoToneActivePhoto() {
        guard let photo = activePhoto else { return }
        let url = originalURL(for: photo)
        let current = photo.settings
        Task.detached(priority: .userInitiated) {
            let autoSettings = DevelopRenderEngine.shared.computeAutoTone(for: photo, fileURL: url, base: current)
            await MainActor.run {
                self.applySettingsWithUndo(for: photo.id, newSettings: autoSettings, toast: "Đã tự động cân chỉnh ánh sáng (Auto)")
            }
        }
    }

    // MARK: - Multi-Photo Copy, Paste, Batch Sync, Presets & Culling

    func copyActiveSettings() {
        guard let photo = activePhoto else { return }
        clipboardSettings = photo.settings
        showToast("Đã sao chép thông số chỉnh sửa")
    }

    func pasteSettingsToTargetPhotos(useMask: Bool = true) {
        guard let clip = clipboardSettings else {
            showToast("Chưa có thông số sao chép nào")
            return
        }
        let ids = targetBatchIDs
        guard !ids.isEmpty else { return }
        let mask = useMask ? syncMask : SyncMask(
            whiteBalance: true, light: true, toneCurve: true,
            colorAndHSL: true, colorGrading: true, effectsAndDetail: true, cropAndGeometry: true
        )

        var updatedPhotos: [PhotoItem] = []
        for id in ids {
            guard let idx = photos.firstIndex(where: { $0.id == id }) else { continue }
            recordUndoCheckpoint(for: id)
            photos[idx].settings = photos[idx].settings.applying(from: clip, mask: mask)
            updatedPhotos.append(photos[idx])
        }
        saveCatalog()
        refreshThumbnailsBatchAsync(updatedPhotos)
        showToast("Đã dán thông số cho \(updatedPhotos.count) ảnh")
    }

    func syncActiveToSelectedPhotos(mask: SyncMask) {
        guard let source = activePhoto else { return }
        self.syncMask = mask
        self.clipboardSettings = source.settings

        var ids = selectedIDs
        ids.insert(source.id)
        let targets = photos.filter { ids.contains($0.id) && $0.id != source.id }
        guard !targets.isEmpty else {
            showToast("Hãy chọn thêm ảnh trong Filmstrip hoặc Thư viện để đồng bộ")
            return
        }

        var updatedPhotos: [PhotoItem] = []
        for target in targets {
            guard let idx = photos.firstIndex(where: { $0.id == target.id }) else { continue }
            recordUndoCheckpoint(for: target.id)
            photos[idx].settings = photos[idx].settings.applying(from: source.settings, mask: mask)
            updatedPhotos.append(photos[idx])
        }
        saveCatalog()
        refreshThumbnailsBatchAsync(updatedPhotos)
        showToast("Đã đồng bộ chỉnh sửa sang \(updatedPhotos.count) ảnh")
    }

    func applyPreset(_ preset: PresetItem, toBatch: Bool) {
        let ids: [UUID] = toBatch ? targetBatchIDs : (activePhotoID.map { [$0] } ?? [])
        guard !ids.isEmpty else { return }

        let keepCropMask = SyncMask(
            whiteBalance: true,
            light: true,
            toneCurve: true,
            colorAndHSL: true,
            colorGrading: true,
            effectsAndDetail: true,
            cropAndGeometry: false
        )

        var updated: [PhotoItem] = []
        for id in ids {
            guard let idx = photos.firstIndex(where: { $0.id == id }) else { continue }
            recordUndoCheckpoint(for: id)
            photos[idx].settings = photos[idx].settings.applying(from: preset.settings, mask: keepCropMask)
            updated.append(photos[idx])
        }
        saveCatalog()
        refreshThumbnailsBatchAsync(updated)
        showToast(updated.count > 1
                  ? "Đã áp màu \"\(preset.name)\" cho \(updated.count) ảnh"
                  : "Đã áp Preset: \(preset.name)")
    }

    func saveCurrentAsCustomPreset(name: String) {
        guard let active = activePhoto else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let preset = PresetItem(
            id: "user_\(UUID().uuidString)",
            name: trimmed,
            category: "Preset của tôi",
            isCustom: true,
            settings: active.settings
        )
        customPresets.insert(preset, at: 0)
        saveCustomPresets()
        showToast("Đã lưu Preset \"\(trimmed)\"")
    }

    func deleteCustomPreset(_ preset: PresetItem) {
        customPresets.removeAll { $0.id == preset.id }
        saveCustomPresets()
    }

    func batchResetSelected() {
        let ids = targetBatchIDs
        guard !ids.isEmpty else { return }
        var updated: [PhotoItem] = []
        for id in ids {
            guard let idx = photos.firstIndex(where: { $0.id == id }) else { continue }
            recordUndoCheckpoint(for: id)
            photos[idx].settings = EditSettings()
            updated.append(photos[idx])
        }
        saveCatalog()
        refreshThumbnailsBatchAsync(updated)
        showToast("Đã đặt lại gốc cho \(updated.count) ảnh")
    }

    func setFlag(_ flag: PhotoFlagStatus, for ids: [UUID]) {
        for id in ids {
            if let idx = photos.firstIndex(where: { $0.id == id }) {
                photos[idx].flag = (photos[idx].flag == flag) ? .unflagged : flag
            }
        }
        saveCatalog()
    }

    func setRating(_ rating: Int, for ids: [UUID]) {
        let clamped = min(max(rating, 0), 5)
        for id in ids {
            if let idx = photos.firstIndex(where: { $0.id == id }) {
                photos[idx].rating = (photos[idx].rating == clamped) ? 0 : clamped
            }
        }
        saveCatalog()
    }

    func deletePhotos(ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        let toRemove = photos.filter { ids.contains($0.id) }
        for item in toRemove {
            try? FileManager.default.removeItem(at: originalURL(for: item))
            try? FileManager.default.removeItem(at: thumbnailURL(for: item))
            undoStacks.removeValue(forKey: item.id)
            redoStacks.removeValue(forKey: item.id)
        }
        photos.removeAll { ids.contains($0.id) }
        selectedIDs.subtract(ids)
        if let active = activePhotoID, ids.contains(active) {
            activePhotoID = photos.first?.id
        }
        if photos.isEmpty {
            workspaceMode = .library
        }
        saveCatalog()
        showToast("Đã xóa \(toRemove.count) ảnh khỏi thư viện")
    }

    // MARK: - Batch Export Triggers

    func exportToPhotosLibrary(
        photosToExport: [PhotoItem],
        format: ExportFormatOption,
        sizing: ExportSizingOption
    ) {
        guard !photosToExport.isEmpty else { return }
        Task {
            let res = await BatchImportExportService.batchExportToPhotoLibrary(
                photos: photosToExport,
                originalsDir: originalsDir,
                format: format,
                sizing: sizing
            ) { [weak self] state in
                self?.batchProgress = state
            }
            self.batchProgress = nil
            if let err = res.errorMessage {
                showToast(err)
            } else if res.failed == 0 {
                showToast("Đã xuất thành công \(res.succeeded) ảnh vào Thư viện Ảnh!")
            } else {
                showToast("Đã xuất \(res.succeeded) ảnh (\(res.failed) lỗi)")
            }
        }
    }

    func exportToFilesFolder(
        photosToExport: [PhotoItem],
        format: ExportFormatOption,
        sizing: ExportSizingOption
    ) {
        guard !photosToExport.isEmpty else { return }
        Task {
            let urls = await BatchImportExportService.batchExportToTemporaryFiles(
                photos: photosToExport,
                originalsDir: originalsDir,
                format: format,
                sizing: sizing
            ) { [weak self] state in
                self?.batchProgress = state
            }
            self.batchProgress = nil
            guard !urls.isEmpty else {
                showToast("Không thể xuất file.")
                return
            }
            self.exportedFileURLsForDocumentExporter = urls
            self.isShowingDocumentExporter = true
        }
    }

    // MARK: - Live Edited Thumbnail Re-renderer

    func refreshThumbnailAsync(for photo: PhotoItem) {
        refreshThumbnailsBatchAsync([photo])
    }

    func refreshThumbnailsBatchAsync(_ items: [PhotoItem]) {
        let origDir = originalsDir
        let thumbDir = thumbnailsDir
        thumbRenderQueue.async { [weak self] in
            for item in items {
                autoreleasepool {
                    let srcURL = origDir.appendingPathComponent(item.storedFilename)
                    let dstURL = thumbDir.appendingPathComponent(item.thumbnailFilename)
                    if !item.settings.isModified {
                        if let rawThumb = RAWImageDecoder.shared.generateThumbnail(from: srcURL, maxPixelSize: 520),
                           let data = rawThumb.jpegData(compressionQuality: 0.84) {
                            try? data.write(to: dstURL, options: .atomic)
                        }
                    } else if let rendered = DevelopRenderEngine.shared.renderPreview(
                        photo: item,
                        fileURL: srcURL,
                        settings: item.settings,
                        includeCrop: true,
                        maxDimension: 520
                    ), let data = rendered.uiImage.jpegData(compressionQuality: 0.84) {
                        try? data.write(to: dstURL, options: .atomic)
                    }
                }
                let id = item.id
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.thumbnailVersion[id, default: 0] += 1
                }
            }
        }
    }

    // MARK: - Toast Helper

    func showToast(_ message: String) {
        toastTask?.cancel()
        withAnimation(.easeInOut(duration: 0.2)) {
            toastMessage = message
        }
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.25)) {
                toastMessage = nil
            }
        }
    }
}
