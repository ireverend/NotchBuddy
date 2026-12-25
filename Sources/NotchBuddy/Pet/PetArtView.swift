import SwiftUI

struct PetArtView: View {
    let pet: PetType
    let customColorHex: String?
    let activity: PetActivity
    let isBlinking: Bool
    let accentPhase: Bool
    let facingRight: Bool
    let eyeLookX: CGFloat
    let eyeLookY: CGFloat
    let reaction: PetReaction
    var scale: CGFloat = 1.0
    var showStatusBadge: Bool = true

    private var isHappy: Bool {
        reaction == .happy || reaction == .charging || activity == .playing || activity == .pouncing
    }

    private var isSleepy: Bool {
        activity == .sleeping
    }

    private var isDizzy: Bool {
        activity == .bonked
    }

    private var isActiveMoving: Bool {
        activity == .walking || activity == .sprinting || activity == .chasing
    }

    private var primaryColor: Color {
        if let hex = customColorHex, !hex.isEmpty {
            return Color(hexString: hex)
        }
        switch pet {
        case .cat: return Color(red: 1.0, green: 0.68, blue: 0.34)
        case .dog: return Color(red: 0.93, green: 0.69, blue: 0.34)
        case .fish: return Color(red: 1.0, green: 0.48, blue: 0.24)
        case .bird: return Color(red: 0.32, green: 0.75, blue: 1.0)
        case .bunny: return Color(red: 0.96, green: 0.96, blue: 0.99)
        }
    }

    private var secondaryColor: Color {
        if let hex = customColorHex, !hex.isEmpty {
            return Color(hexString: hex).darkened(by: 0.22)
        }
        switch pet {
        case .cat: return Color(red: 0.86, green: 0.50, blue: 0.20)
        case .dog: return Color(red: 0.74, green: 0.48, blue: 0.18)
        case .fish: return Color(red: 1.0, green: 0.72, blue: 0.26)
        case .bird: return Color(red: 0.18, green: 0.56, blue: 0.90)
        case .bunny: return Color(red: 1.0, green: 0.70, blue: 0.80)
        }
    }

    private var verticalBounce: CGFloat {
        if reaction == .happy || reaction == .charging { return -2.4 }
        switch activity {
        case .pouncing: return accentPhase ? -4.2 : -1.0
        case .playing: return accentPhase ? -3.2 : 0.4
        case .sprinting, .chasing: return accentPhase ? -2.2 : 0.4
        case .walking: return accentPhase ? -1.4 : 0.4
        case .bonked: return -1.0
        case .eating: return accentPhase ? 0.8 : -0.4
        case .sleeping: return 1.2
        case .idle: return 0
        }
    }

    private var bodyTiltDegrees: Double {
        let dir: Double = facingRight ? 1 : -1
        switch activity {
        case .sprinting, .chasing: return dir * 9.0
        case .bonked: return -dir * 14.0
        case .pouncing: return dir * (accentPhase ? 12.0 : -4.0)
        default: return 0
        }
    }

    var body: some View {
        ZStack {
            petArtwork
                .scaleEffect(
                    x: (facingRight ? 1 : -1) * (isDizzy ? 0.90 : 1.0),
                    y: isDizzy ? 1.06 : 1.0
                )
                .rotationEffect(.degrees(bodyTiltDegrees))
                .offset(y: verticalBounce)

            if showStatusBadge {
                activityPropOverlay
                statusOverlay
            }
        }
        .frame(width: 58, height: 28)
        .scaleEffect(scale)
        .frame(width: 58 * scale, height: 28 * scale)
    }

    @ViewBuilder
    private var petArtwork: some View {
        // Flip horizontal pupil offset when artwork itself is mirrored so eyes ALWAYS look toward the real cursor!
        let localEyeX = facingRight ? eyeLookX : -eyeLookX

        switch pet {
        case .cat:
            CatPetVector(
                fur: primaryColor,
                furDark: secondaryColor,
                isBlinking: isBlinking,
                accentPhase: accentPhase,
                isSleepy: isSleepy,
                isHappy: isHappy,
                isDizzy: isDizzy,
                isEating: activity == .eating,
                isWalking: isActiveMoving,
                isPouncing: activity == .pouncing,
                eyeLookX: localEyeX,
                eyeLookY: eyeLookY
            )
        case .dog:
            DogPetVector(
                coat: primaryColor,
                coatDark: secondaryColor,
                isBlinking: isBlinking,
                accentPhase: accentPhase,
                isSleepy: isSleepy,
                isHappy: isHappy,
                isDizzy: isDizzy,
                isEating: activity == .eating,
                isWalking: isActiveMoving,
                isPouncing: activity == .pouncing,
                eyeLookX: localEyeX,
                eyeLookY: eyeLookY
            )
        case .fish:
            FishPetVector(
                bodyColor: primaryColor,
                finColor: secondaryColor,
                isBlinking: isBlinking,
                accentPhase: accentPhase,
                isSleepy: isSleepy,
                isHappy: isHappy,
                isDizzy: isDizzy,
                isEating: activity == .eating,
                eyeLookX: localEyeX,
                eyeLookY: eyeLookY
            )
        case .bird:
            BirdPetVector(
                bodyColor: primaryColor,
                wingColor: secondaryColor,
                isBlinking: isBlinking,
                accentPhase: accentPhase,
                isSleepy: isSleepy,
                isHappy: isHappy,
                isDizzy: isDizzy,
                isEating: activity == .eating,
                isWalking: isActiveMoving,
                isPouncing: activity == .pouncing,
                eyeLookX: localEyeX,
                eyeLookY: eyeLookY
            )
        case .bunny:
            BunnyPetVector(
                fur: primaryColor,
                accentPink: secondaryColor,
                isBlinking: isBlinking,
                accentPhase: accentPhase,
                isSleepy: isSleepy,
                isHappy: isHappy,
                isDizzy: isDizzy,
                isEating: activity == .eating,
                isWalking: isActiveMoving,
                isPouncing: activity == .pouncing,
                eyeLookX: localEyeX,
                eyeLookY: eyeLookY
            )
        }
    }

    @ViewBuilder
    private var activityPropOverlay: some View {
        if activity == .bonked {
            // Dizzy spinning stars above head after wall bonk!
            HStack(spacing: 4) {
                Image(systemName: "star.fill")
                    .font(.system(size: 6.5))
                    .foregroundStyle(.yellow)
                    .offset(y: accentPhase ? -1 : 1)
                Image(systemName: "sparkle")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(.orange)
                    .offset(y: accentPhase ? 1 : -1.5)
                Image(systemName: "star.fill")
                    .font(.system(size: 5.5))
                    .foregroundStyle(.yellow.opacity(0.85))
                    .offset(y: accentPhase ? -1 : 1)
            }
            .offset(y: -12)
        } else if activity == .pouncing {
            // Playful paw/pounce sparkle aiming toward cursor!
            let side: CGFloat = facingRight ? 20 : -20
            Image(systemName: "pawprint.fill")
                .font(.system(size: 7.5))
                .foregroundStyle(primaryColor)
                .offset(x: side, y: accentPhase ? -3 : 1)
        } else if activity == .sprinting {
            // Tiny speed lines behind the sprinting pet
            let back: CGFloat = facingRight ? -21 : 21
            VStack(spacing: 2) {
                Capsule().fill(Color.white.opacity(0.55)).frame(width: 7, height: 1.2)
                Capsule().fill(Color.white.opacity(0.35)).frame(width: 5, height: 1.2)
            }
            .offset(x: back, y: 2)
        } else if activity == .playing {
            let side: CGFloat = facingRight ? 20 : -20
            switch pet {
            case .cat:
                Circle()
                    .fill(Color.pink)
                    .overlay(Circle().stroke(Color.white.opacity(0.6), lineWidth: 0.7))
                    .frame(width: 6.5, height: 6.5)
                    .offset(x: side, y: accentPhase ? 3 : 8)
            case .dog:
                Circle()
                    .fill(Color(red: 0.78, green: 0.96, blue: 0.28))
                    .frame(width: 6.5, height: 6.5)
                    .offset(x: side, y: accentPhase ? 2 : 8)
            case .fish:
                Circle()
                    .stroke(Color.cyan, lineWidth: 1.2)
                    .frame(width: accentPhase ? 7 : 5, height: accentPhase ? 7 : 5)
                    .offset(x: side, y: accentPhase ? -6 : -1)
            case .bird:
                Image(systemName: "music.note")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(Color.yellow)
                    .offset(x: side, y: accentPhase ? -8 : -4)
            case .bunny:
                Image(systemName: "star.fill")
                    .font(.system(size: 7.5))
                    .foregroundStyle(Color.yellow)
                    .offset(x: side, y: accentPhase ? -6 : 0)
            }
        } else if activity == .eating {
            let side: CGFloat = facingRight ? 18 : -18
            HStack(spacing: 1) {
                Circle()
                    .fill(pet == .bunny ? Color.orange : Color(red: 0.98, green: 0.80, blue: 0.42))
                    .frame(width: 4.5, height: 4.5)
                Circle()
                    .fill(pet == .bird ? Color.yellow : Color(red: 0.92, green: 0.62, blue: 0.36))
                    .frame(width: 3.5, height: 3.5)
                    .offset(y: accentPhase ? -2.5 : 1)
            }
            .offset(x: side, y: 7.5)
        }
    }

    @ViewBuilder
    private var statusOverlay: some View {
        if reaction == .charging {
            Image(systemName: "bolt.fill")
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(Color.yellow)
                .offset(x: 22, y: -8)
        } else if reaction == .happy && activity != .bonked {
            Image(systemName: "sparkle")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(primaryColor)
                .offset(x: 22, y: -8)
        } else if isSleepy {
            HStack(spacing: 0.5) {
                Text("z")
                    .font(.system(size: 6.5, weight: .bold, design: .rounded))
                    .offset(y: accentPhase ? 0 : 1.5)
                Text("Z")
                    .font(.system(size: 8, weight: .bold, design: .rounded))
                    .offset(y: accentPhase ? -2 : 0)
                Text("z")
                    .font(.system(size: 6, weight: .bold, design: .rounded))
                    .offset(y: accentPhase ? -4 : -2)
            }
            .foregroundStyle(Color.white.opacity(0.72))
            .offset(x: 20, y: -8)
        }
    }
}

// MARK: - Shared Eye Component (with Cursor Tracking & Dizzy Bonk Eyes)

private struct PetEyesView: View {
    let isBlinking: Bool
    let isSleepy: Bool
    let isHappy: Bool
    let isDizzy: Bool
    let lookX: CGFloat
    let lookY: CGFloat
    var spacing: CGFloat = 8.5
    var eyeColor: Color = Color(red: 0.10, green: 0.10, blue: 0.14)
    var eyeSize: CGFloat = 3.4

    var body: some View {
        HStack(spacing: spacing) {
            singleEye
            singleEye
        }
    }

    @ViewBuilder
    private var singleEye: some View {
        if isDizzy {
            // Cute "x" dizzy bonk eyes
            ZStack {
                Capsule().fill(eyeColor).frame(width: 4.4, height: 1.2).rotationEffect(.degrees(45))
                Capsule().fill(eyeColor).frame(width: 4.4, height: 1.2).rotationEffect(.degrees(-45))
            }
            .frame(width: 4.4, height: 4.4)
        } else if isHappy && !isSleepy {
            Path { p in
                p.move(to: CGPoint(x: 0, y: 2.6))
                p.addQuadCurve(to: CGPoint(x: 4.4, y: 2.6), control: CGPoint(x: 2.2, y: -0.4))
            }
            .stroke(eyeColor, style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            .frame(width: 4.4, height: 3.4)
        } else if isBlinking || isSleepy {
            Capsule()
                .fill(eyeColor)
                .frame(width: 4.2, height: 1.3)
        } else {
            ZStack(alignment: .topLeading) {
                Circle()
                    .fill(eyeColor)
                    .frame(width: eyeSize, height: eyeSize)
                Circle()
                    .fill(Color.white.opacity(0.9))
                    .frame(width: eyeSize * 0.38, height: eyeSize * 0.38)
                    .offset(x: 0.4, y: 0.3)
            }
            .offset(x: lookX, y: lookY)
        }
    }
}

// MARK: - 1. Cat

private struct CatPetVector: View {
    let fur: Color
    let furDark: Color
    let isBlinking: Bool
    let accentPhase: Bool
    let isSleepy: Bool
    let isHappy: Bool
    let isDizzy: Bool
    let isEating: Bool
    let isWalking: Bool
    let isPouncing: Bool
    let eyeLookX: CGFloat
    let eyeLookY: CGFloat

    private let innerEar = Color(red: 1.0, green: 0.72, blue: 0.76)

    var body: some View {
        ZStack {
            Path { p in
                p.move(to: CGPoint(x: 37, y: 21))
                p.addCurve(
                    to: CGPoint(x: 49, y: 11),
                    control1: CGPoint(x: 44, y: 22),
                    control2: CGPoint(x: 50, y: 18)
                )
            }
            .stroke(furDark, style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
            .rotationEffect(.degrees(accentPhase ? -10 : 8), anchor: UnitPoint(x: 0.64, y: 0.78))

            CatEarShape()
                .fill(fur)
                .frame(width: 8, height: 8)
                .overlay(CatEarShape().fill(innerEar).frame(width: 4.2, height: 4.5).offset(y: 1.2))
                .rotationEffect(.degrees(-12))
                .offset(x: -7.5, y: -6.5)

            CatEarShape()
                .fill(fur)
                .frame(width: 8, height: 8)
                .overlay(CatEarShape().fill(innerEar).frame(width: 4.2, height: 4.5).offset(y: 1.2))
                .rotationEffect(.degrees(accentPhase ? 18 : 11))
                .offset(x: 7.5, y: -6.5)

            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(fur)
                .frame(width: 24, height: 17.5)
                .offset(y: 1.5)

            HStack(spacing: 2) {
                Capsule().fill(furDark).frame(width: 1.3, height: 3.6)
                Capsule().fill(furDark).frame(width: 1.3, height: 4.6)
                Capsule().fill(furDark).frame(width: 1.3, height: 3.6)
            }
            .offset(y: -4.6)

            HStack(spacing: 17) {
                VStack(spacing: 2) {
                    Capsule().fill(Color.white.opacity(0.6)).frame(width: 5.5, height: 0.9).rotationEffect(.degrees(8))
                    Capsule().fill(Color.white.opacity(0.6)).frame(width: 5.5, height: 0.9).rotationEffect(.degrees(-8))
                }
                VStack(spacing: 2) {
                    Capsule().fill(Color.white.opacity(0.6)).frame(width: 5.5, height: 0.9).rotationEffect(.degrees(-8))
                    Capsule().fill(Color.white.opacity(0.6)).frame(width: 5.5, height: 0.9).rotationEffect(.degrees(8))
                }
            }
            .offset(y: 3.6)

            PetEyesView(
                isBlinking: isBlinking,
                isSleepy: isSleepy,
                isHappy: isHappy,
                isDizzy: isDizzy,
                lookX: eyeLookX,
                lookY: eyeLookY,
                spacing: 7.5
            )
            .offset(y: 1.0)

            VStack(spacing: 0.6) {
                TriangleDown()
                    .fill(Color(red: 0.96, green: 0.48, blue: 0.56))
                    .frame(width: 3.8, height: 2.5)
                if isEating && accentPhase {
                    Circle()
                        .fill(Color(red: 0.96, green: 0.42, blue: 0.52))
                        .frame(width: 3.2, height: 3.2)
                } else {
                    HStack(spacing: 0.6) {
                        Circle().trim(from: 0.05, to: 0.45).stroke(Color.black.opacity(0.55), lineWidth: 0.9).frame(width: 3.4, height: 3.4)
                        Circle().trim(from: 0.05, to: 0.45).stroke(Color.black.opacity(0.55), lineWidth: 0.9).frame(width: 3.4, height: 3.4)
                    }
                    .offset(y: -1.4)
                }
            }
            .offset(y: 5.2)

            HStack(spacing: 11) {
                Capsule()
                    .fill(fur.lightened(by: 0.45))
                    .frame(width: 5.5, height: 3.2)
                    .offset(y: (isWalking && accentPhase) ? -1.8 : 0)
                Capsule()
                    .fill(fur.lightened(by: 0.45))
                    .frame(width: 5.5, height: 3.2)
                    .offset(x: isPouncing ? 3 : 0, y: isPouncing ? -4.5 : ((isWalking && !accentPhase) ? -1.8 : 0))
            }
            .offset(y: 10.2)
        }
    }
}

private struct CatEarShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - 2. Dog

private struct DogPetVector: View {
    let coat: Color
    let coatDark: Color
    let isBlinking: Bool
    let accentPhase: Bool
    let isSleepy: Bool
    let isHappy: Bool
    let isDizzy: Bool
    let isEating: Bool
    let isWalking: Bool
    let isPouncing: Bool
    let eyeLookX: CGFloat
    let eyeLookY: CGFloat

    private let cream = Color(red: 1.0, green: 0.94, blue: 0.84)

    var body: some View {
        ZStack {
            Capsule()
                .fill(coatDark)
                .frame(width: 3.4, height: 10)
                .rotationEffect(.degrees(accentPhase ? 36 : 12), anchor: .bottom)
                .offset(x: -15, y: 3)

            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(coatDark)
                .frame(width: 6.5, height: 11)
                .rotationEffect(.degrees(accentPhase ? -18 : -10))
                .offset(x: -11.5, y: -1)

            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(coatDark)
                .frame(width: 6.5, height: 11)
                .rotationEffect(.degrees(accentPhase ? 18 : 10))
                .offset(x: 11.5, y: -1)

            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(coat)
                .frame(width: 24, height: 18)
                .offset(y: 1.2)

            Ellipse()
                .fill(cream)
                .frame(width: 15, height: 9.5)
                .offset(y: 5.0)

            HStack(spacing: 8.5) {
                Circle().fill(cream).frame(width: 2.6, height: 2.6)
                Circle().fill(cream).frame(width: 2.6, height: 2.6)
            }
            .offset(y: -3.2)

            PetEyesView(
                isBlinking: isBlinking,
                isSleepy: isSleepy,
                isHappy: isHappy,
                isDizzy: isDizzy,
                lookX: eyeLookX,
                lookY: eyeLookY,
                spacing: 8
            )
            .offset(y: 0.5)

            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Color(red: 0.14, green: 0.11, blue: 0.12))
                .frame(width: 5.2, height: 3.4)
                .offset(y: 4.0)

            if isHappy || isEating || isPouncing || (!isSleepy && !isDizzy && accentPhase) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Color(red: 1.0, green: 0.45, blue: 0.56))
                    .frame(width: 3.8, height: (isHappy || isPouncing || (isEating && accentPhase)) ? 4.4 : 2.8)
                    .offset(y: isHappy ? 8.0 : 7.4)
            }

            HStack(spacing: 12) {
                Capsule()
                    .fill(cream)
                    .frame(width: 5.5, height: 3.2)
                    .offset(y: (isWalking && accentPhase) ? -1.8 : 0)
                Capsule()
                    .fill(cream)
                    .frame(width: 5.5, height: 3.2)
                    .offset(x: isPouncing ? 3 : 0, y: isPouncing ? -4.5 : ((isWalking && !accentPhase) ? -1.8 : 0))
            }
            .offset(y: 10.2)
        }
    }
}

// MARK: - 3. Fish

private struct FishPetVector: View {
    let bodyColor: Color
    let finColor: Color
    let isBlinking: Bool
    let accentPhase: Bool
    let isSleepy: Bool
    let isHappy: Bool
    let isDizzy: Bool
    let isEating: Bool
    let eyeLookX: CGFloat
    let eyeLookY: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.cyan.opacity(0.75), lineWidth: 1)
                .frame(width: 3.6, height: 3.6)
                .offset(x: 16, y: accentPhase ? -7 : -3)
                .opacity(isSleepy ? 0.35 : 0.85)

            Circle()
                .stroke(Color.cyan.opacity(0.6), lineWidth: 0.9)
                .frame(width: 2.3, height: 2.3)
                .offset(x: 13, y: accentPhase ? -2 : 1.5)
                .opacity(isSleepy ? 0.25 : 0.75)

            FishTailShape()
                .fill(finColor)
                .frame(width: 10, height: 13)
                .scaleEffect(x: accentPhase ? -0.86 : -1.05, y: 1.0)
                .offset(x: -13, y: 1)

            Ellipse()
                .fill(finColor.opacity(0.9))
                .frame(width: 10, height: 5.5)
                .rotationEffect(.degrees(12))
                .offset(x: -1, y: -6.5)

            Ellipse()
                .fill(
                    LinearGradient(
                        colors: [finColor, bodyColor],
                        startPoint: .topTrailing,
                        endPoint: .bottomLeading
                    )
                )
                .frame(width: 24, height: 14.5)
                .offset(x: 1, y: 1)

            Capsule()
                .fill(Color.white.opacity(0.82))
                .frame(width: 3.2, height: 11.5)
                .rotationEffect(.degrees(-10))
                .offset(x: -2, y: 1)

            Ellipse()
                .fill(finColor.opacity(0.85))
                .frame(width: 6.5, height: 3.6)
                .rotationEffect(.degrees(accentPhase ? -25 : -8))
                .offset(x: 1, y: 5.2)

            if isEating && accentPhase {
                Circle()
                    .fill(Color(red: 0.14, green: 0.10, blue: 0.16))
                    .frame(width: 2.8, height: 2.8)
                    .offset(x: 12.2, y: 2.2)
            }

            Group {
                if isDizzy {
                    ZStack {
                        Capsule().fill(Color(red: 0.10, green: 0.12, blue: 0.18)).frame(width: 4.2, height: 1.2).rotationEffect(.degrees(45))
                        Capsule().fill(Color(red: 0.10, green: 0.12, blue: 0.18)).frame(width: 4.2, height: 1.2).rotationEffect(.degrees(-45))
                    }
                } else if isHappy && !isSleepy {
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: 2.6))
                        p.addQuadCurve(to: CGPoint(x: 4.2, y: 2.6), control: CGPoint(x: 2.1, y: -0.4))
                    }
                    .stroke(Color(red: 0.10, green: 0.12, blue: 0.18), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
                    .frame(width: 4.2, height: 3.2)
                } else if isBlinking || isSleepy {
                    Capsule()
                        .fill(Color(red: 0.10, green: 0.12, blue: 0.18))
                        .frame(width: 4.0, height: 1.3)
                } else {
                    ZStack {
                        Circle().fill(Color.white).frame(width: 5.4, height: 5.4)
                        Circle()
                            .fill(Color(red: 0.08, green: 0.10, blue: 0.16))
                            .frame(width: 3.1, height: 3.1)
                            .offset(x: eyeLookX * 0.65, y: eyeLookY * 0.65)
                        Circle().fill(Color.white).frame(width: 1.1, height: 1.1).offset(x: 0.6, y: -0.6)
                    }
                }
            }
            .offset(x: 6.5, y: -0.2)
        }
        .offset(y: accentPhase ? -0.8 : 0.8)
    }
}

private struct FishTailShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY),
            control: CGPoint(x: rect.midX + 1, y: rect.midY)
        )
        p.closeSubpath()
        return p
    }
}

// MARK: - 4. Bird

private struct BirdPetVector: View {
    let bodyColor: Color
    let wingColor: Color
    let isBlinking: Bool
    let accentPhase: Bool
    let isSleepy: Bool
    let isHappy: Bool
    let isDizzy: Bool
    let isEating: Bool
    let isWalking: Bool
    let isPouncing: Bool
    let eyeLookX: CGFloat
    let eyeLookY: CGFloat

    private let belly = Color(red: 0.95, green: 0.97, blue: 1.0)

    var body: some View {
        ZStack {
            HStack(spacing: 1) {
                Capsule().fill(bodyColor).frame(width: 2.2, height: 5.5).rotationEffect(.degrees(-18))
                Capsule().fill(wingColor).frame(width: 2.2, height: 6.5).rotationEffect(.degrees(8))
            }
            .offset(y: -8.5)

            Ellipse()
                .fill(wingColor)
                .frame(width: 7, height: 10.5)
                .rotationEffect(.degrees(accentPhase || isHappy || isPouncing ? 34 : 8), anchor: .topTrailing)
                .offset(x: -11.5, y: 2.2)

            Ellipse()
                .fill(wingColor)
                .frame(width: 7, height: 10.5)
                .rotationEffect(.degrees(accentPhase || isHappy || isPouncing ? -34 : -8), anchor: .topLeading)
                .offset(x: 11.5, y: 2.2)

            Ellipse()
                .fill(bodyColor)
                .frame(width: 22, height: 18)
                .offset(y: 1.2)

            Ellipse()
                .fill(belly)
                .frame(width: 14, height: 10)
                .offset(y: 4.8)

            HStack(spacing: 11.5) {
                Circle().fill(Color.pink.opacity(0.45)).frame(width: 3.2, height: 2.2)
                Circle().fill(Color.pink.opacity(0.45)).frame(width: 3.2, height: 2.2)
            }
            .offset(y: 2.2)

            PetEyesView(
                isBlinking: isBlinking,
                isSleepy: isSleepy,
                isHappy: isHappy,
                isDizzy: isDizzy,
                lookX: eyeLookX,
                lookY: eyeLookY,
                spacing: 7.5
            )
            .offset(y: -0.6)

            TriangleDown()
                .fill(Color(red: 1.0, green: 0.74, blue: 0.16))
                .frame(width: 5.4, height: isEating && accentPhase ? 4.8 : 3.8)
                .offset(y: 2.8)

            HStack(spacing: 6) {
                Capsule().fill(Color.orange).frame(width: 3.5, height: 1.6)
                    .offset(y: isWalking && accentPhase ? -1.8 : 0)
                Capsule().fill(Color.orange).frame(width: 3.5, height: 1.6)
                    .offset(y: isWalking && !accentPhase ? -1.8 : 0)
            }
            .offset(y: 10.2)
        }
    }
}

// MARK: - 5. Bunny

private struct BunnyPetVector: View {
    let fur: Color
    let accentPink: Color
    let isBlinking: Bool
    let accentPhase: Bool
    let isSleepy: Bool
    let isHappy: Bool
    let isDizzy: Bool
    let isEating: Bool
    let isWalking: Bool
    let isPouncing: Bool
    let eyeLookX: CGFloat
    let eyeLookY: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(fur.opacity(0.92))
                .frame(width: 6.5, height: 6.5)
                .offset(x: -13.5, y: 6.5)

            Capsule()
                .fill(fur)
                .frame(width: 5.6, height: 13.5)
                .overlay(Capsule().fill(accentPink).frame(width: 2.6, height: 8.5).offset(y: 0.8))
                .rotationEffect(.degrees(isDizzy ? -28 : -8), anchor: .bottom)
                .offset(x: -5.2, y: -7.0)

            Capsule()
                .fill(fur)
                .frame(width: 5.6, height: 13.5)
                .overlay(Capsule().fill(accentPink).frame(width: 2.6, height: 8.5).offset(y: 0.8))
                .rotationEffect(.degrees(isDizzy ? 30 : (accentPhase || isHappy ? 18 : 8)), anchor: .bottom)
                .offset(x: 5.2, y: -7.0)

            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(fur)
                .frame(width: 23, height: 16.5)
                .offset(y: 2.2)

            HStack(spacing: 12) {
                Ellipse().fill(accentPink.opacity(0.65)).frame(width: 4.0, height: 2.4)
                Ellipse().fill(accentPink.opacity(0.65)).frame(width: 4.0, height: 2.4)
            }
            .offset(y: 4.8)

            PetEyesView(
                isBlinking: isBlinking,
                isSleepy: isSleepy,
                isHappy: isHappy,
                isDizzy: isDizzy,
                lookX: eyeLookX,
                lookY: eyeLookY,
                spacing: 7.5
            )
            .offset(y: 1.6)

            TriangleDown()
                .fill(Color(red: 1.0, green: 0.50, blue: 0.66))
                .frame(width: 3.6, height: 2.4)
                .offset(y: (accentPhase || isEating) ? 4.3 : 4.8)

            HStack(spacing: 10) {
                Capsule().fill(fur).frame(width: 5.2, height: 3.0)
                    .offset(y: isWalking && accentPhase ? -1.8 : 0)
                Capsule().fill(fur).frame(width: 5.2, height: 3.0)
                    .offset(x: isPouncing ? 3 : 0, y: isPouncing ? -4.2 : ((isWalking && !accentPhase) ? -1.8 : 0))
            }
            .offset(y: 10.4)
        }
    }
}

private struct TriangleDown: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
