import SwiftUI

struct PetArtView: View {
    let pet: PetType
    let customColorHex: String?
    let activity: PetActivity
    let isBlinking: Bool
    let accentPhase: Bool
    var animStep: Int = 0
    let facingRight: Bool
    let eyeLookX: CGFloat
    let eyeLookY: CGFloat
    let reaction: PetReaction
    var scale: CGFloat = 1.0
    var showStatusBadge: Bool = true

    private var spritePose: PetSpritePose {
        switch reaction {
        case .sleep:
            return .sleep
        case .wake:
            return (animStep % 3 == 0) ? .stretch : .idleB
        case .copy:
            return accentPhase ? .jump : .action
        case .paste:
            return .jump
        case .screenshot:
            return .duck
        case .ocr:
            return accentPhase ? .idleA : .idleB
        case .dragFileIn:
            return accentPhase ? .jump : .walkA
        case .dragFileOut:
            return .action
        case .powerConnected:
            return accentPhase ? .jump : .action
        case .powerDisconnected:
            return accentPhase ? .idleB : .duck
        case .volumeUp:
            return accentPhase ? .jump : .idleB
        case .volumeDown:
            return .duck
        case .happy:
            return accentPhase ? .jump : .action
        case .none:
            break
        }

        switch activity {
        case .sleeping:
            return .sleep
        case .bonked:
            return .duck
        case .sprinting, .chasing:
            return accentPhase ? .walkA : .walkB
        case .walking:
            return accentPhase ? .walkA : .walkB
        case .pouncing:
            return accentPhase ? .jump : .action
        case .playing, .eating:
            return accentPhase ? .action : .idleB
        case .idle:
            return accentPhase ? .idleB : .idleA
        }
    }

    private var eyeStyle: PetEyeStyle {
        if activity == .bonked {
            return .dizzy
        }
        switch reaction {
        case .sleep:
            return .blink
        case .screenshot:
            return accentPhase ? .wide : .dizzy
        case .powerDisconnected:
            return .wide
        case .wake:
            return (animStep % 3 == 0) ? .blink : .open
        case .volumeDown:
            return .blink
        case .happy, .copy, .paste, .powerConnected, .dragFileIn, .dragFileOut, .volumeUp:
            return .happy
        case .ocr, .none:
            break
        }

        if activity == .sleeping || isBlinking {
            return .blink
        }
        if activity == .playing || activity == .pouncing {
            return .happy
        }
        return .open
    }

    private var verticalBounce: CGFloat {
        switch reaction {
        case .copy:
            return accentPhase ? -4.5 : -1.0
        case .paste:
            return accentPhase ? -5.0 : -1.5
        case .screenshot:
            return 2.0
        case .powerConnected:
            return accentPhase ? -3.5 : 0.5
        case .powerDisconnected:
            return accentPhase ? -2.5 : 0.5
        case .volumeUp:
            return accentPhase ? -3.2 : 0.5
        case .volumeDown:
            return 1.5
        case .dragFileIn:
            return accentPhase ? -2.8 : 0.0
        case .dragFileOut:
            return accentPhase ? -1.5 : 0.5
        case .wake:
            return 1.0
        case .sleep:
            return 1.5
        case .happy:
            return -2.2
        case .ocr, .none:
            break
        }

        switch activity {
        case .pouncing: return accentPhase ? -4.0 : -1.0
        case .playing: return accentPhase ? -2.5 : 0.4
        case .sprinting, .chasing: return accentPhase ? -2.0 : 0.4
        case .walking: return accentPhase ? -1.2 : 0.4
        case .bonked: return -0.8
        case .eating: return accentPhase ? 0.6 : -0.3
        case .sleeping: return 1.5
        case .idle: return 0
        }
    }

    private var bodyTiltDegrees: Double {
        let dir: Double = facingRight ? 1 : -1

        switch reaction {
        case .paste:
            // Joyful 360-degree backflip spin!
            return Double((animStep % 4) * 90) * (-dir)
        case .powerConnected:
            // Energized wiggle dance
            return accentPhase ? 10.0 : -10.0
        case .powerDisconnected:
            // Quick startled shake-off
            return accentPhase ? -12.0 : 12.0
        case .volumeUp:
            // Head-bobbing groove
            return accentPhase ? 8.0 : -6.0
        case .dragFileIn:
            return dir * (accentPhase ? 9.0 : -4.0)
        case .dragFileOut:
            return accentPhase ? -6.0 : 6.0
        case .screenshot:
            return -dir * 8.0
        case .ocr:
            return dir * (accentPhase ? 5.0 : 0.0)
        default:
            break
        }

        switch activity {
        case .sprinting, .chasing: return dir * 8.0
        case .bonked: return -dir * 14.0
        case .pouncing: return dir * (accentPhase ? 10.0 : -3.0)
        default: return 0
        }
    }

    private var shakeOffsetX: CGFloat {
        switch reaction {
        case .powerDisconnected:
            return accentPhase ? -2.0 : 2.0
        case .powerConnected:
            return accentPhase ? 1.5 : -1.5
        case .screenshot:
            return accentPhase ? -1.2 : 1.2
        default:
            return 0
        }
    }

    private var spriteImage: CGImage? {
        let localEyeX = facingRight ? eyeLookX : -eyeLookX
        let dx = localEyeX > 0.35 ? 1 : (localEyeX < -0.35 ? -1 : 0)
        let dy = eyeLookY > 0.35 ? 1 : (eyeLookY < -0.35 ? -1 : 0)

        return PetPixelSpriteCache.shared.spriteImage(
            pet: pet,
            pose: spritePose,
            eyeStyle: eyeStyle,
            eyeDX: dx,
            eyeDY: dy,
            customColorHex: customColorHex
        )
    }

    var body: some View {
        ZStack {
            // Brief camera flash halo behind pet on Screenshot reaction
            if showStatusBadge && reaction == .screenshot && accentPhase {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.white.opacity(0.32))
                    .frame(width: 44, height: 24)
            }

            if let cgImage = spriteImage {
                Image(decorative: cgImage, scale: 1.0)
                    .interpolation(.none)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 40, height: 32)
                    .scaleEffect(
                        x: (facingRight ? 1 : -1) * (activity == .bonked ? 0.90 : 1.0),
                        y: activity == .bonked ? 1.08 : 1.0
                    )
                    .rotationEffect(.degrees(bodyTiltDegrees))
                    .offset(x: shakeOffsetX, y: verticalBounce)
            }

            if showStatusBadge {
                reactionAndActivityProps
            }
        }
        .frame(width: 68, height: 34)
        .scaleEffect(scale)
        .frame(width: 68 * scale, height: 34 * scale)
    }

    // MARK: - Crisp Pixel-Art Reaction & Activity Prop Overlays

    @ViewBuilder
    private var reactionAndActivityProps: some View {
        let frontX: CGFloat = facingRight ? 22 : -22
        let backX: CGFloat = facingRight ? -22 : 22

        if activity == .bonked {
            // Dizzy spinning pixel stars above head after wall bonk!
            PixelPropCanvas(kind: .dizzyStars, phase: accentPhase)
                .frame(width: 24, height: 10)
                .offset(y: -12)
        } else {
            switch reaction {
            case .copy:
                // Flying paper snippet + sparkles
                PixelPropCanvas(kind: .flyingPaper, phase: accentPhase)
                    .frame(width: 16, height: 16)
                    .offset(x: frontX, y: accentPhase ? -6 : -1)

            case .paste:
                // Colorful pixel confetti burst!
                PixelPropCanvas(kind: .confetti, phase: accentPhase)
                    .frame(width: 46, height: 22)
                    .offset(y: accentPhase ? -5 : -2)

            case .screenshot:
                // Startled flash sparks & dazed stars
                PixelPropCanvas(kind: .cameraFlash, phase: accentPhase)
                    .frame(width: 28, height: 14)
                    .offset(y: -11)

            case .ocr:
                // Detective spectacles & magnifying glass!
                PixelPropCanvas(kind: .detectiveLens, phase: accentPhase)
                    .frame(width: 16, height: 16)
                    .offset(x: facingRight ? 18 : -18, y: accentPhase ? -2 : 0)

            case .dragFileIn:
                // Tiny pixel file caught in paws/mouth!
                PixelPropCanvas(kind: .caughtFile, phase: accentPhase)
                    .frame(width: 16, height: 16)
                    .offset(x: facingRight ? 19 : -19, y: accentPhase ? -2 : 2)

            case .dragFileOut:
                // Farewell wave paw & heart!
                PixelPropCanvas(kind: .farewellWave, phase: accentPhase)
                    .frame(width: 16, height: 16)
                    .offset(x: frontX, y: accentPhase ? -7 : -3)

            case .wake:
                // Yawn bubble / stretch wake sparkles
                PixelPropCanvas(kind: .wakeYawn, phase: accentPhase)
                    .frame(width: 18, height: 14)
                    .offset(x: frontX, y: accentPhase ? -7 : -4)

            case .sleep:
                PixelPropCanvas(kind: .sleepZzz, phase: accentPhase)
                    .frame(width: 20, height: 14)
                    .offset(x: 20, y: -8)

            case .powerConnected:
                // Yellow electrical sparks!
                PixelPropCanvas(kind: .electricSparks, phase: accentPhase)
                    .frame(width: 48, height: 20)
                    .offset(y: -4)

            case .powerDisconnected:
                // Surprised exclamation mark!
                PixelPropCanvas(kind: .surprisedBang, phase: accentPhase)
                    .frame(width: 12, height: 14)
                    .offset(x: frontX * 0.8, y: -10)

            case .volumeUp:
                // Floating music notes (♫)
                PixelPropCanvas(kind: .musicNotes, phase: accentPhase)
                    .frame(width: 22, height: 16)
                    .offset(x: frontX, y: accentPhase ? -8 : -4)

            case .volumeDown:
                // Quiet shush waves
                PixelPropCanvas(kind: .quietShush, phase: accentPhase)
                    .frame(width: 16, height: 14)
                    .offset(x: frontX, y: -5)

            case .happy:
                PixelPropCanvas(kind: .sparkles, phase: accentPhase)
                    .frame(width: 16, height: 14)
                    .offset(x: frontX, y: -8)

            case .none:
                autonomousActivityProps(frontX: frontX, backX: backX)
            }
        }
    }

    @ViewBuilder
    private func autonomousActivityProps(frontX: CGFloat, backX: CGFloat) -> some View {
        switch activity {
        case .sleeping:
            PixelPropCanvas(kind: .sleepZzz, phase: accentPhase)
                .frame(width: 20, height: 14)
                .offset(x: 20, y: -8)

        case .sprinting:
            PixelPropCanvas(kind: .speedLines, phase: accentPhase)
                .frame(width: 14, height: 10)
                .offset(x: backX, y: 2)

        case .pouncing:
            PixelPropCanvas(kind: .sparkles, phase: accentPhase)
                .frame(width: 14, height: 12)
                .offset(x: frontX, y: accentPhase ? -5 : -1)

        case .playing:
            PixelPropCanvas(kind: .toy(pet), phase: accentPhase)
                .frame(width: 14, height: 14)
                .offset(x: frontX, y: accentPhase ? 1 : 5)

        case .eating:
            PixelPropCanvas(kind: .treat(pet), phase: accentPhase)
                .frame(width: 12, height: 10)
                .offset(x: frontX * 0.88, y: 7)

        default:
            EmptyView()
        }
    }
}

// MARK: - Crisp Integer-Grid Pixel Prop Renderer

private enum PixelPropKind {
    case dizzyStars
    case flyingPaper
    case confetti
    case cameraFlash
    case detectiveLens
    case caughtFile
    case farewellWave
    case wakeYawn
    case sleepZzz
    case electricSparks
    case surprisedBang
    case musicNotes
    case quietShush
    case sparkles
    case speedLines
    case toy(PetType)
    case treat(PetType)
}

private struct PixelPropCanvas: View {
    let kind: PixelPropKind
    let phase: Bool

    var body: some View {
        Canvas(opaque: false, rendersAsynchronously: false) { ctx, size in
            func px(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat = 2, _ h: CGFloat = 2, _ color: Color) {
                ctx.fill(Path(CGRect(x: floor(x), y: floor(y), width: w, height: h)), with: .color(color))
            }

            switch kind {
            case .dizzyStars:
                let yA: CGFloat = phase ? 1 : 4
                let yB: CGFloat = phase ? 4 : 1
                // Left yellow pixel star
                px(3, yA, 2, 2, .yellow)
                px(1, yA + 2, 6, 2, .yellow)
                px(3, yA + 4, 2, 2, .yellow)
                // Center orange sparkle
                px(11, yB, 2, 6, .orange)
                px(9, yB + 2, 6, 2, .orange)
                // Right star
                px(19, yA, 2, 2, .yellow)
                px(17, yA + 2, 6, 2, .yellow)
                px(19, yA + 4, 2, 2, .yellow)

            case .flyingPaper:
                // Tiny crisp pixel paper sheet + cyan/yellow sparkles
                let dy: CGFloat = phase ? 0 : 2
                px(3, 3 + dy, 8, 10, .white)
                px(9, 3 + dy, 2, 2, Color(white: 0.78))
                px(5, 6 + dy, 4, 1.5, .cyan)
                px(5, 9 + dy, 4, 1.5, .cyan)
                px(phase ? 1 : 12, 1, 2, 2, .yellow)
                px(13, phase ? 11 : 8, 2, 2, .cyan)

            case .confetti:
                let dy: CGFloat = phase ? 0 : 3
                px(2, 4 + dy, 2, 2, .pink)
                px(7, 1 + dy, 2, 2, .yellow)
                px(12, 6 + dy, 2, 2, .cyan)
                px(32, 2 + dy, 2, 2, .green)
                px(38, 6 + dy, 2, 2, .orange)
                px(42, 1 + dy, 2, 2, .pink)
                px(20, phase ? 0 : 2, 2, 2, .yellow)
                px(26, phase ? 2 : 0, 2, 2, .cyan)

            case .cameraFlash:
                let yA: CGFloat = phase ? 1 : 4
                let yB: CGFloat = phase ? 4 : 1
                if phase {
                    // Flash rays
                    px(13, 0, 2, 10, .white)
                    px(9, 4, 10, 2, .white)
                    px(11, 2, 6, 6, .yellow)
                } else {
                    // Dazed stars after flash
                    px(4, yA, 2, 6, .yellow)
                    px(2, yA + 2, 6, 2, .yellow)
                    px(20, yB, 2, 6, .cyan)
                    px(18, yB + 2, 6, 2, .cyan)
                }

            case .detectiveLens:
                // Crisp pixel magnifying glass (cyan lens + dark rim + wood handle)
                let rim = Color(red: 0.86, green: 0.88, blue: 0.94)
                let glass = Color.cyan.opacity(0.75)
                let handle = Color(red: 0.78, green: 0.52, blue: 0.28)
                px(4, 1, 6, 2, rim)
                px(2, 3, 2, 6, rim)
                px(10, 3, 2, 6, rim)
                px(4, 9, 6, 2, rim)
                px(4, 3, 6, 6, glass)
                px(5, 4, 2, 2, .white) // lens glint
                px(10, 10, 2, 2, handle)
                px(12, 12, 2, 2, handle)
                px(14, 14, 2, 2, handle)

            case .caughtFile:
                // Mini pixel folder/file in mouth/paws + happy spark
                px(2, 4, 5, 2, Color(red: 0.36, green: 0.78, blue: 1.0))
                px(2, 6, 10, 8, Color(red: 0.26, green: 0.68, blue: 0.98))
                px(4, 8, 6, 2, .white.opacity(0.85))
                if phase {
                    px(13, 2, 2, 2, .yellow)
                }

            case .farewellWave:
                // Waving heart/sparkle goodbye
                let dy: CGFloat = phase ? 0 : 2
                px(4, 3 + dy, 3, 2, .pink)
                px(9, 3 + dy, 3, 2, .pink)
                px(3, 5 + dy, 10, 3, .pink)
                px(5, 8 + dy, 6, 2, .pink)
                px(7, 10 + dy, 2, 2, .pink)
                px(phase ? 1 : 13, 1, 2, 2, .yellow)

            case .wakeYawn:
                // Soft yawn circle + morning sparkle
                let r: CGFloat = phase ? 6 : 4
                px(4, 4, r, 2, .white.opacity(0.8))
                px(4, 4 + r, r, 2, .white.opacity(0.8))
                px(2, 6, 2, r - 2, .white.opacity(0.8))
                px(4 + r, 6, 2, r - 2, .white.opacity(0.8))
                px(13, phase ? 1 : 3, 2, 2, .yellow)

            case .sleepZzz:
                let y1: CGFloat = phase ? 6 : 8
                let y2: CGFloat = phase ? 1 : 3
                // Small z
                px(2, y1, 5, 1.5, .white.opacity(0.75))
                px(4, y1 + 1.5, 2, 1.5, .white.opacity(0.75))
                px(2, y1 + 3, 5, 1.5, .white.opacity(0.75))
                // Larger Z
                px(10, y2, 7, 1.5, .white.opacity(0.9))
                px(14, y2 + 1.5, 2, 1.5, .white.opacity(0.9))
                px(12, y2 + 3, 2, 1.5, .white.opacity(0.9))
                px(10, y2 + 4.5, 7, 1.5, .white.opacity(0.9))

            case .electricSparks:
                let dy: CGFloat = phase ? 0 : 2
                // Left pixel lightning bolt
                px(4, 2 + dy, 4, 2, .yellow)
                px(2, 4 + dy, 4, 2, .yellow)
                px(4, 6 + dy, 4, 2, .yellow)
                px(2, 8 + dy, 2, 2, .orange)
                // Right pixel lightning bolt
                px(40, 4 - dy, 4, 2, .yellow)
                px(38, 6 - dy, 4, 2, .yellow)
                px(40, 8 - dy, 4, 2, .yellow)
                px(38, 10 - dy, 2, 2, .orange)

            case .surprisedBang:
                let dy: CGFloat = phase ? 0 : 2
                px(5, 1 + dy, 2.5, 7, .orange)
                px(5, 10 + dy, 2.5, 2.5, .yellow)

            case .musicNotes:
                let dy: CGFloat = phase ? 0 : 2
                // Pixel eighth note pair (♫)
                px(6, 2 + dy, 10, 2, .cyan)
                px(6, 4 + dy, 2, 8, .cyan)
                px(14, 4 + dy, 2, 7, .yellow)
                px(3, 10 + dy, 5, 3, .cyan)
                px(11, 9 + dy, 5, 3, .yellow)

            case .quietShush:
                // Soft diminishing sound waves
                let alpha = phase ? 0.85 : 0.45
                px(3, 5, 2, 4, .white.opacity(alpha))
                px(7, 3, 2, 8, .cyan.opacity(alpha * 0.7))
                px(11, 5, 2, 4, .white.opacity(alpha * 0.45))

            case .sparkles:
                let yA: CGFloat = phase ? 1 : 3
                px(6, yA, 2, 6, .yellow)
                px(4, yA + 2, 6, 2, .yellow)
                px(12, phase ? 7 : 5, 2, 2, .cyan)

            case .speedLines:
                px(2, 2, phase ? 10 : 7, 1.5, .white.opacity(0.65))
                px(4, 6, phase ? 7 : 10, 1.5, .white.opacity(0.45))

            case .toy(let pet):
                switch pet {
                case .cat:
                    px(4, 4, 6, 6, .pink)
                    px(6, 6, 2, 2, .white.opacity(0.75))
                case .dog:
                    px(4, 4, 6, 6, Color(red: 0.78, green: 0.96, blue: 0.28))
                case .bunny:
                    px(5, 3, 4, 8, .orange)
                    px(5, 1, 4, 2, .green)
                case .bird:
                    px(4, 2, 2, 8, .yellow)
                    px(2, 8, 4, 3, .yellow)
                case .fish:
                    px(4, 2, 6, 6, .cyan.opacity(0.75))
                    px(6, 4, 2, 2, .white)
                case .redPanda:
                    px(4, 3, 6, 4, .green)
                    px(6, 7, 2, 4, Color(red: 0.4, green: 0.8, blue: 0.35))
                case .fox:
                    px(4, 4, 6, 6, .orange)
                    px(6, 2, 2, 2, .green)
                case .raccoon:
                    px(3, 5, 3, 3, .cyan)
                    px(8, 3, 3, 3, .cyan.opacity(0.7))
                case .otter:
                    px(3, 5, 8, 5, Color(red: 0.92, green: 0.84, blue: 0.72))
                    px(5, 6, 4, 2, .white)
                case .hamster:
                    px(5, 4, 4, 6, Color(red: 0.88, green: 0.80, blue: 0.56))
                    px(6, 5, 2, 4, Color(red: 0.32, green: 0.28, blue: 0.24))
                }

            case .treat(let pet):
                let color: Color = (pet == .bunny) ? .orange : ((pet == .redPanda) ? .green : Color(red: 0.96, green: 0.78, blue: 0.42))
                px(2, 4, 4, 4, color)
                px(7, phase ? 2 : 5, 3, 3, color.opacity(0.85))
            }
        }
    }
}
