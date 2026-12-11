import Foundation
import Photos
import PhotosUI
import UIKit
import UniformTypeIdentifiers

struct BatchProgressState: Equatable {
    var title: String
    var current: Int
    var total: Int
    var detail: String

    var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1.0, max(0.0, Double(current) / Double(total)))
    }
}

enum BatchImportExportService {

    // MARK: - Import Multiple Files / Folders from Files App or Open-In (CR2, RAW, JPG, etc.)

    static func importFileURLs(
        _ urls: [URL],
        originalsDir: URL,
        thumbnailsDir: URL,
        onProgress: @escaping @MainActor (BatchProgressState) -> Void
    ) async -> [PhotoItem] {
        // Expand directories if the user selected an entire SD card folder
        var expandedURLs: [(url: URL, securityScoped: Bool)] = []
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                if let enumerator = FileManager.default.enumerator(
                    at: url,
                    includingPropertiesForKeys: [.isRegularFileKey],
                    options: [.skipsHiddenFiles]
                ) {
                    for case let childURL as URL in enumerator {
                        let ext = childURL.pathExtension.lowercased()
                        if PhotoItem.supportedImageExtensions.contains(ext) {
                            expandedURLs.append((childURL, false))
                        }
                    }
                }
                if scoped { url.stopAccessingSecurityScopedResource() }
            } else {
                let ext = url.pathExtension.lowercased()
                if PhotoItem.supportedImageExtensions.contains(ext) {
                    expandedURLs.append((url, scoped))
                } else {
                    if scoped { url.stopAccessingSecurityScopedResource() }
                }
            }
        }

        let total = expandedURLs.count
        guard total > 0 else { return [] }

        var imported: [PhotoItem] = []
        imported.reserveCapacity(total)

        for (index, entry) in expandedURLs.enumerated() {
            let srcURL = entry.url
            let filename = srcURL.lastPathComponent
            await onProgress(BatchProgressState(
                title: "Đang nhập ảnh & giải mã RAW...",
                current: index + 1,
                total: total,
                detail: filename
            ))

            let item: PhotoItem? = autoreleasepool {
                defer {
                    if entry.securityScoped {
                        srcURL.stopAccessingSecurityScopedResource()
                    }
                }
                return ingestSingleFile(
                    at: srcURL,
                    preferredOriginalName: filename,
                    originalsDir: originalsDir,
                    thumbnailsDir: thumbnailsDir
                )
            }

            if let item {
                imported.append(item)
            }
        }

        return imported
    }

    // MARK: - Import Multiple Photos from iPad Photos Library (Preserving True RAW .CR2 / .DNG!)

    static func importPHPickerResults(
        _ results: [PHPickerResult],
        originalsDir: URL,
        thumbnailsDir: URL,
        onProgress: @escaping @MainActor (BatchProgressState) -> Void
    ) async -> [PhotoItem] {
        let total = results.count
        guard total > 0 else { return [] }

        var imported: [PhotoItem] = []
        imported.reserveCapacity(total)

        for (index, result) in results.enumerated() {
            let provider = result.itemProvider
            let suggestedName = provider.suggestedName ?? "IMG_\(1000 + index)"
            await onProgress(BatchProgressState(
                title: "Đang nhập từ Thư viện Ảnh...",
                current: index + 1,
                total: total,
                detail: suggestedName
            ))

            if let tempSaved = await copyBestRepresentationFromProvider(provider, suggestedName: suggestedName) {
                let item: PhotoItem? = autoreleasepool {
                    defer { try? FileManager.default.removeItem(at: tempSaved.tempURL) }
                    return ingestSingleFile(
                        at: tempSaved.tempURL,
                        preferredOriginalName: tempSaved.originalFilename,
                        originalsDir: originalsDir,
                        thumbnailsDir: thumbnailsDir
                    )
                }
                if let item {
                    imported.append(item)
                }
            }
        }

        return imported
    }

    private static func copyBestRepresentationFromProvider(
        _ provider: NSItemProvider,
        suggestedName: String
    ) async -> (tempURL: URL, originalFilename: String)? {
        let registered = provider.registeredTypeIdentifiers

        // Prioritize true Camera RAW (.CR2, .CR3, .DNG, .NEF, .ARW...) before generic compressed JPEG/HEIC!
        let chosenUTI: String = {
            if let rawId = registered.first(where: { id in
                let lower = id.lowercased()
                if lower.contains("cr2") || lower.contains("cr3") || lower.contains("raw") || lower.contains("dng") {
                    return true
                }
                if let ut = UTType(id), ut.conforms(to: .rawImage) {
                    return true
                }
                return false
            }) {
                return rawId
            }
            if provider.hasItemConformingToTypeIdentifier(UTType.rawImage.identifier) {
                return UTType.rawImage.identifier
            }
            if let firstImg = registered.first(where: { id in
                if let ut = UTType(id), ut.conforms(to: .image) { return true }
                return false
            }) {
                return firstImg
            }
            return UTType.image.identifier
        }()

        return await withCheckedContinuation { continuation in
            provider.loadFileRepresentation(forTypeIdentifier: chosenUTI) { url, _ in
                guard let srcURL = url else {
                    continuation.resume(returning: nil)
                    return
                }
                let ext: String = {
                    let pathExt = srcURL.pathExtension.lowercased()
                    if !pathExt.isEmpty { return pathExt }
                    if let ut = UTType(chosenUTI), let preferred = ut.preferredFilenameExtension {
                        return preferred.lowercased()
                    }
                    return "jpg"
                }()

                let cleanBase = (suggestedName as NSString).deletingPathExtension
                let origName = "\(cleanBase).\(ext.uppercased())"
                let tempDest = FileManager.default.temporaryDirectory
                    .appendingPathComponent("import_\(UUID().uuidString).\(ext)")
                do {
                    if FileManager.default.fileExists(atPath: tempDest.path) {
                        try FileManager.default.removeItem(at: tempDest)
                    }
                    try FileManager.default.copyItem(at: srcURL, to: tempDest)
                    continuation.resume(returning: (tempDest, origName))
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    // MARK: - Shared Single-File Ingest

    static func ingestSingleFile(
        at sourceURL: URL,
        preferredOriginalName: String,
        originalsDir: URL,
        thumbnailsDir: URL
    ) -> PhotoItem? {
        let id = UUID()
        let ext = sourceURL.pathExtension.lowercased().isEmpty ? "jpg" : sourceURL.pathExtension.lowercased()
        let storedFilename = "\(id.uuidString).\(ext)"
        let thumbFilename = "\(id.uuidString)_thumb.jpg"

        let destURL = originalsDir.appendingPathComponent(storedFilename)
        let thumbURL = thumbnailsDir.appendingPathComponent(thumbFilename)

        do {
            if FileManager.default.fileExists(atPath: destURL.path) {
                try FileManager.default.removeItem(at: destURL)
            }
            try FileManager.default.copyItem(at: sourceURL, to: destURL)
        } catch {
            return nil
        }

        let fileSize: Int64 = {
            let attrs = try? FileManager.default.attributesOfItem(atPath: destURL.path)
            return (attrs?[.size] as? Int64) ?? 0
        }()

        let exif = RAWImageDecoder.shared.extractMetadata(from: destURL)
        let isRAW = PhotoItem.supportedRAWExtensions.contains(ext)

        guard let thumbImg = RAWImageDecoder.shared.generateThumbnail(from: destURL, maxPixelSize: 520),
              let thumbData = thumbImg.jpegData(compressionQuality: 0.84) else {
            try? FileManager.default.removeItem(at: destURL)
            return nil
        }

        try? thumbData.write(to: thumbURL, options: .atomic)

        return PhotoItem(
            id: id,
            originalFilename: preferredOriginalName,
            storedFilename: storedFilename,
            thumbnailFilename: thumbFilename,
            fileExtension: ext.uppercased(),
            isRAW: isRAW,
            fileSizeBytes: fileSize,
            importedAt: Date(),
            flag: .unflagged,
            rating: 0,
            exif: exif,
            settings: EditSettings()
        )
    }

    // MARK: - Batch Export to iPad Photos Library

    static func batchExportToPhotoLibrary(
        photos: [PhotoItem],
        originalsDir: URL,
        format: ExportFormatOption,
        sizing: ExportSizingOption,
        onProgress: @escaping @MainActor (BatchProgressState) -> Void
    ) async -> (succeeded: Int, failed: Int, errorMessage: String?) {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            return (0, photos.count, "Chưa cấp quyền lưu vào Thư viện Ảnh trong Cài đặt iPad.")
        }

        var okCount = 0
        var failCount = 0
        let total = photos.count

        for (idx, photo) in photos.enumerated() {
            await onProgress(BatchProgressState(
                title: "Đang xuất vào Thư viện Ảnh...",
                current: idx + 1,
                total: total,
                detail: photo.originalFilename
            ))

            let fileURL = originalsDir.appendingPathComponent(photo.storedFilename)
            guard let data = DevelopRenderEngine.shared.renderExportData(
                photo: photo,
                fileURL: fileURL,
                format: format,
                sizing: sizing
            ) else {
                failCount += 1
                continue
            }

            let saved = await saveImageDataToPhotos(data: data)
            if saved {
                okCount += 1
            } else {
                failCount += 1
            }
        }

        return (okCount, failCount, nil)
    }

    private static func saveImageDataToPhotos(data: Data) async -> Bool {
        await withCheckedContinuation { continuation in
            PHPhotoLibrary.shared().performChanges({
                let req = PHAssetCreationRequest.forAsset()
                req.addResource(with: .photo, data: data, options: nil)
            }, completionHandler: { success, _ in
                continuation.resume(returning: success)
            })
        }
    }

    // MARK: - Batch Export to Files Folder (For Saving to Files / SD Card / AirDrop)

    static func batchExportToTemporaryFiles(
        photos: [PhotoItem],
        originalsDir: URL,
        format: ExportFormatOption,
        sizing: ExportSizingOption,
        onProgress: @escaping @MainActor (BatchProgressState) -> Void
    ) async -> [URL] {
        let batchFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent("LiteRoom_Export_\(Int(Date().timeIntervalSince1970))", isDirectory: true)
        try? FileManager.default.createDirectory(at: batchFolder, withIntermediateDirectories: true)

        var exportedURLs: [URL] = []
        let total = photos.count
        var usedNames = Set<String>()

        for (idx, photo) in photos.enumerated() {
            await onProgress(BatchProgressState(
                title: "Đang kết xuất file chất lượng cao...",
                current: idx + 1,
                total: total,
                detail: photo.originalFilename
            ))

            let srcURL = originalsDir.appendingPathComponent(photo.storedFilename)
            guard let data = DevelopRenderEngine.shared.renderExportData(
                photo: photo,
                fileURL: srcURL,
                format: format,
                sizing: sizing
            ) else {
                continue
            }

            let baseName = (photo.originalFilename as NSString).deletingPathExtension
            var candidate = "\(baseName)_LR.\(format.fileExtension)"
            var suffix = 2
            while usedNames.contains(candidate.lowercased()) {
                candidate = "\(baseName)_LR_\(suffix).\(format.fileExtension)"
                suffix += 1
            }
            usedNames.insert(candidate.lowercased())

            let outURL = batchFolder.appendingPathComponent(candidate)
            do {
                try data.write(to: outURL, options: .atomic)
                exportedURLs.append(outURL)
            } catch {
                continue
            }
        }

        return exportedURLs
    }
}
