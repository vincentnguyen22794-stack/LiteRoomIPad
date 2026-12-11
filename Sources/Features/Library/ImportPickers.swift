import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Multi-Photo Picker from iPad Photos Library (Preserving Original CR2 / RAW Bytes!)

struct RawPHPickerSheet: UIViewControllerRepresentable {
    let onComplete: ([PHPickerResult]) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.selectionLimit = 0 // Unlimited multi-select
        config.filter = .images
        // .current prevents iPadOS from transcoding Canon .CR2 / .DNG RAW files into 8-bit JPEG!
        config.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: RawPHPickerSheet

        init(parent: RawPHPickerSheet) {
            self.parent = parent
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.dismiss()
            if !results.isEmpty {
                parent.onComplete(results)
            }
        }
    }
}

// MARK: - Multi-File & Folder RAW / CR2 Picker from iPad Files / SD Card Reader

struct RawDocumentImporterSheet: UIViewControllerRepresentable {
    let allowFolders: Bool
    let onPickURLs: ([URL]) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        var types: [UTType] = [.rawImage, .image, .data]
        if let cr2 = UTType("com.canon.cr2-raw-image") {
            types.insert(cr2, at: 0)
        }
        if let cr3 = UTType("com.canon.cr3-raw-image") {
            types.insert(cr3, at: 1)
        }
        if allowFolders {
            types = [.folder]
        }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: false)
        picker.allowsMultipleSelection = true
        picker.shouldShowFileExtensions = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: RawDocumentImporterSheet

        init(parent: RawDocumentImporterSheet) {
            self.parent = parent
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            parent.dismiss()
            if !urls.isEmpty {
                parent.onPickURLs(urls)
            }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.dismiss()
        }
    }
}

// MARK: - Batch Export Folder / Files Saver Sheet

struct DocumentFolderExporterSheet: UIViewControllerRepresentable {
    let fileURLs: [URL]
    let onFinish: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: fileURLs, asCopy: true)
        picker.shouldShowFileExtensions = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: DocumentFolderExporterSheet

        init(parent: DocumentFolderExporterSheet) {
            self.parent = parent
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            parent.onFinish(true)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.onFinish(false)
        }
    }
}
