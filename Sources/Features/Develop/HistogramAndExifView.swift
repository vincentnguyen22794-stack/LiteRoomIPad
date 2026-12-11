import SwiftUI

struct HistogramAndExifView: View {
    let photo: PhotoItem
    let histogram: HistogramData

    private let rawAmber = Color(red: 0.98, green: 0.75, blue: 0.18)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // RGB + Luminance Waveform Canvas
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.black.opacity(0.55))

                Canvas { context, size in
                    // 4 Tonal Zone Grid Lines (Blacks | Shadows | Midtones | Highlights | Whites)
                    for step in 1..<4 {
                        let x = size.width * CGFloat(step) / 4.0
                        var line = Path()
                        line.move(to: CGPoint(x: x, y: 0))
                        line.addLine(to: CGPoint(x: x, y: size.height))
                        context.stroke(line, with: .color(.white.opacity(0.08)), lineWidth: 1)
                    }

                    drawChannel(
                        bins: histogram.red,
                        in: size,
                        context: &context,
                        fill: Color.red.opacity(0.28),
                        stroke: Color.red.opacity(0.75)
                    )
                    drawChannel(
                        bins: histogram.green,
                        in: size,
                        context: &context,
                        fill: Color.green.opacity(0.26),
                        stroke: Color.green.opacity(0.75)
                    )
                    drawChannel(
                        bins: histogram.blue,
                        in: size,
                        context: &context,
                        fill: Color.blue.opacity(0.30),
                        stroke: Color.cyan.opacity(0.80)
                    )
                    drawChannel(
                        bins: histogram.luma,
                        in: size,
                        context: &context,
                        fill: Color.white.opacity(0.14),
                        stroke: Color.white.opacity(0.82)
                    )
                }
                .padding(.horizontal, 4)
                .padding(.top, 6)
                .padding(.bottom, 2)
            }
            .frame(height: 82)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )

            // EXIF & RAW Format Strip
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(photo.formatBadge)
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(photo.isRAW ? rawAmber : Color.white.opacity(0.16))
                        .foregroundColor(photo.isRAW ? .black : .white)
                        .cornerRadius(4)

                    Text(photo.exif.cameraModel.isEmpty ? photo.originalFilename : photo.exif.cameraModel)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.white.opacity(0.92))
                        .lineLimit(1)

                    Spacer()

                    if !photo.exif.resolutionLine.isEmpty {
                        Text(photo.exif.resolutionLine)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white.opacity(0.55))
                    }
                }

                let tech = photo.exif.compactTechnicalLine
                if !tech.isEmpty || !photo.exif.lensModel.isEmpty {
                    HStack {
                        if !tech.isEmpty {
                            Text(tech)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundColor(.white.opacity(0.72))
                        }
                        Spacer()
                        if !photo.exif.lensModel.isEmpty {
                            Text(photo.exif.lensModel)
                                .font(.system(size: 10))
                                .foregroundColor(.white.opacity(0.50))
                                .lineLimit(1)
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(Color(red: 0.11, green: 0.12, blue: 0.15))
        .cornerRadius(10)
    }

    private func drawChannel(
        bins: [Float],
        in size: CGSize,
        context: inout GraphicsContext,
        fill: Color,
        stroke: Color
    ) {
        guard bins.count > 1 else { return }
        let stepX = size.width / CGFloat(bins.count - 1)

        var fillPath = Path()
        fillPath.move(to: CGPoint(x: 0, y: size.height))
        for (i, val) in bins.enumerated() {
            let x = CGFloat(i) * stepX
            let y = size.height * (1.0 - CGFloat(min(max(val, 0), 1)) * 0.94)
            fillPath.addLine(to: CGPoint(x: x, y: y))
        }
        fillPath.addLine(to: CGPoint(x: size.width, y: size.height))
        fillPath.closeSubpath()
        context.fill(fillPath, with: .color(fill))

        var strokePath = Path()
        for (i, val) in bins.enumerated() {
            let x = CGFloat(i) * stepX
            let y = size.height * (1.0 - CGFloat(min(max(val, 0), 1)) * 0.94)
            if i == 0 {
                strokePath.move(to: CGPoint(x: x, y: y))
            } else {
                strokePath.addLine(to: CGPoint(x: x, y: y))
            }
        }
        context.stroke(strokePath, with: .color(stroke), lineWidth: 1.2)
    }
}
