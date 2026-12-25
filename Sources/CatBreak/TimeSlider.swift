import SwiftUI

/// Keep edits local while dragging. Committing only on release prevents a
/// passing value from becoming the next plan during a long drag.
struct TimeControl: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int
    var tint: Color = .blue
    @State private var preview: Int?
    @FocusState private var focused: Bool

    private var shown: Int { preview ?? value }
    private var span: Int { range.upperBound - range.lowerBound }

    func seconds(at fraction: CGFloat) -> Int {
        let steps = (min(1, max(0, fraction)) * CGFloat(span) / CGFloat(step)).rounded()
        return min(range.upperBound, range.lowerBound + Int(steps) * step)
    }

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 6) {
                Text(title).font(.system(size: 13, weight: .medium))
                Spacer()
                Text(L10n.duration(shown))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).frame(height: 24)
                    .background(tint.gradient, in: Capsule())
                    .accessibilityHidden(true)
                Stepper(title, value: $value, in: range, step: step)
                    .labelsHidden().accessibilityValue(L10n.duration(value))
            }
            // The thumb already indicates focus. Keep Tab and arrow keys without the system outline.
            if #available(macOS 14.0, *) {
                track.focusEffectDisabled()
            } else {
                track
            }
            HStack {
                Text(L10n.duration(range.lowerBound))
                Spacer()
                Text(L10n.duration(range.upperBound))
            }
            .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
    }

    private var track: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width - 18)
            let progress = CGFloat(shown - range.lowerBound) / CGFloat(span)
            let filled = progress * width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.15))
                    .frame(height: 8)
                    .overlay(alignment: .leading) {
                        Capsule().fill(LinearGradient(
                            colors: [tint.opacity(0.4), tint.opacity(0.65 + 0.35 * progress)],
                            startPoint: .leading, endPoint: .trailing
                        )).frame(width: 9 + filled)
                    }
                ForEach(1..<4, id: \.self) { mark in
                    Rectangle().fill(Color.primary.opacity(0.14)).frame(width: 1, height: 13)
                        .offset(x: 9 + width * CGFloat(mark) / 4)
                }
                Circle().fill(tint)
                    .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                    .frame(width: 18, height: 18)
                    .scaleEffect(focused ? 1.2 : 1)
                    .shadow(color: tint.opacity(0.32), radius: 3, y: 1)
                    .offset(x: filled)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { preview = seconds(at: ($0.location.x - 9) / width) }
                .onEnded {
                    value = seconds(at: ($0.location.x - 9) / width)
                    preview = nil
                })
        }
        .frame(height: 26)
        .focusable()
        .focused($focused)
        .onMoveCommand { direction in
            switch direction {
            case .left, .down: value = max(range.lowerBound, value - step)
            case .right, .up: value = min(range.upperBound, value + step)
            default: break
            }
        }
        .accessibilityRepresentation {
            Slider(value: Binding(get: { Double(shown) }, set: { value = Int($0) }),
                   in: Double(range.lowerBound)...Double(range.upperBound), step: Double(step)) {
                Text(title)
            }
            .accessibilityValue(L10n.duration(shown))
        }
    }
}
