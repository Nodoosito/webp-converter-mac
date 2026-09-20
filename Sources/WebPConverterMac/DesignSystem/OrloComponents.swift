import SwiftUI

// MARK: - Ambient background

/// Deep navy ground with two soft accent glows, matching the redesign.
struct OrloBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [OrloColors.bgTop, OrloColors.bgBottom], startPoint: .top, endPoint: .bottom)
            RadialGradient(gradient: Gradient(colors: [OrloColors.glow, .clear]), center: .top, startRadius: 0, endRadius: 620)
            RadialGradient(gradient: Gradient(colors: [OrloColors.glow.opacity(0.6), .clear]), center: .bottomTrailing, startRadius: 0, endRadius: 520)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Glow

extension View {
    /// Soft accent halo used on active/primary elements.
    func orloGlow(_ radius: CGFloat = 11, opacity: Double = 0.35) -> some View {
        shadow(color: OrloColors.accent.opacity(opacity), radius: radius)
    }
}

// MARK: - Custom slider (gradient fill + glowing knob)

struct OrloSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double? = nil

    private let knob: CGFloat = 16

    var body: some View {
        GeometryReader { geo in
            let w = max(geo.size.width, 1)
            let frac = CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
            let clamped = min(max(frac, 0), 1)

            ZStack(alignment: .leading) {
                Capsule().fill(OrloColors.surface3).frame(height: 6)
                Capsule().fill(OrloColors.accentGradient).frame(width: w * clamped, height: 6)
                Circle()
                    .fill(OrloColors.knob)
                    .frame(width: knob, height: knob)
                    .orloGlow(8, opacity: 0.55)
                    .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
                    .offset(x: max(0, min(w - knob, w * clamped - knob / 2)))
            }
            .frame(height: knob)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { g in
                    let p = min(max(0, g.location.x / w), 1)
                    var v = range.lowerBound + Double(p) * (range.upperBound - range.lowerBound)
                    if let step { v = (v / step).rounded() * step }
                    value = min(max(range.lowerBound, v), range.upperBound)
                }
            )
        }
        .frame(height: knob)
    }
}

// MARK: - Custom progress bar

struct OrloProgressBar: View {
    let value: Double

    var body: some View {
        GeometryReader { geo in
            let clamped = CGFloat(min(max(value, 0), 1))
            ZStack(alignment: .leading) {
                Capsule().fill(OrloColors.surface3)
                Capsule()
                    .fill(OrloColors.accentGradient)
                    .frame(width: geo.size.width * clamped)
                    .orloGlow(8, opacity: 0.4)
            }
        }
        .frame(height: 7)
    }
}

// MARK: - Styled dropdown (Menu with a pill label)

struct OrloDropdown<Value: Hashable>: View {
    let selection: Value
    let options: [(value: Value, title: String)]
    let onSelect: (Value) -> Void

    private var currentTitle: String {
        options.first(where: { $0.value == selection })?.title ?? ""
    }

    var body: some View {
        Menu {
            ForEach(options, id: \.value) { option in
                Button(option.title) { onSelect(option.value) }
            }
        } label: {
            HStack(spacing: 8) {
                Text(currentTitle)
                    .foregroundStyle(OrloColors.text)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(OrloColors.text3)
            }
            .font(.system(size: 13))
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(OrloColors.surface2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(OrloColors.line, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Button styles

struct OrloPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PrimaryLabel(configuration: configuration)
    }

    private struct PrimaryLabel: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(OrloColors.onAccent)
                .padding(.horizontal, 16)
                .frame(height: 34)
                .background(OrloColors.accentGradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.25), lineWidth: 1))
                .orloGlow(12, opacity: isEnabled ? 0.35 : 0)
                .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
                .saturation(isEnabled ? 1 : 0.3)
        }
    }
}

struct OrloGhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(OrloColors.text2)
            .padding(.horizontal, 16)
            .frame(height: 34)
            .background(OrloColors.surface2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(OrloColors.line, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
