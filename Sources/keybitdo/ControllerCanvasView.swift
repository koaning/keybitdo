import KeybitdoCore
import SwiftUI

// MARK: - 8BitDo Pro 2 Hardware Palette (G Classic Light / Black Edition Dark)

private struct Pro2Palette {
    let isDark: Bool

    var stageBackground: Color {
        isDark ? Color(white: 0.10) : Color(red: 0.945, green: 0.943, blue: 0.935)
    }

    // Light: 8BitDo Pro 2 G Classic warm gray; Dark: Pro 2 Black Edition matte graphite
    var shellTop: Color {
        isDark ? Color(red: 0.235, green: 0.24, blue: 0.255) : Color(red: 0.935, green: 0.93, blue: 0.91)
    }

    var shellMid: Color {
        isDark ? Color(red: 0.175, green: 0.18, blue: 0.192) : Color(red: 0.875, green: 0.87, blue: 0.848)
    }

    var shellBottom: Color {
        isDark ? Color(red: 0.125, green: 0.13, blue: 0.14) : Color(red: 0.805, green: 0.798, blue: 0.775)
    }

    var shellRimHighlight: Color {
        isDark ? Color.white.opacity(0.16) : Color.white.opacity(0.92)
    }

    var shellBorder: Color {
        isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.13)
    }

    var gripSeam: Color {
        isDark ? Color.black.opacity(0.32) : Color.black.opacity(0.08)
    }

    // Signature SNES / Pro 2 recessed circular face bezels
    var facePlateFill: Color {
        isDark ? Color(red: 0.135, green: 0.14, blue: 0.15) : Color(red: 0.795, green: 0.79, blue: 0.768)
    }

    var facePlateStroke: Color {
        isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.08)
    }

    // Twin diagonal SNES/Pro 2 pill grooves inside the right face bezel
    var pillGrooveFill: Color {
        isDark ? Color.white.opacity(0.045) : Color(red: 0.865, green: 0.86, blue: 0.84)
    }

    var pillGrooveStroke: Color {
        isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.07)
    }

    var wellFill: Color {
        isDark ? Color.black.opacity(0.45) : Color.black.opacity(0.12)
    }

    var wellCollarTop: Color {
        isDark ? Color.white.opacity(0.10) : Color.white.opacity(0.65)
    }

    var wellCollarBottom: Color {
        isDark ? Color.black.opacity(0.45) : Color.black.opacity(0.14)
    }

    // Shoulder & Trigger caps
    var shoulderTop: Color {
        isDark ? Color(red: 0.27, green: 0.275, blue: 0.29) : Color(red: 0.85, green: 0.845, blue: 0.825)
    }

    var shoulderBottom: Color {
        isDark ? Color(red: 0.17, green: 0.175, blue: 0.188) : Color(red: 0.75, green: 0.742, blue: 0.72)
    }

    var shoulderBorder: Color {
        isDark ? Color.white.opacity(0.13) : Color.black.opacity(0.15)
    }

    // Classic 8BitDo G Classic face buttons: warm crimson/burgundy on E/S, dark slate on N/W
    // Dark mode (Black Edition): satin dark obsidian-graphite across all 4
    func faceButtonGradient(isPrimaryPair: Bool) -> [Color] {
        if isDark {
            return isPrimaryPair
                ? [Color(red: 0.26, green: 0.265, blue: 0.285), Color(red: 0.145, green: 0.15, blue: 0.165)]
                : [Color(red: 0.23, green: 0.235, blue: 0.25), Color(red: 0.13, green: 0.135, blue: 0.15)]
        } else {
            return isPrimaryPair
                ? [Color(red: 0.65, green: 0.17, blue: 0.31), Color(red: 0.48, green: 0.10, blue: 0.22)]
                : [Color(red: 0.34, green: 0.33, blue: 0.37), Color(red: 0.22, green: 0.21, blue: 0.25)]
        }
    }

    var dpadTop: Color {
        isDark ? Color(red: 0.24, green: 0.245, blue: 0.26) : Color(red: 0.22, green: 0.22, blue: 0.235)
    }

    var dpadBottom: Color {
        isDark ? Color(red: 0.13, green: 0.135, blue: 0.148) : Color(red: 0.11, green: 0.11, blue: 0.125)
    }

    var rubberPillTop: Color {
        isDark ? Color(red: 0.28, green: 0.285, blue: 0.30) : Color(red: 0.34, green: 0.34, blue: 0.355)
    }

    var rubberPillBottom: Color {
        isDark ? Color(red: 0.17, green: 0.175, blue: 0.19) : Color(red: 0.22, green: 0.22, blue: 0.235)
    }

    var stickOuterTop: Color {
        isDark ? Color(red: 0.26, green: 0.265, blue: 0.28) : Color(red: 0.27, green: 0.27, blue: 0.285)
    }

    var stickOuterBottom: Color {
        isDark ? Color(red: 0.13, green: 0.135, blue: 0.148) : Color(red: 0.14, green: 0.14, blue: 0.155)
    }

    var stickDishTop: Color {
        isDark ? Color(red: 0.16, green: 0.165, blue: 0.178) : Color(red: 0.17, green: 0.17, blue: 0.185)
    }

    var stickDishBottom: Color {
        isDark ? Color(red: 0.22, green: 0.225, blue: 0.24) : Color(red: 0.24, green: 0.24, blue: 0.255)
    }

    var keycapFill: Color {
        isDark ? Color(white: 0.165) : Color.white
    }

    var keycapBorder: Color {
        isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.12)
    }

    var keycapShadow: Color {
        isDark ? Color.black.opacity(0.50) : Color.black.opacity(0.09)
    }

    var leaderLine: Color {
        isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.16)
    }

    var engravedText: Color {
        isDark ? Color.white.opacity(0.24) : Color.black.opacity(0.30)
    }

    var mutedLabel: Color {
        isDark ? Color.white.opacity(0.42) : Color.black.opacity(0.42)
    }
}

// MARK: - Authentic 8BitDo Pro 2 Silhouette

/// Front-view silhouette modeled after the 8BitDo Pro 2 (153.6 x 100.6 mm, ~1.53:1):
/// straight SNES-inspired top bridge, crisp semi-circular left/right wings,
/// elongated angled ergonomic grips, and a sculpted lower bridge cradling twin analog sticks.
struct ControllerShellShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        func p(_ nx: CGFloat, _ ny: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + nx * w, y: rect.minY + ny * h)
        }

        var path = Path()
        // Straight flat SNES-style top bridge across the center
        path.move(to: p(0.31, 0.035))
        path.addLine(to: p(0.69, 0.035))

        // Right upper circular wing (SNES dome contour)
        path.addCurve(to: p(0.915, 0.23), control1: p(0.80, 0.035), control2: p(0.885, 0.105))
        // Right outer grip sweeping gracefully outward and down
        path.addCurve(to: p(0.985, 0.67), control1: p(0.945, 0.36), control2: p(0.995, 0.52))
        // Tapered rounded ergonomic grip tip (right)
        path.addCurve(to: p(0.865, 0.985), control1: p(0.975, 0.84), control2: p(0.935, 0.985))
        path.addCurve(to: p(0.765, 0.88), control1: p(0.815, 0.985), control2: p(0.785, 0.945))
        // Inner right grip rising steeply to the lower analog stick arch
        path.addCurve(to: p(0.695, 0.725), control1: p(0.74, 0.80), control2: p(0.725, 0.735))

        // Lower central bridge (flat-bottomed cradle beneath the twin sticks & player LEDs)
        path.addCurve(to: p(0.50, 0.735), control1: p(0.64, 0.72), control2: p(0.57, 0.735))
        path.addCurve(to: p(0.305, 0.725), control1: p(0.43, 0.735), control2: p(0.36, 0.72))

        // Mirror: inner left grip sweeping down to rounded ergonomic tip (left)
        path.addCurve(to: p(0.235, 0.88), control1: p(0.275, 0.735), control2: p(0.26, 0.80))
        path.addCurve(to: p(0.135, 0.985), control1: p(0.215, 0.945), control2: p(0.185, 0.985))
        path.addCurve(to: p(0.015, 0.67), control1: p(0.065, 0.985), control2: p(0.025, 0.84))
        // Left outer grip up to left SNES circular wing
        path.addCurve(to: p(0.085, 0.23), control1: p(0.005, 0.52), control2: p(0.055, 0.36))
        path.addCurve(to: p(0.31, 0.035), control1: p(0.115, 0.105), control2: p(0.20, 0.035))
        path.closeSubpath()
        return path
    }
}

/// Subtle molded contour seam hugging each grip handle, matching the Pro 2's ergonomic side paneling.
private struct GripContourLines: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        func p(_ nx: CGFloat, _ ny: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + nx * w, y: rect.minY + ny * h)
        }
        var path = Path()
        // Left grip subtle inner highlight contour
        path.move(to: p(0.085, 0.56))
        path.addCurve(to: p(0.165, 0.91), control1: p(0.065, 0.72), control2: p(0.105, 0.86))
        // Right grip subtle inner highlight contour
        path.move(to: p(0.915, 0.56))
        path.addCurve(to: p(0.835, 0.91), control1: p(0.935, 0.72), control2: p(0.895, 0.86))
        return path
    }
}

/// Smooth shoulder bumper arch whose lower skirt tucks cleanly behind `shellBody`,
/// so the controller's own curved upper contour naturally masks its bottom edge.
private struct Pro2BumperShape: Shape {
    let isLeft: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        if isLeft {
            path.move(to: CGPoint(x: 4, y: h))
            path.addCurve(
                to: CGPoint(x: w * 0.44, y: 2),
                control1: CGPoint(x: 2, y: h * 0.34),
                control2: CGPoint(x: w * 0.18, y: 4)
            )
            path.addCurve(
                to: CGPoint(x: w - 4, y: h * 0.44),
                control1: CGPoint(x: w * 0.78, y: 0),
                control2: CGPoint(x: w - 2, y: h * 0.12)
            )
            path.addLine(to: CGPoint(x: w - 4, y: h))
            path.closeSubpath()
        } else {
            path.move(to: CGPoint(x: w - 4, y: h))
            path.addCurve(
                to: CGPoint(x: w * 0.56, y: 2),
                control1: CGPoint(x: w - 2, y: h * 0.34),
                control2: CGPoint(x: w * 0.82, y: 4)
            )
            path.addCurve(
                to: CGPoint(x: 4, y: h * 0.44),
                control1: CGPoint(x: w * 0.22, y: 0),
                control2: CGPoint(x: 2, y: h * 0.12)
            )
            path.addLine(to: CGPoint(x: 4, y: h))
            path.closeSubpath()
        }
        return path
    }
}

/// Classic molded SNES / 8BitDo Pro 2 cross D-pad shape.
private struct DPadCrossShape: Shape {
    let armRatio: CGFloat = 0.34

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let armW = w * armRatio
        let armH = h * armRatio
        let x1 = (w - armW) / 2
        let x2 = x1 + armW
        let y1 = (h - armH) / 2
        let y2 = y1 + armH
        let r: CGFloat = 4.5

        var path = Path()
        path.move(to: CGPoint(x: x1, y: y1))
        path.addLine(to: CGPoint(x: x1, y: r))
        path.addQuadCurve(to: CGPoint(x: x1 + r, y: 0), control: CGPoint(x: x1, y: 0))
        path.addLine(to: CGPoint(x: x2 - r, y: 0))
        path.addQuadCurve(to: CGPoint(x: x2, y: r), control: CGPoint(x: x2, y: 0))
        path.addLine(to: CGPoint(x: x2, y: y1))

        path.addLine(to: CGPoint(x: w - r, y: y1))
        path.addQuadCurve(to: CGPoint(x: w, y: y1 + r), control: CGPoint(x: w, y: y1))
        path.addLine(to: CGPoint(x: w, y: y2 - r))
        path.addQuadCurve(to: CGPoint(x: w - r, y: y2), control: CGPoint(x: w, y: y2))
        path.addLine(to: CGPoint(x: x2, y: y2))

        path.addLine(to: CGPoint(x: x2, y: h - r))
        path.addQuadCurve(to: CGPoint(x: x2 - r, y: h), control: CGPoint(x: x2, y: h))
        path.addLine(to: CGPoint(x: x1 + r, y: h))
        path.addQuadCurve(to: CGPoint(x: x1, y: h - r), control: CGPoint(x: x1, y: h))
        path.addLine(to: CGPoint(x: x1, y: y2))

        path.addLine(to: CGPoint(x: r, y: y2))
        path.addQuadCurve(to: CGPoint(x: 0, y: y2 - r), control: CGPoint(x: 0, y: y2))
        path.addLine(to: CGPoint(x: 0, y: y1 + r))
        path.addQuadCurve(to: CGPoint(x: r, y: y1), control: CGPoint(x: 0, y: y1))
        path.closeSubpath()
        return path
    }
}

// MARK: - Main Interactive 8BitDo Pro 2 Canvas

struct ControllerCanvasView: View {
    @ObservedObject var model: KeymapViewModel
    @Environment(\.colorScheme) private var colorScheme

    private var palette: Pro2Palette {
        Pro2Palette(isDark: colorScheme == .dark)
    }

    private let canvasWidth: CGFloat = 536
    private let canvasHeight: CGFloat = 376
    private let cx: CGFloat = 268

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 6)

            ZStack {
                // Subtle dashed leader lines connecting exterior keycaps to controls
                leaderLinesLayer
                    .allowsHitTesting(false)

                // L2 / R2 Triggers rising smoothly behind the bumpers
                triggerButton("lt", label: "L2", pressure: model.leftTriggerValue, isLeft: true)
                    .position(x: cx - 104, y: 31)
                triggerButton("rt", label: "R2", pressure: model.rightTriggerValue, isLeft: false)
                    .position(x: cx + 104, y: 31)

                // L1 / R1 Sculpted shoulder bumpers tucked seamlessly behind the shell's upper wing arc
                bumperButton("lb", label: "L1", isLeft: true)
                    .position(x: cx - 104, y: 80)
                bumperButton("rb", label: "R1", isLeft: false)
                    .position(x: cx + 104, y: 80)

                // 8BitDo Pro 2 Sculpted Shell Body (404 x 264 -> authentic 1.53:1 ratio!)
                shellBody
                    .frame(width: 404, height: 264)
                    .position(x: cx, y: 202)

                // Left circular wing: Authentic 8BitDo / SNES Cross D-Pad
                dpadCluster
                    .position(x: cx - 116, y: 146)

                // Right circular wing: Twin-pill bezel + 4 domed face buttons
                faceDiamondCluster
                    .position(x: cx + 116, y: 146)

                // Center bridge: 8BitDo engraving, angled Select/Start, Star/Profile/Home, 4 Player LEDs
                centerBridgeCluster
                    .position(x: cx, y: 171)

                // Twin symmetrical PlayStation-style Analog Sticks
                analogStickCluster(
                    clickID: "ls",
                    upID: "axis_y_neg",
                    downID: "axis_y_pos",
                    leftID: "axis_x_neg",
                    rightID: "axis_x_pos",
                    offset: model.leftStick
                )
                .position(x: cx - 58, y: 212)

                analogStickCluster(
                    clickID: "rs",
                    upID: "axis_ry_neg",
                    downID: "axis_ry_pos",
                    leftID: "axis_rx_neg",
                    rightID: "axis_rx_pos",
                    offset: model.rightStick
                )
                .position(x: cx + 58, y: 212)

                // Clean exterior keycap callouts
                mappedCalloutsLayer
            }
            .frame(width: canvasWidth, height: canvasHeight)

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                Circle()
                    .fill(model.isActive ? Color.green : Color.accentColor.opacity(0.75))
                    .frame(width: 6, height: 6)
                Text(model.isActive
                     ? "Active — gamepad inputs send shortcuts to the frontmost app"
                     : "Click any control or press it on your pad to map a shortcut")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.stageBackground)
    }

    // MARK: - 8BitDo Pro 2 Shell Body

    private var shellBody: some View {
        let shape = ControllerShellShape()
        return ZStack {
            // Main molded shell with realistic overhead studio lighting
            shape
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: palette.shellTop, location: 0.0),
                            .init(color: palette.shellMid, location: 0.50),
                            .init(color: palette.shellBottom, location: 1.0),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(
                    color: colorScheme == .dark ? .black.opacity(0.55) : .black.opacity(0.11),
                    radius: colorScheme == .dark ? 18 : 20,
                    x: 0,
                    y: colorScheme == .dark ? 12 : 13
                )
                .shadow(
                    color: colorScheme == .dark ? .clear : .black.opacity(0.07),
                    radius: 3.5,
                    x: 0,
                    y: 2
                )

            // Subtle radial volume shading on left & right circular wings + grips
            shape
                .fill(
                    RadialGradient(
                        colors: [
                            Color.white.opacity(colorScheme == .dark ? 0.04 : 0.24),
                            .clear,
                        ],
                        center: .init(x: 0.5, y: 0.12),
                        startRadius: 10,
                        endRadius: 210
                    )
                )

            // Subtle ergonomic grip contour lines
            GripContourLines()
                .stroke(palette.gripSeam, style: StrokeStyle(lineWidth: 1.2, lineCap: .round))

            // Specular inner rim highlight along top edge
            shape
                .stroke(
                    LinearGradient(
                        colors: [
                            palette.shellRimHighlight,
                            palette.shellRimHighlight.opacity(0.20),
                            .clear,
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1.3
                )
                .padding(1)

            // Crisp outer contour border
            shape
                .stroke(palette.shellBorder, lineWidth: 1)

            // Left circular D-pad molding ring
            Circle()
                .fill(palette.facePlateFill.opacity(colorScheme == .dark ? 0.45 : 0.35))
                .frame(width: 92, height: 92)
                .overlay(
                    Circle()
                        .strokeBorder(palette.facePlateStroke, lineWidth: 1)
                )
                .offset(x: -116, y: -56)

            // Right iconic SNES / 8BitDo Pro 2 recessed circular face plate with twin diagonal pill grooves
            ZStack {
                Circle()
                    .fill(palette.facePlateFill)
                    .frame(width: 96, height: 96)
                    .overlay(
                        Circle()
                            .strokeBorder(palette.facePlateStroke, lineWidth: 1)
                    )

                // Signature twin diagonal recessed pill grooves linking (W-N) and (S-E)
                VStack(spacing: 11) {
                    Capsule()
                        .fill(palette.pillGrooveFill)
                        .frame(width: 66, height: 29)
                        .overlay(Capsule().strokeBorder(palette.pillGrooveStroke, lineWidth: 0.8))
                    Capsule()
                        .fill(palette.pillGrooveFill)
                        .frame(width: 66, height: 29)
                        .overlay(Capsule().strokeBorder(palette.pillGrooveStroke, lineWidth: 0.8))
                }
                .rotationEffect(.degrees(-45))
            }
            .offset(x: 116, y: -56)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Triggers & Bumpers

    private func triggerButton(_ id: String, label: String, pressure: Double, isLeft: Bool) -> some View {
        let isSelected = model.selectedControl == id
        let isPressed = model.pressedControls.contains(id)
        let mapped = model.mappings[id]
        let activePressure = max(pressure, isPressed ? 1.0 : 0.0)
        let travel = CGFloat(activePressure) * 3.5

        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)

        return Button {
            model.selectedControl = id
        } label: {
            ZStack {
                shape
                    .fill(
                        LinearGradient(
                            colors: [palette.shoulderTop, palette.shoulderBottom],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                // Subtle live analog pressure fill from bottom up
                if activePressure > 0.02 {
                    GeometryReader { geo in
                        let fillH = geo.size.height * CGFloat(min(1, activePressure))
                        Rectangle()
                            .fill(Color.accentColor.opacity(isPressed ? 0.92 : 0.45))
                            .frame(height: fillH)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                    .clipShape(shape)
                }

                HStack(spacing: 6) {
                    Text(label)
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(isPressed ? .white : (mapped != nil ? .primary : .secondary))
                    if let mapped {
                        inlineKeycap(mapped, inverted: isPressed)
                    }
                }
            }
            .frame(width: 98, height: 34)
            .overlay(
                shape.strokeBorder(
                    isSelected ? Color.accentColor : (mapped != nil ? Color.accentColor.opacity(0.45) : palette.shoulderBorder),
                    lineWidth: isSelected ? 2 : 1
                )
            )
            .shadow(
                color: colorScheme == .dark ? .clear : .black.opacity(isPressed ? 0.04 : 0.09),
                radius: isPressed ? 1 : 3,
                x: 0,
                y: isPressed ? 0.5 : 1.5
            )
            .offset(y: travel)
            .scaleEffect(isPressed ? 0.97 : 1.0)
            .animation(.easeOut(duration: 0.10), value: isPressed)
            .animation(.easeOut(duration: 0.05), value: pressure)
        }
        .buttonStyle(.plain)
        .help(tooltip(for: id))
    }

    private func bumperButton(_ id: String, label: String, isLeft: Bool) -> some View {
        let isSelected = model.selectedControl == id
        let isPressed = model.pressedControls.contains(id)
        let mapped = model.mappings[id]
        let shape = Pro2BumperShape(isLeft: isLeft)

        return Button {
            model.selectedControl = id
        } label: {
            HStack(spacing: 5) {
                Text(label)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(isPressed ? .white : (mapped != nil ? .primary : .secondary))
                if let mapped {
                    inlineKeycap(mapped, inverted: isPressed)
                }
            }
            .offset(y: -11)
            .frame(width: 98, height: 48)
            .background(
                shape.fill(
                    isPressed
                        ? AnyShapeStyle(Color.accentColor)
                        : AnyShapeStyle(
                            LinearGradient(
                                colors: [palette.shoulderTop, palette.shoulderBottom],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                )
            )
            .overlay(
                shape.stroke(
                    isSelected ? Color.accentColor : (mapped != nil ? Color.accentColor.opacity(0.45) : palette.shoulderBorder),
                    lineWidth: isSelected ? 2 : 1
                )
            )
            .offset(y: isPressed ? 2.0 : 0)
            .scaleEffect(isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.10), value: isPressed)
        }
        .buttonStyle(.plain)
        .help(tooltip(for: id))
    }

    // MARK: - Authentic Molded 8BitDo Cross D-Pad

    private var dpadCluster: some View {
        let upPressed = model.pressedControls.contains("hat_up")
        let downPressed = model.pressedControls.contains("hat_down")
        let leftPressed = model.pressedControls.contains("hat_left")
        let rightPressed = model.pressedControls.contains("hat_right")

        let cross = DPadCrossShape()

        return ZStack {
            // Subtle dark recessed cross shadow well
            cross
                .fill(Color.black.opacity(colorScheme == .dark ? 0.55 : 0.18))
                .frame(width: 78, height: 78)
                .allowsHitTesting(false)

            // Unified matte-black molded D-pad body
            cross
                .fill(
                    LinearGradient(
                        colors: [palette.dpadTop, palette.dpadBottom],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 73, height: 73)
                .overlay(
                    cross.stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.18), Color.white.opacity(0.03)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                )
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.5 : 0.28), radius: 3.5, x: 0, y: 2.5)
                .allowsHitTesting(false)

            // Concave central pivot bowl
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.black.opacity(0.45), Color.white.opacity(0.04)],
                        center: .init(x: 0.5, y: 0.65),
                        startRadius: 1,
                        endRadius: 9
                    )
                )
                .frame(width: 17, height: 17)
                .allowsHitTesting(false)

            // Four interactive arms with clean directional arrows
            dpadArm("hat_up", symbol: "arrow.up", pressed: upPressed, width: 23, height: 24)
                .offset(y: -24)
            dpadArm("hat_down", symbol: "arrow.down", pressed: downPressed, width: 23, height: 24)
                .offset(y: 24)
            dpadArm("hat_left", symbol: "arrow.left", pressed: leftPressed, width: 24, height: 23)
                .offset(x: -24)
            dpadArm("hat_right", symbol: "arrow.right", pressed: rightPressed, width: 24, height: 23)
                .offset(x: 24)
        }
        .frame(width: 82, height: 82)
    }

    private func dpadArm(_ id: String, symbol: String, pressed: Bool, width: CGFloat, height: CGFloat) -> some View {
        let isSelected = model.selectedControl == id
        let isMapped = model.mappings[id] != nil
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)

        return Button {
            model.selectedControl = id
        } label: {
            ZStack {
                shape
                    .fill(pressed ? Color.accentColor : Color.clear)
                    .overlay(
                        shape.strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.8)
                    )

                Image(systemName: symbol)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(
                        pressed
                            ? .white
                            : (isMapped ? Color.accentColor.opacity(0.95) : Color.white.opacity(0.45))
                    )
            }
            .frame(width: width, height: height)
            .contentShape(Rectangle())
            .scaleEffect(pressed ? 0.94 : 1.0)
            .animation(.easeOut(duration: 0.10), value: pressed)
        }
        .buttonStyle(.plain)
        .help(tooltip(for: id))
    }

    // MARK: - Domed 8BitDo Face Buttons

    private var faceDiamondCluster: some View {
        ZStack {
            faceButton("north", label: "N", isPrimaryPair: false)
                .offset(y: -27)
            faceButton("south", label: "S", isPrimaryPair: true)
                .offset(y: 27)
            faceButton("west", label: "W", isPrimaryPair: false)
                .offset(x: -27)
            faceButton("east", label: "E", isPrimaryPair: true)
                .offset(x: 27)
        }
        .frame(width: 92, height: 92)
    }

    private func faceButton(_ id: String, label: String, isPrimaryPair: Bool) -> some View {
        let isSelected = model.selectedControl == id
        let isPressed = model.pressedControls.contains(id)
        let isMapped = model.mappings[id] != nil

        return Button {
            model.selectedControl = id
        } label: {
            ZStack {
                // Domed satin button body
                Circle()
                    .fill(
                        isPressed
                            ? AnyShapeStyle(Color.accentColor)
                            : AnyShapeStyle(
                                LinearGradient(
                                    colors: palette.faceButtonGradient(isPrimaryPair: isPrimaryPair),
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
                    // Specular top dome reflection (makes buttons read as real 3D domes)
                    .overlay(
                        Ellipse()
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(isPressed ? 0.35 : 0.26), .clear],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 17, height: 9)
                            .offset(y: -6)
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isSelected
                                    ? Color.accentColor
                                    : (isMapped ? Color.accentColor.opacity(0.65) : Color.black.opacity(0.28)),
                                lineWidth: isSelected ? 2.2 : (isMapped ? 1.4 : 0.9)
                            )
                    )
                    .shadow(
                        color: .black.opacity(colorScheme == .dark ? (isPressed ? 0.15 : 0.55) : (isPressed ? 0.08 : 0.26)),
                        radius: isPressed ? 1 : 3,
                        x: 0,
                        y: isPressed ? 0.5 : 2
                    )

                Text(label)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(isPressed ? .white : Color.white.opacity(isMapped ? 0.96 : 0.72))
            }
            .frame(width: 26, height: 26)
            .scaleEffect(isPressed ? 0.93 : 1.0)
            .animation(.easeOut(duration: 0.10), value: isPressed)
        }
        .buttonStyle(.plain)
        .help(tooltip(for: id))
    }

    // MARK: - Center Bridge (8BitDo Pro 2 authentic layout)

    private var centerBridgeCluster: some View {
        VStack(spacing: 0) {
            // Subtle molded 8BitDo micro-engraving on the upper bridge
            Text("8BitDo")
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .tracking(1.1)
                .foregroundStyle(palette.engravedText)
                .padding(.bottom, 12)
                .allowsHitTesting(false)

            // Straight horizontal Select & Start rubber pills
            HStack(spacing: 16) {
                centerPillButton("select", caption: "SELECT")
                centerPillButton("start", caption: "START")
            }
            .padding(.bottom, 12)

            // Star (Share) | tiny Profile LED pip | Home (Heart) row
            HStack(spacing: 14) {
                centerMicroButton("share", symbol: "star.fill")

                // Authentic Pro 2 center Profile LED pinhole (decorative)
                Circle()
                    .fill(palette.wellFill)
                    .frame(width: 4, height: 4)
                    .allowsHitTesting(false)

                centerMicroButton("home", symbol: "house.fill")
            }
            .padding(.bottom, 68)

            // 4 crisp rectangular Player LED slits along the bottom edge of the bridge
            HStack(spacing: 5) {
                ForEach(0..<4, id: \.self) { index in
                    let lit = index == 0 && !model.connectedDevices.isEmpty
                    RoundedRectangle(cornerRadius: 1)
                        .fill(lit ? Color.green : palette.wellFill)
                        .frame(width: 8, height: 2.8)
                        .shadow(color: lit ? Color.green.opacity(0.85) : .clear, radius: 3.5)
                }
            }
            .allowsHitTesting(false)
        }
    }

    private func centerPillButton(_ id: String, caption: String) -> some View {
        let isSelected = model.selectedControl == id
        let isPressed = model.pressedControls.contains(id)
        let isMapped = model.mappings[id] != nil

        return Button {
            model.selectedControl = id
        } label: {
            VStack(spacing: 5) {
                Capsule()
                    .fill(
                        isPressed
                            ? AnyShapeStyle(Color.accentColor)
                            : AnyShapeStyle(
                                LinearGradient(
                                    colors: [palette.rubberPillTop, palette.rubberPillBottom],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
                    .frame(width: 24, height: 9)
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                isSelected
                                    ? Color.accentColor
                                    : (isMapped ? Color.accentColor.opacity(0.75) : Color.black.opacity(0.25)),
                                lineWidth: isSelected ? 1.8 : 0.9
                            )
                    )
                    .shadow(color: .black.opacity(isPressed ? 0.08 : 0.25), radius: isPressed ? 0.5 : 2, x: 0, y: 1)

                Text(caption)
                    .font(.system(size: 6.5, weight: .bold, design: .rounded))
                    .tracking(0.6)
                    .foregroundStyle(isSelected || isMapped ? Color.accentColor : palette.engravedText)
            }
            .frame(width: 34, height: 28)
            .scaleEffect(isPressed ? 0.95 : 1.0)
            .animation(.easeOut(duration: 0.10), value: isPressed)
        }
        .buttonStyle(.plain)
        .help(tooltip(for: id))
    }

    private func centerMicroButton(_ id: String, symbol: String) -> some View {
        let isSelected = model.selectedControl == id
        let isPressed = model.pressedControls.contains(id)
        let isMapped = model.mappings[id] != nil

        return Button {
            model.selectedControl = id
        } label: {
            ZStack {
                Circle()
                    .fill(
                        isPressed
                            ? AnyShapeStyle(Color.accentColor)
                            : AnyShapeStyle(
                                LinearGradient(
                                    colors: [palette.rubberPillTop, palette.rubberPillBottom],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isSelected
                                    ? Color.accentColor
                                    : (isMapped ? Color.accentColor.opacity(0.75) : Color.black.opacity(0.25)),
                                lineWidth: isSelected ? 1.8 : 0.9
                            )
                    )
                    .shadow(color: .black.opacity(isPressed ? 0.05 : 0.22), radius: 2, x: 0, y: 1)

                Image(systemName: symbol)
                    .font(.system(size: 7.5, weight: .semibold))
                    .foregroundStyle(isPressed ? .white : (isMapped ? Color.accentColor : Color.white.opacity(0.65)))
            }
            .frame(width: 19, height: 19)
            .scaleEffect(isPressed ? 0.94 : 1.0)
            .animation(.easeOut(duration: 0.10), value: isPressed)
        }
        .buttonStyle(.plain)
        .help(tooltip(for: id))
    }

    // MARK: - Twin Symmetrical PlayStation-Style Analog Sticks

    private func analogStickCluster(
        clickID: String,
        upID: String,
        downID: String,
        leftID: String,
        rightID: String,
        offset: CGPoint
    ) -> some View {
        let isClickSelected = model.selectedControl == clickID
        let isClickPressed = model.pressedControls.contains(clickID)
        let isClickMapped = model.mappings[clickID] != nil

        let maxTravel: CGFloat = 9.5
        let clampedX = max(-1, min(1, offset.x)) * maxTravel
        let clampedY = max(-1, min(1, offset.y)) * maxTravel

        return ZStack {
            // Raised sculpted bezel collar around the analog stick gate
            Circle()
                .fill(
                    LinearGradient(
                        colors: [palette.wellCollarTop, palette.wellCollarBottom],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 66, height: 66)
                .allowsHitTesting(false)

            // Recessed dark circular stick gate
            Circle()
                .fill(palette.wellFill)
                .frame(width: 58, height: 58)
                .allowsHitTesting(false)

            // Four subtle directional click pips around the collar
            stickDirPip(upID, symbol: "chevron.up")
                .offset(y: -38)
            stickDirPip(downID, symbol: "chevron.down")
                .offset(y: 38)
            stickDirPip(leftID, symbol: "chevron.left")
                .offset(x: -38)
            stickDirPip(rightID, symbol: "chevron.right")
                .offset(x: 38)

            // Tactile rubberized thumbstick cap (outer grip bevel + concave center dish)
            Button {
                model.selectedControl = clickID
            } label: {
                ZStack {
                    // Outer rubberized rim
                    Circle()
                        .fill(
                            isClickPressed
                                ? AnyShapeStyle(Color.accentColor)
                                : AnyShapeStyle(
                                    LinearGradient(
                                        colors: [palette.stickOuterTop, palette.stickOuterBottom],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                        )
                        .frame(width: 42, height: 42)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    isClickSelected
                                        ? Color.accentColor
                                        : (isClickMapped ? Color.accentColor.opacity(0.75) : Color.black.opacity(0.32)),
                                    lineWidth: isClickSelected ? 2.2 : 1
                                )
                        )
                        .shadow(color: .black.opacity(isClickPressed ? 0.25 : 0.45), radius: isClickPressed ? 2 : 5, x: 0, y: isClickPressed ? 1 : 3.5)

                    // Inner concave thumb dish
                    if !isClickPressed {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [palette.stickDishTop, palette.stickDishBottom],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 28, height: 28)
                            .overlay(
                                Circle()
                                    .strokeBorder(Color.white.opacity(0.09), lineWidth: 0.75)
                            )
                    }

                    Text(clickID == "ls" ? "L3" : "R3")
                        .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(isClickPressed ? .white : (isClickMapped ? Color.accentColor : Color.white.opacity(0.45)))
                }
                .offset(x: clampedX, y: clampedY)
                .scaleEffect(isClickPressed ? 0.94 : 1.0)
                .animation(.easeOut(duration: 0.08), value: isClickPressed)
            }
            .buttonStyle(.plain)
            .help(tooltip(for: clickID))
        }
        .frame(width: 90, height: 90)
    }

    private func stickDirPip(_ id: String, symbol: String) -> some View {
        let isSelected = model.selectedControl == id
        let isPressed = model.pressedControls.contains(id)
        let isMapped = model.mappings[id] != nil

        return Button {
            model.selectedControl = id
        } label: {
            ZStack {
                Circle()
                    .fill(
                        isPressed
                            ? Color.accentColor
                            : (isMapped ? Color.accentColor.opacity(colorScheme == .dark ? 0.24 : 0.14) : Color.clear)
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isSelected
                                    ? Color.accentColor
                                    : (isMapped ? Color.accentColor.opacity(0.6) : Color.clear),
                                lineWidth: isSelected ? 1.5 : 1
                            )
                    )

                Image(systemName: symbol)
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(
                        isPressed
                            ? .white
                            : (isSelected || isMapped ? Color.accentColor : palette.mutedLabel)
                    )
            }
            .frame(width: 15, height: 15)
            .contentShape(Circle().inset(by: -4))
        }
        .buttonStyle(.plain)
        .help(tooltip(for: id))
    }

    // MARK: - Exterior Keycap Callouts + Hairline Leaders

    private struct CalloutSpec {
        let id: String
        let badge: CGPoint
        let anchor: CGPoint
    }

    private var calloutSpecs: [CalloutSpec] {
        [
            // D-pad (left exterior)
            CalloutSpec(id: "hat_up", badge: CGPoint(x: 42, y: 100), anchor: CGPoint(x: cx - 116, y: 122)),
            CalloutSpec(id: "hat_left", badge: CGPoint(x: 34, y: 146), anchor: CGPoint(x: cx - 140, y: 146)),
            CalloutSpec(id: "hat_down", badge: CGPoint(x: 42, y: 192), anchor: CGPoint(x: cx - 116, y: 170)),
            CalloutSpec(id: "hat_right", badge: CGPoint(x: cx - 32, y: 24), anchor: CGPoint(x: cx - 92, y: 146)),

            // Center bridge (top & bottom exterior)
            CalloutSpec(id: "select", badge: CGPoint(x: cx - 20, y: 56), anchor: CGPoint(x: cx - 20, y: 132)),
            CalloutSpec(id: "start", badge: CGPoint(x: cx + 20, y: 56), anchor: CGPoint(x: cx + 20, y: 132)),
            CalloutSpec(id: "share", badge: CGPoint(x: cx - 22, y: 300), anchor: CGPoint(x: cx - 22, y: 178)),
            CalloutSpec(id: "home", badge: CGPoint(x: cx + 22, y: 300), anchor: CGPoint(x: cx + 22, y: 178)),

            // Face diamond (right exterior)
            CalloutSpec(id: "north", badge: CGPoint(x: 494, y: 100), anchor: CGPoint(x: cx + 116, y: 119)),
            CalloutSpec(id: "east", badge: CGPoint(x: 502, y: 146), anchor: CGPoint(x: cx + 143, y: 146)),
            CalloutSpec(id: "south", badge: CGPoint(x: 494, y: 192), anchor: CGPoint(x: cx + 116, y: 173)),
            CalloutSpec(id: "west", badge: CGPoint(x: cx + 32, y: 24), anchor: CGPoint(x: cx + 89, y: 146)),

            // Left stick (cleanly below the shell arch)
            CalloutSpec(id: "axis_x_neg", badge: CGPoint(x: cx - 92, y: 348), anchor: CGPoint(x: cx - 96, y: 212)),
            CalloutSpec(id: "axis_x_pos", badge: CGPoint(x: cx - 26, y: 348), anchor: CGPoint(x: cx - 20, y: 212)),
            CalloutSpec(id: "axis_y_neg", badge: CGPoint(x: cx - 58, y: 322), anchor: CGPoint(x: cx - 58, y: 174)),
            CalloutSpec(id: "axis_y_pos", badge: CGPoint(x: cx - 58, y: 368), anchor: CGPoint(x: cx - 58, y: 250)),
            CalloutSpec(id: "ls", badge: CGPoint(x: cx - 142, y: 348), anchor: CGPoint(x: cx - 58, y: 212)),

            // Right stick (mirrored cleanly below the shell arch)
            CalloutSpec(id: "axis_rx_neg", badge: CGPoint(x: cx + 26, y: 348), anchor: CGPoint(x: cx + 20, y: 212)),
            CalloutSpec(id: "axis_rx_pos", badge: CGPoint(x: cx + 92, y: 348), anchor: CGPoint(x: cx + 96, y: 212)),
            CalloutSpec(id: "axis_ry_neg", badge: CGPoint(x: cx + 58, y: 322), anchor: CGPoint(x: cx + 58, y: 174)),
            CalloutSpec(id: "axis_ry_pos", badge: CGPoint(x: cx + 58, y: 368), anchor: CGPoint(x: cx + 58, y: 250)),
            CalloutSpec(id: "rs", badge: CGPoint(x: cx + 142, y: 348), anchor: CGPoint(x: cx + 58, y: 212)),
        ]
    }

    private var leaderLinesLayer: some View {
        Canvas { context, _ in
            for spec in calloutSpecs where model.mappings[spec.id] != nil {
                let isHighlighted = model.selectedControl == spec.id || model.pressedControls.contains(spec.id)
                var line = Path()
                line.move(to: spec.badge)
                line.addLine(to: spec.anchor)
                context.stroke(
                    line,
                    with: .color(isHighlighted ? Color.accentColor.opacity(0.65) : palette.leaderLine),
                    style: StrokeStyle(lineWidth: isHighlighted ? 1.2 : 0.75, dash: isHighlighted ? [] : [2.5, 2.5])
                )
            }
        }
    }

    private var mappedCalloutsLayer: some View {
        ZStack {
            ForEach(calloutSpecs, id: \.id) { spec in
                if let shortcut = model.mappings[spec.id] {
                    floatingKeycap(controlID: spec.id, shortcut: shortcut)
                        .position(spec.badge)
                }
            }
        }
    }

    private func floatingKeycap(controlID: String, shortcut: String) -> some View {
        let isSelected = model.selectedControl == controlID
        let isPressed = model.pressedControls.contains(controlID)
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)

        return Button {
            model.selectedControl = controlID
        } label: {
            Text(shortcutDisplayLabel(shortcut))
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .foregroundStyle(isPressed ? .white : (isSelected ? Color.accentColor : .primary))
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(
                    shape.fill(isPressed ? Color.accentColor : palette.keycapFill)
                )
                .overlay(
                    shape.strokeBorder(
                        isSelected ? Color.accentColor : palette.keycapBorder,
                        lineWidth: isSelected ? 1.5 : 0.75
                    )
                )
                .shadow(color: palette.keycapShadow, radius: isPressed ? 0.5 : 2.5, x: 0, y: isPressed ? 0.5 : 1.5)
                .scaleEffect(isPressed ? 0.96 : 1.0)
                .animation(.easeOut(duration: 0.10), value: isPressed)
        }
        .buttonStyle(.plain)
        .help("\(controlID) → \(shortcut)")
    }

    private func inlineKeycap(_ shortcut: String, inverted: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        return Text(shortcutDisplayLabel(shortcut))
            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
            .foregroundStyle(inverted ? Color.accentColor : .primary)
            .padding(.horizontal, 4.5)
            .padding(.vertical, 1.5)
            .background(
                shape.fill(inverted ? Color.white : palette.keycapFill)
            )
            .overlay(
                shape.strokeBorder(inverted ? .clear : palette.keycapBorder, lineWidth: 0.5)
            )
            .lineLimit(1)
    }

    private func tooltip(for id: String) -> String {
        let info = controlInfo(for: id)
        if let mapped = model.mappings[id] {
            return "\(info.title) (\(id)) → \(mapped)"
        }
        return "\(info.title) (\(id))"
    }
}

// MARK: - macOS App / Dock Icon (8BitDo Pro 2 Edition)

/// Renders a crisp macOS squircle 8BitDo Pro 2 gamepad icon for the Dock and Cmd+Tab switcher.
struct AppIconView: View {
    var body: some View {
        ZStack {
            let tile = RoundedRectangle(cornerRadius: 96, style: .continuous)

            tile
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color(red: 0.20, green: 0.205, blue: 0.23), location: 0.0),
                            .init(color: Color(red: 0.12, green: 0.125, blue: 0.145), location: 0.58),
                            .init(color: Color(red: 0.08, green: 0.085, blue: 0.10), location: 1.0),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    tile.strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.24), Color.white.opacity(0.05), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 3
                    )
                )
                .shadow(color: .black.opacity(0.35), radius: 18, x: 0, y: 12)
                .padding(48)

            ZStack {
                let shell = ControllerShellShape()
                shell
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: Color(red: 0.94, green: 0.935, blue: 0.915), location: 0.0),
                                .init(color: Color(red: 0.87, green: 0.865, blue: 0.842), location: 0.55),
                                .init(color: Color(red: 0.78, green: 0.775, blue: 0.752), location: 1.0),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        shell.stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(0.95), Color.white.opacity(0.18), .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 2.5
                        )
                    )
                    .shadow(color: .black.opacity(0.48), radius: 14, x: 0, y: 10)
                    .frame(width: 304, height: 198)

                // Recessed circular right face bezel
                Circle()
                    .fill(Color(red: 0.79, green: 0.785, blue: 0.765))
                    .frame(width: 72, height: 72)
                    .offset(x: 87, y: -38)

                // D-pad cross on left wing
                DPadCrossShape()
                    .fill(Color(white: 0.16))
                    .frame(width: 56, height: 56)
                    .shadow(color: .black.opacity(0.25), radius: 3, x: 0, y: 2)
                    .offset(x: -87, y: -38)

                // 4 face buttons on right wing (G Classic burgundy E/S, dark slate N/W)
                ZStack {
                    Circle().fill(Color(red: 0.28, green: 0.27, blue: 0.31)).frame(width: 20, height: 20).offset(y: -20)
                    Circle().fill(Color(red: 0.28, green: 0.27, blue: 0.31)).frame(width: 20, height: 20).offset(x: -20)
                    Circle().fill(Color(red: 0.62, green: 0.15, blue: 0.29)).frame(width: 20, height: 20).offset(x: 20)
                    Circle().fill(Color(red: 0.62, green: 0.15, blue: 0.29)).frame(width: 20, height: 20).offset(y: 20)
                }
                .shadow(color: .black.opacity(0.25), radius: 2, x: 0, y: 1.5)
                .offset(x: 87, y: -38)

                // Straight horizontal Select / Start pills
                HStack(spacing: 16) {
                    Capsule().fill(Color(white: 0.28)).frame(width: 18, height: 7)
                    Capsule().fill(Color(white: 0.28)).frame(width: 18, height: 7)
                }
                .offset(y: -36)

                // Twin symmetrical analog sticks
                HStack(spacing: 48) {
                    Circle()
                        .fill(Color(white: 0.20))
                        .frame(width: 38, height: 38)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 2).padding(4.5))
                        .shadow(color: .black.opacity(0.35), radius: 4, x: 0, y: 3)
                    Circle()
                        .fill(Color(white: 0.20))
                        .frame(width: 38, height: 38)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 2).padding(4.5))
                        .shadow(color: .black.opacity(0.35), radius: 4, x: 0, y: 3)
                }
                .offset(y: 12)

                // Green player-1 LED slit at bottom center
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color(red: 0.22, green: 0.85, blue: 0.45))
                        .frame(width: 10, height: 3.5)
                        .shadow(color: Color.green.opacity(0.85), radius: 4)
                    ForEach(0..<3, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(Color.black.opacity(0.22))
                            .frame(width: 10, height: 3.5)
                    }
                }
                .offset(y: 42)
            }
            .offset(y: 8)
        }
        .frame(width: 512, height: 512)
    }
}

@MainActor
func makeAppIconImage() -> NSImage? {
    let renderer = ImageRenderer(content: AppIconView())
    renderer.scale = 1.0
    return renderer.nsImage
}
