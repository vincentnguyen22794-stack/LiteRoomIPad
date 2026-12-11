import SwiftUI

struct MainWorkspaceView: View {
    @EnvironmentObject private var store: CatalogStore

    @State private var isShowingFilesImporter: Bool = false
    @State private var isShowingFolderImporter: Bool = false
    @State private var isShowingPhotosImporter: Bool = false
    @State private var isShowingSyncSheet: Bool = false
    @State private var isShowingExportSheet: Bool = false
    @State private var isConfirmingResetActive: Bool = false

    // Develop comparison toggles
    @State private var isSplitBeforeAfter: Bool = false
    @State private var isHoldingOriginal: Bool = false

    private let barBg = Color(red: 0.10, green: 0.11, blue: 0.14)
    private let accentCyan = Color(red: 0.22, green: 0.74, blue: 0.97)
    private let rawAmber = Color(red: 0.98, green: 0.75, blue: 0.18)

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                topStudioHeaderBar
                Divider().background(Color.white.opacity(0.1))

                switch store.workspaceMode {
                case .library:
                    LibraryGridView(
                        onRequestImportFiles: { isShowingFilesImporter = true },
                        onRequestImportFolder: { isShowingFolderImporter = true },
                        onRequestImportPhotos: { isShowingPhotosImporter = true },
                        onRequestBatchSync: { isShowingSyncSheet = true },
                        onRequestBatchExport: { isShowingExportSheet = true }
                    )
                case .develop:
                    DevelopStudioView(
                        isSplitBeforeAfter: $isSplitBeforeAfter,
                        isHoldingOriginal: $isHoldingOriginal,
                        onRequestSyncSheet: { isShowingSyncSheet = true }
                    )
                }
            }

            // Keyboard Shortcuts for iPad Magic Keyboard / External Keyboard
            keyboardShortcutBindings

            // Non-blocking Toast Banner
            if let toast = store.toastMessage {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.86))
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(accentCyan.opacity(0.45), lineWidth: 1))
                        .shadow(color: .black.opacity(0.45), radius: 8)
                        .padding(.bottom, 28)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .allowsHitTesting(false)
            }

            // Batch Import / Export Progress Modal Overlay
            if let prog = store.batchProgress {
                Color.black.opacity(0.62)
                    .ignoresSafeArea()
                VStack(spacing: 14) {
                    ProgressView(value: prog.fraction)
                        .progressViewStyle(.linear)
                        .tint(accentCyan)
                        .frame(width: 280)

                    Text(prog.title)
                        .font(.headline)
                        .foregroundColor(.white)

                    Text("\(prog.current) / \(prog.total) • \(prog.detail)")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.white.opacity(0.75))
                        .lineLimit(1)
                }
                .padding(24)
                .background(Color(red: 0.14, green: 0.16, blue: 0.20))
                .cornerRadius(14)
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )
                .shadow(radius: 20)
            }
        }
        .sheet(isPresented: $isShowingFilesImporter) {
            RawDocumentImporterSheet(allowFolders: false) { urls in
                store.handleImportedFiles(urls)
            }
        }
        .sheet(isPresented: $isShowingFolderImporter) {
            RawDocumentImporterSheet(allowFolders: true) { urls in
                store.handleImportedFiles(urls)
            }
        }
        .sheet(isPresented: $isShowingPhotosImporter) {
            RawPHPickerSheet { results in
                store.handleImportedPHPickerResults(results)
            }
        }
        .sheet(isPresented: $isShowingSyncSheet) {
            BatchSyncSettingsSheet()
                .environmentObject(store)
        }
        .sheet(isPresented: $isShowingExportSheet) {
            BatchExportSheet()
                .environmentObject(store)
        }
        .sheet(isPresented: $store.isShowingDocumentExporter) {
            DocumentFolderExporterSheet(fileURLs: store.exportedFileURLsForDocumentExporter) { saved in
                store.isShowingDocumentExporter = false
                if saved {
                    store.showToast("Đã lưu \(store.exportedFileURLsForDocumentExporter.count) file ra thư mục Tệp!")
                }
            }
        }
        .confirmationDialog(
            "Đặt lại toàn bộ thông số chỉnh sửa của ảnh này về gốc?",
            isPresented: $isConfirmingResetActive,
            titleVisibility: .visible
        ) {
            Button("Đặt lại ảnh gốc (Reset)", role: .destructive) {
                store.resetActivePhoto()
            }
            Button("Hủy", role: .cancel) {}
        }
    }

    // MARK: - Top iPad Studio Toolbar

    private var topStudioHeaderBar: some View {
        HStack(spacing: 10) {
            // App Brand + Mode Switcher (Library Grid <-> Develop Studio)
            HStack(spacing: 4) {
                modeButton(title: "Thư viện (\(store.photos.count))", icon: "square.grid.3x2.fill", mode: .library)
                modeButton(title: "Chỉnh sửa", icon: "slider.horizontal.3", mode: .develop)
            }
            .padding(3)
            .background(Color.white.opacity(0.07))
            .cornerRadius(9)

            // Import Menu (Files CR2/RAW, SD Card Folder, Photos Library)
            Menu {
                Button {
                    isShowingFilesImporter = true
                } label: {
                    Label("Nhập file CR2 / RAW / Ảnh từ Tệp (Files)", systemImage: "doc.badge.plus")
                }

                Button {
                    isShowingFolderImporter = true
                } label: {
                    Label("Nhập nguyên Thư mục / Thẻ nhớ SD", systemImage: "folder.badge.plus")
                }

                Button {
                    isShowingPhotosImporter = true
                } label: {
                    Label("Nhập nhiều ảnh từ Thư viện Ảnh iPad", systemImage: "photo.on.rectangle.angled")
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus.circle.fill")
                    Text("Nhập ảnh / CR2")
                        .font(.subheadline.weight(.bold))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(accentCyan.opacity(0.18))
                .foregroundColor(accentCyan)
                .cornerRadius(8)
            }

            Spacer()

            // Develop Tools when in Develop Mode
            if store.workspaceMode == .develop, let active = store.activePhoto {
                HStack(spacing: 8) {
                    // Undo / Redo
                    Button {
                        store.undoActive()
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .padding(7)
                            .background(Color.white.opacity(0.07))
                            .cornerRadius(7)
                    }
                    .disabled(!store.canUndo(for: active.id))
                    .foregroundColor(store.canUndo(for: active.id) ? .white : .white.opacity(0.28))

                    Button {
                        store.redoActive()
                    } label: {
                        Image(systemName: "arrow.uturn.forward")
                            .padding(7)
                            .background(Color.white.opacity(0.07))
                            .cornerRadius(7)
                    }
                    .disabled(!store.canRedo(for: active.id))
                    .foregroundColor(store.canRedo(for: active.id) ? .white : .white.opacity(0.28))

                    // Split Before / After Toggle
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            isSplitBeforeAfter.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "square.split.2x1")
                            Text("Trước/Sau")
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(isSplitBeforeAfter ? accentCyan : Color.white.opacity(0.07))
                        .foregroundColor(isSplitBeforeAfter ? .black : .white)
                        .cornerRadius(7)
                    }

                    // Copy / Paste / Sync Menu
                    Button {
                        store.copyActiveSettings()
                    } label: {
                        Text("Copy")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(Color.white.opacity(0.07))
                            .foregroundColor(.white)
                            .cornerRadius(7)
                    }

                    Button {
                        store.pasteSettingsToTargetPhotos(useMask: true)
                    } label: {
                        Text("Paste")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(Color.white.opacity(0.07))
                            .foregroundColor(store.clipboardSettings != nil ? accentCyan : .white.opacity(0.3))
                            .cornerRadius(7)
                    }
                    .disabled(store.clipboardSettings == nil)

                    Button {
                        isShowingSyncSheet = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                            Text("Sync")
                        }
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.09))
                        .foregroundColor(.white)
                        .cornerRadius(7)
                    }

                    Button {
                        isConfirmingResetActive = true
                    } label: {
                        Text("Reset")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(Color.white.opacity(0.07))
                            .foregroundColor(active.settings.isModified ? rawAmber : .white.opacity(0.35))
                            .cornerRadius(7)
                    }
                    .disabled(!active.settings.isModified)
                }
            }

            // Export Single / Batch Button
            Button {
                isShowingExportSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "square.and.arrow.up.fill")
                    Text(store.selectedIDs.count > 1 ? "Xuất (\(store.selectedIDs.count))" : "Xuất ảnh")
                        .font(.subheadline.weight(.bold))
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(rawAmber)
                .foregroundColor(.black)
                .cornerRadius(8)
            }
            .disabled(store.photos.isEmpty)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(barBg)
    }

    private func modeButton(title: String, icon: String, mode: WorkspaceMode) -> some View {
        let active = store.workspaceMode == mode
        return Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                if mode == .develop && store.activePhotoID == nil {
                    store.activePhotoID = store.filteredPhotos.first?.id ?? store.photos.first?.id
                }
                store.workspaceMode = mode
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.bold))
                Text(title)
                    .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(active ? accentCyan : Color.clear)
            .foregroundColor(active ? .black : .white.opacity(0.78))
            .cornerRadius(7)
        }
        .buttonStyle(.plain)
    }

    // Hidden iPad Keyboard Shortcut Receivers (Cmd+Z, Cmd+Shift+Z, Cmd+C, Cmd+V)
    private var keyboardShortcutBindings: some View {
        Group {
            Button("") { store.undoActive() }
                .keyboardShortcut("z", modifiers: .command)
            Button("") { store.redoActive() }
                .keyboardShortcut("z", modifiers: [.command, .shift])
            Button("") { store.copyActiveSettings() }
                .keyboardShortcut("c", modifiers: [.command, .shift])
            Button("") { store.pasteSettingsToTargetPhotos(useMask: true) }
                .keyboardShortcut("v", modifiers: [.command, .shift])
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .allowsHitTesting(false)
    }
}
