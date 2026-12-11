import SwiftUI
import UIKit

final class DevelopPreviewScheduler: ObservableObject {
    private let queue = DispatchQueue(label: "com.literoom.develop.preview", qos: .userInteractive)
    private let lock = NSLock()
    private var isRunning = false
    private var pendingJob: (() -> Void)?

    func scheduleRender(
        photo: PhotoItem,
        fileURL: URL,
        includeCrop: Bool,
        onComplete: @escaping @MainActor (UUID, UIImage, HistogramData) -> Void
    ) {
        let targetID = photo.id
        let settingsSnapshot = photo.settings
        let job = { [weak self] in
            if let res = DevelopRenderEngine.shared.renderPreview(
                photo: photo,
                fileURL: fileURL,
                settings: settingsSnapshot,
                includeCrop: includeCrop,
                maxDimension: 1900
            ) {
                Task { @MainActor in
                    onComplete(targetID, res.uiImage, res.histogram)
                }
            }
            self?.finishCurrent()
        }

        lock.lock()
        if isRunning {
            pendingJob = job
            lock.unlock()
            return
        }
        isRunning = true
        lock.unlock()
        queue.async(execute: job)
    }

    private func finishCurrent() {
        lock.lock()
        let next = pendingJob
        pendingJob = nil
        if let next {
            lock.unlock()
            queue.async(execute: next)
        } else {
            isRunning = false
            lock.unlock()
        }
    }
}

struct DevelopStudioView: View {
    @EnvironmentObject private var store: CatalogStore

    @Binding var isSplitBeforeAfter: Bool
    @Binding var isHoldingOriginal: Bool
    let onRequestSyncSheet: () -> Void

    @StateObject private var scheduler = DevelopPreviewScheduler()
    @State private var inspectorTab: DevelopInspectorTab = .light
    @State private var renderedImage: UIImage?
    @State private var originalImage: UIImage?
    @State private var loadedOriginalForID: UUID?
    @State private var histogram: HistogramData = .empty
    @State private var isFilmstripVisible: Bool = true

    private let accentCyan = Color(red: 0.22, green: 0.74, blue: 0.97)
    private let rawAmber = Color(red: 0.98, green: 0.75, blue: 0.18)

    var body: some View {
        GeometryReader { geo in
            let isLandscapeWide = geo.size.width >= 760

            if let photo = store.activePhoto {
                if isLandscapeWide {
                    // Classic iPad Lightroom Landscape Layout: [Canvas + Rating Bar + Filmstrip] | [375pt Inspector]
                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            canvasArea(for: photo)
                            cullingAndFilmstripHeader(for: photo)
                            if isFilmstripVisible {
                                filmstripBar(activeID: photo.id)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                        Divider().background(Color.white.opacity(0.1))

                        InspectorPanelsView(
                            photo: photo,
                            histogram: histogram,
                            selectedTab: $inspectorTab
                        )
                        .frame(width: min(385, max(335, geo.size.width * 0.33)))
                    }
                } else {
                    // Portrait / Split-View Adaptive iPad Layout
                    VStack(spacing: 0) {
                        canvasArea(for: photo)
                            .frame(height: max(250, geo.size.height * 0.44))

                        cullingAndFilmstripHeader(for: photo)
                        if isFilmstripVisible {
                            filmstripBar(activeID: photo.id)
                        }

                        Divider().background(Color.white.opacity(0.1))

                        InspectorPanelsView(
                            photo: photo,
                            histogram: histogram,
                            selectedTab: $inspectorTab
                        )
                        .frame(maxHeight: .infinity)
                    }
                }
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 44))
                        .foregroundColor(.secondary)
                    Text("Chọn hoặc nhập một ảnh từ Thư viện để bắt đầu chỉnh sửa")
                        .font(.headline)
                        .foregroundColor(.white.opacity(0.8))
                    Button("Quay về Thư viện Ảnh") {
                        store.workspaceMode = .library
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accentCyan)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(red: 0.08, green: 0.09, blue: 0.11))
            }
        }
        .onAppear {
            triggerFullReload(resetImages: false)
        }
        .onChange(of: store.activePhotoID) { _ in
            triggerFullReload(resetImages: true)
        }
        .onChange(of: store.activePhoto?.settings) { _ in
            schedulePreviewUpdate()
        }
        .onChange(of: inspectorTab) { _ in
            schedulePreviewUpdate()
        }
    }

    // MARK: - Interactive Canvas Wrapper

    private func canvasArea(for photo: PhotoItem) -> some View {
        DevelopCanvasView(
            renderedImage: renderedImage,
            originalImage: originalImage,
            isCropMode: inspectorTab == .crop,
            isHoldingOriginal: $isHoldingOriginal,
            isSplitBeforeAfter: $isSplitBeforeAfter,
            cropRect: Binding(
                get: { photo.settings.cropRect },
                set: { newRect in
                    store.updateActiveSettingsLive { $0.cropRect = newRect }
                }
            ),
            cropAspect: photo.settings.cropAspect,
            onBeginCropDrag: { store.recordUndoCheckpoint(for: photo.id) },
            onEndCropDrag: { store.commitActiveSettingsEdit() }
        )
    }

    // MARK: - Quick Culling (Flag / 1-5 Stars) & Filmstrip Multi-Sync Strip Header

    private func cullingAndFilmstripHeader(for photo: PhotoItem) -> some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    isFilmstripVisible.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isFilmstripVisible ? "chevron.down.square.fill" : "chevron.up.square.fill")
                    Text("Filmstrip (\(filmstripPhotos.count))")
                        .font(.caption.weight(.semibold))
                }
                .foregroundColor(.white.opacity(0.82))
            }
            .buttonStyle(.plain)

            Divider().frame(height: 16)

            // Pick / Reject Flag
            Button {
                store.setFlag(.picked, for: [photo.id])
            } label: {
                Image(systemName: photo.flag == .picked ? "flag.fill" : "flag")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(photo.flag == .picked ? .green : .white.opacity(0.65))
            }
            .buttonStyle(.plain)

            // 1..5 Star Rating
            HStack(spacing: 3) {
                ForEach(1...5, id: \.self) { star in
                    Button {
                        store.setRating(star, for: [photo.id])
                    } label: {
                        Image(systemName: star <= photo.rating ? "star.fill" : "star")
                            .font(.system(size: 12))
                            .foregroundColor(star <= photo.rating ? rawAmber : .white.opacity(0.38))
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer()

            // Multi-Photo Filmstrip Selection & Instant Sync right inside Develop!
            Button {
                store.isMultiSelectMode.toggle()
                if store.isMultiSelectMode, let activeID = store.activePhotoID {
                    store.selectedIDs.insert(activeID)
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: store.isMultiSelectMode ? "checkmark.circle.fill" : "checkmark.circle")
                    Text(store.isMultiSelectMode ? "Đang chọn (\(store.selectedIDs.count))" : "Chọn nhiều ảnh")
                }
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(store.isMultiSelectMode ? rawAmber : Color.white.opacity(0.08))
                .foregroundColor(store.isMultiSelectMode ? .black : .white.opacity(0.88))
                .cornerRadius(6)
            }
            .buttonStyle(.plain)

            if store.isMultiSelectMode {
                Button {
                    store.selectAllFiltered()
                } label: {
                    Text("Chọn hết")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.09))
                        .foregroundColor(.white)
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)

                Button(action: onRequestSyncSheet) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                        Text("Đồng bộ (\(max(0, store.selectedIDs.subtracting([photo.id]).count)))")
                    }
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(accentCyan)
                    .foregroundColor(.black)
                    .cornerRadius(6)
                }
                .buttonStyle(.plain)
                .disabled(store.selectedIDs.subtracting([photo.id]).isEmpty)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(Color(red: 0.11, green: 0.13, blue: 0.16))
    }

    // MARK: - Bottom Filmstrip

    private var filmstripPhotos: [PhotoItem] {
        let list = store.filteredPhotos
        if let active = store.activePhoto, !list.contains(where: { $0.id == active.id }) {
            return [active] + list
        }
        return list
    }

    private func filmstripBar(activeID: UUID) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    ForEach(filmstripPhotos) { item in
                        FilmstripThumbCell(
                            photo: item,
                            thumbURL: store.thumbnailURL(for: item),
                            thumbVersion: store.thumbnailVersion[item.id, default: 0],
                            isActive: item.id == activeID,
                            isSelected: store.selectedIDs.contains(item.id),
                            isMultiSelectMode: store.isMultiSelectMode,
                            onTap: {
                                store.activePhotoID = item.id
                                if store.isMultiSelectMode {
                                    store.selectedIDs.insert(item.id)
                                }
                            },
                            onToggleCheckbox: {
                                if !store.isMultiSelectMode {
                                    store.isMultiSelectMode = true
                                    store.selectedIDs.insert(activeID)
                                }
                                store.toggleSelection(for: item.id)
                            }
                        )
                        .id(item.id)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .frame(height: 86)
            .background(Color(red: 0.09, green: 0.10, blue: 0.12))
            .onAppear {
                proxy.scrollTo(activeID, anchor: .center)
            }
        }
    }

    // MARK: - Render Triggers

    private func triggerFullReload(resetImages: Bool) {
        guard let photo = store.activePhoto else {
            renderedImage = nil
            originalImage = nil
            return
        }
        if resetImages && loadedOriginalForID != photo.id {
            renderedImage = nil
            originalImage = nil
        }

        let targetID = photo.id
        let url = store.originalURL(for: photo)

        if loadedOriginalForID != targetID {
            loadedOriginalForID = targetID
            Task.detached(priority: .userInitiated) {
                let orig = DevelopRenderEngine.shared.renderOriginalPreview(photo: photo, fileURL: url, maxDimension: 1900)
                await MainActor.run {
                    if self.store.activePhotoID == targetID {
                        self.originalImage = orig
                    }
                }
            }
        }

        schedulePreviewUpdate()
    }

    private func schedulePreviewUpdate() {
        guard let photo = store.activePhoto else { return }
        let url = store.originalURL(for: photo)
        let includeCrop = (inspectorTab != .crop)
        scheduler.scheduleRender(photo: photo, fileURL: url, includeCrop: includeCrop) { id, img, hist in
            guard self.store.activePhotoID == id else { return }
            self.renderedImage = img
            self.histogram = hist
        }
    }
}

// MARK: - Filmstrip Thumbnail Cell

private struct FilmstripThumbCell: View {
    let photo: PhotoItem
    let thumbURL: URL
    let thumbVersion: Int
    let isActive: Bool
    let isSelected: Bool
    let isMultiSelectMode: Bool
    let onTap: () -> Void
    let onToggleCheckbox: () -> Void

    @State private var thumb: UIImage?

    private let accentCyan = Color(red: 0.22, green: 0.74, blue: 0.97)
    private let rawAmber = Color(red: 0.98, green: 0.75, blue: 0.18)

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(red: 0.14, green: 0.15, blue: 0.18)
                .frame(width: 92, height: 68)
                .overlay {
                    if let thumb {
                        Image(uiImage: thumb)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 92, height: 68)
                            .clipped()
                    }
                }

            HStack(spacing: 3) {
                if photo.isRAW {
                    Text(photo.fileExtension.uppercased())
                        .font(.system(size: 8, weight: .heavy))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1.5)
                        .background(rawAmber.opacity(0.92))
                        .foregroundColor(.black)
                        .cornerRadius(3)
                }
                if photo.settings.isModified {
                    Circle()
                        .fill(accentCyan)
                        .frame(width: 7, height: 7)
                }
                Spacer()
                if isMultiSelectMode || isSelected {
                    Button(action: onToggleCheckbox) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(isSelected ? accentCyan : .white.opacity(0.8))
                            .shadow(color: .black.opacity(0.6), radius: 1)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
        }
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(
                    isActive ? Color.white : (isSelected ? accentCyan : Color.white.opacity(0.12)),
                    lineWidth: isActive ? 2.4 : (isSelected ? 2.0 : 1.0)
                )
        )
        .onTapGesture(perform: onTap)
        .task(id: "\(photo.id.uuidString)_\(thumbVersion)") {
            let url = thumbURL
            Task.detached(priority: .utility) {
                if let data = try? Data(contentsOf: url), let img = UIImage(data: data) {
                    await MainActor.run {
                        self.thumb = img
                    }
                }
            }
        }
    }
}
