import SwiftUI
import UIKit

struct DevelopCanvasView: View {
    let renderedImage: UIImage?
    let originalImage: UIImage?
    let isCropMode: Bool
    @Binding var isHoldingOriginal: Bool
    @Binding var isSplitBeforeAfter: Bool
    @Binding var cropRect: NormalizedCropRect
    let cropAspect: CropAspectPreset
    let onBeginCropDrag: () -> Void
    let onEndCropDrag: () -> Void

    @State private var zoomScale: CGFloat = 1.0
    @State private var lastZoomScale: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero
    @State private var lastPanOffset: CGSize = .zero
    @State private var splitRatio: CGFloat = 0.5

    private let accentCyan = Color(red: 0.22, green: 0.74, blue: 0.97)

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(red: 0.07, green: 0.08, blue: 0.10)

                if let activeImg = renderedImage ?? originalImage {
                    if isCropMode {
                        cropWorkspace(image: activeImg, canvasSize: geo.size)
                    } else if isSplitBeforeAfter, let beforeImg = originalImage {
                        splitComparisonWorkspace(before: beforeImg, after: activeImg, canvasSize: geo.size)
                    } else {
                        standardZoomCanvas(
                            displayImg: isHoldingOriginal ? (originalImage ?? activeImg) : activeImg
                        )
                    }
                } else {
                    VStack(spacing: 12) {
                        ProgressView()
                            .scaleEffect(1.2)
                            .tint(accentCyan)
                        Text("Đang giải mã dữ liệu RAW 16-bit...")
                            .font(.footnote.weight(.medium))
                            .foregroundColor(.white.opacity(0.7))
                    }
                }

                // Floating Status Pill (Zoom level or Before indicator)
                VStack {
                    HStack {
                        if isHoldingOriginal {
                            statusBadge("ẢNH GỐC (TRƯỚC CHỈNH SỬA)", color: .orange)
                        } else if isCropMode {
                            statusBadge("CHẾ ĐỘ CẮT & XOAY KHUNG HÌNH — Kéo góc hoặc khung để cắt", color: accentCyan)
                        } else if zoomScale > 1.04 {
                            Button {
                                resetZoom()
                            } label: {
                                statusBadge(String(format: "Thu phóng %.1fx • Chạm để thu nhỏ", zoomScale), color: .white.opacity(0.85))
                            }
                        }
                        Spacer()
                    }
                    .padding(12)
                    Spacer()
                }
            }
        }
        .clipped()
        .onChange(of: isCropMode) { _ in
            resetZoom()
        }
    }

    // MARK: - Standard Pinch-Zoom / Pan / Hold-Before Canvas

    private func standardZoomCanvas(displayImg: UIImage) -> some View {
        Image(uiImage: displayImg)
            .resizable()
            .scaledToFit()
            .scaleEffect(zoomScale)
            .offset(panOffset)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                MagnificationGesture()
                    .onChanged { val in
                        zoomScale = min(max(lastZoomScale * val, 1.0), 6.0)
                    }
                    .onEnded { _ in
                        lastZoomScale = zoomScale
                        if zoomScale <= 1.03 {
                            resetZoom()
                        }
                    }
            )
            .simultaneousGesture(
                DragGesture()
                    .onChanged { value in
                        guard zoomScale > 1.03 else { return }
                        panOffset = CGSize(
                            width: lastPanOffset.width + value.translation.width,
                            height: lastPanOffset.height + value.translation.height
                        )
                    }
                    .onEnded { _ in
                        lastPanOffset = panOffset
                    }
            )
            .onTapGesture(count: 2) {
                withAnimation(.easeInOut(duration: 0.22)) {
                    if zoomScale > 1.05 {
                        resetZoom()
                    } else {
                        zoomScale = 2.5
                        lastZoomScale = 2.5
                    }
                }
            }
            .onLongPressGesture(minimumDuration: 0.16, pressing: { pressing in
                if zoomScale <= 1.03 {
                    isHoldingOriginal = pressing
                }
            }, perform: {})
    }

    // MARK: - Interactive Split-Screen Before / After Wipe

    private func splitComparisonWorkspace(before: UIImage, after: UIImage, canvasSize: CGSize) -> some View {
        let padded = CGSize(width: max(40, canvasSize.width - 28), height: max(40, canvasSize.height - 28))
        let fitRect = Self.aspectFitRect(imageSize: after.size, in: CGRect(origin: CGPoint(x: 14, y: 14), size: padded))
        let splitX = fitRect.minX + fitRect.width * splitRatio

        return ZStack {
            // Right / Full: Edited After Image
            Image(uiImage: after)
                .resizable()
                .frame(width: fitRect.width, height: fitRect.height)
                .position(x: fitRect.midX, y: fitRect.midY)

            // Left Clipped: Original Before Image
            Image(uiImage: before)
                .resizable()
                .scaledToFit()
                .frame(width: fitRect.width, height: fitRect.height)
                .position(x: fitRect.midX, y: fitRect.midY)
                .mask(
                    HStack(spacing: 0) {
                        Rectangle()
                            .frame(width: max(0, splitX))
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                )

            // Labels
            VStack {
                Spacer()
                HStack {
                    Text("TRƯỚC (GỐC)")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.65))
                        .foregroundColor(.white)
                        .cornerRadius(5)
                    Spacer()
                    Text("SAU (ĐÃ CHỈNH)")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(accentCyan.opacity(0.88))
                        .foregroundColor(.black)
                        .cornerRadius(5)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }

            // Vertical Divider Line & Drag Handle
            Rectangle()
                .fill(Color.white)
                .frame(width: 2, height: fitRect.height)
                .shadow(color: .black.opacity(0.6), radius: 2)
                .position(x: splitX, y: fitRect.midY)

            Circle()
                .fill(Color.white)
                .frame(width: 36, height: 36)
                .shadow(color: .black.opacity(0.45), radius: 4)
                .overlay(
                    Image(systemName: "arrow.left.and.right")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.black)
                )
                .position(x: splitX, y: fitRect.midY)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { val in
                            let ratio = (val.location.x - fitRect.minX) / max(fitRect.width, 1)
                            splitRatio = min(max(ratio, 0.04), 0.96)
                        }
                )
        }
    }

    // MARK: - Interactive Lightroom Rule-of-Thirds Crop Box

    private func cropWorkspace(image: UIImage, canvasSize: CGSize) -> some View {
        let inset: CGFloat = 28
        let avail = CGRect(
            x: inset,
            y: inset,
            width: max(60, canvasSize.width - inset * 2),
            height: max(60, canvasSize.height - inset * 2)
        )
        let imgRect = Self.aspectFitRect(imageSize: image.size, in: avail)

        return ZStack {
            Image(uiImage: image)
                .resizable()
                .frame(width: imgRect.width, height: imgRect.height)
                .position(x: imgRect.midX, y: imgRect.midY)

            CropOverlayInteractiveView(
                imageRect: imgRect,
                sourcePixelSize: image.size,
                cropRect: $cropRect,
                aspectPreset: cropAspect,
                onBeginDrag: onBeginCropDrag,
                onEndDrag: onEndCropDrag
            )
        }
    }

    private func statusBadge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.75))
            .foregroundColor(color)
            .cornerRadius(7)
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .stroke(color.opacity(0.35), lineWidth: 1)
            )
    }

    private func resetZoom() {
        withAnimation(.easeOut(duration: 0.2)) {
            zoomScale = 1.0
            lastZoomScale = 1.0
            panOffset = .zero
            lastPanOffset = .zero
        }
    }

    static func aspectFitRect(imageSize: CGSize, in bounds: CGRect) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0, bounds.width > 0, bounds.height > 0 else {
            return bounds
        }
        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(
            x: bounds.midX - w * 0.5,
            y: bounds.midY - h * 0.5,
            width: w,
            height: h
        )
    }
}

// MARK: - Interactive Crop Overlay Subview

private struct CropOverlayInteractiveView: View {
    let imageRect: CGRect
    let sourcePixelSize: CGSize
    @Binding var cropRect: NormalizedCropRect
    let aspectPreset: CropAspectPreset
    let onBeginDrag: () -> Void
    let onEndDrag: () -> Void

    @State private var dragStartCrop: NormalizedCropRect?

    var body: some View {
        let box = CGRect(
            x: imageRect.minX + CGFloat(cropRect.x) * imageRect.width,
            y: imageRect.minY + CGFloat(cropRect.y) * imageRect.height,
            width: CGFloat(cropRect.width) * imageRect.width,
            height: CGFloat(cropRect.height) * imageRect.height
        )

        ZStack {
            // Dimmed mask outside crop box
            Canvas { ctx, _ in
                var outer = Path()
                outer.addRect(imageRect)
                outer.addRect(box)
                ctx.fill(outer, with: .color(Color.black.opacity(0.58)), style: FillStyle(eoFill: true))

                // Rule of thirds lines
                for i in 1...2 {
                    let vx = box.minX + box.width * CGFloat(i) / 3.0
                    let hy = box.minY + box.height * CGFloat(i) / 3.0
                    var grid = Path()
                    grid.move(to: CGPoint(x: vx, y: box.minY))
                    grid.addLine(to: CGPoint(x: vx, y: box.maxY))
                    grid.move(to: CGPoint(x: box.minX, y: hy))
                    grid.addLine(to: CGPoint(x: box.maxX, y: hy))
                    ctx.stroke(grid, with: .color(.white.opacity(0.42)), lineWidth: 0.9)
                }

                // Crop border
                var border = Path()
                border.addRect(box)
                ctx.stroke(border, with: .color(.white), lineWidth: 1.8)
            }
            .allowsHitTesting(false)

            // Interior drag area to pan the crop window
            Rectangle()
                .fill(Color.white.opacity(0.001))
                .frame(width: max(20, box.width - 36), height: max(20, box.height - 36))
                .position(x: box.midX, y: box.midY)
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { val in
                            if dragStartCrop == nil {
                                dragStartCrop = cropRect
                                onBeginDrag()
                            }
                            guard let base = dragStartCrop else { return }
                            let dx = Double(val.translation.width / max(imageRect.width, 1))
                            let dy = Double(val.translation.height / max(imageRect.height, 1))
                            var next = base
                            next.x = min(max(base.x + dx, 0.0), 1.0 - base.width)
                            next.y = min(max(base.y + dy, 0.0), 1.0 - base.height)
                            cropRect = next.clamped()
                        }
                        .onEnded { _ in
                            dragStartCrop = nil
                            onEndDrag()
                        }
                )

            // 4 Corner Handles
            cornerHandle(at: CGPoint(x: box.minX, y: box.minY), isLeft: true, isTop: true)
            cornerHandle(at: CGPoint(x: box.maxX, y: box.minY), isLeft: false, isTop: true)
            cornerHandle(at: CGPoint(x: box.minX, y: box.maxY), isLeft: true, isTop: false)
            cornerHandle(at: CGPoint(x: box.maxX, y: box.maxY), isLeft: false, isTop: false)
        }
    }

    private func cornerHandle(at point: CGPoint, isLeft: Bool, isTop: Bool) -> some View {
        Circle()
            .fill(Color.white)
            .frame(width: 22, height: 22)
            .shadow(color: .black.opacity(0.5), radius: 3)
            .position(point)
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { val in
                        if dragStartCrop == nil {
                            dragStartCrop = cropRect
                            onBeginDrag()
                        }
                        guard let base = dragStartCrop else { return }
                        let dx = Double(val.translation.width / max(imageRect.width, 1))
                        let dy = Double(val.translation.height / max(imageRect.height, 1))

                        var minX = base.x
                        var maxX = base.x + base.width
                        var minY = base.y
                        var maxY = base.y + base.height

                        if isLeft {
                            minX = min(max(0.0, base.x + dx), maxX - 0.12)
                        } else {
                            maxX = max(min(1.0, maxX + dx), minX + 0.12)
                        }

                        if isTop {
                            minY = min(max(0.0, base.y + dy), maxY - 0.12)
                        } else {
                            maxY = max(min(1.0, maxY + dy), minY + 0.12)
                        }

                        var newW = maxX - minX
                        var newH = maxY - minY

                        // Lock aspect ratio if a fixed ratio preset is active
                        if let targetAspect = aspectPreset.ratio(for: sourcePixelSize),
                           imageRect.width > 0, imageRect.height > 0 {
                            let imgAspect = Double(imageRect.width / imageRect.height)
                            let normRatio = Double(targetAspect) / max(imgAspect, 0.01) // desired (newW / newH)
                            let candidateH = newW / max(normRatio, 0.01)
                            if candidateH <= 1.0 && candidateH >= 0.12 {
                                newH = candidateH
                            } else {
                                newH = min(max(candidateH, 0.12), 1.0)
                                newW = min(1.0, newH * normRatio)
                            }
                            if isLeft {
                                minX = max(0.0, maxX - newW)
                            }
                            if isTop {
                                minY = max(0.0, maxY - newH)
                            }
                        }

                        cropRect = NormalizedCropRect(
                            x: minX,
                            y: minY,
                            width: newW,
                            height: newH
                        ).clamped()
                    }
                    .onEnded { _ in
                        dragStartCrop = nil
                        onEndDrag()
                    }
            )
    }
}
