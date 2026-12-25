import AppKit
import CoreGraphics
import Foundation
import SwiftUI

/// Pose frames for crisp, unmistakable 20x16 pixel-art pets designed for high readability on dark notch backgrounds.
enum PetSpritePose: String, Hashable {
    case idleA
    case idleB
    case walkA
    case walkB
    case action    // Species signature move
    case sleep     // Curled up tightly in a ball
    case stretch   // Lazy full-body wake stretch
    case duck      // Startled crouch / quiet settle
    case jump      // Joyful jump / pounce / catch / dance
}

enum PetEyeStyle: Hashable {
    case open
    case blink
    case happy
    case dizzy
    case wide
}

struct RGBA: Hashable {
    let r: UInt8
    let g: UInt8
    let b: UInt8
    let a: UInt8

    init(_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: UInt8 = 255) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    init(color: Color, alpha: UInt8 = 255) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? NSColor.white
        self.r = UInt8(round(max(0, min(1, ns.redComponent)) * 255))
        self.g = UInt8(round(max(0, min(1, ns.greenComponent)) * 255))
        self.b = UInt8(round(max(0, min(1, ns.blueComponent)) * 255))
        self.a = alpha
    }

    static let clear = RGBA(0, 0, 0, 0)
}

struct PetPixelPalette: Hashable {
    let primary: RGBA   // 'p' main bright coat / feathers / scales
    let dark: RGBA      // 'd' stripes, ears, mask, rings, socks (kept clearly visible on #000000!)
    let light: RGBA     // 'h' sunlit highlight fur
    let belly: RGBA     // 'b' bright cream / pure white muzzle, belly, tail tip, paws
    let eye: RGBA       // 'e' dark pupil
    let glint: RGBA     // 'w' crisp white eye glint / sclera / white accent
    let iris: RGBA      // 'g' bright eye iris / extra pop color (green for cat, amber, etc.)
    let nose: RGBA      // 'n' nose / bright orange beak
    let pink: RGBA      // 'k' rosy inner ear / tongue / cheek blush
    let accent: RGBA    // 'a' red collar, aqua water/bubbles, gold wingbar, bamboo, clam, seed

    static func palette(for pet: PetType, customHex: String?) -> PetPixelPalette {
        if let hex = customHex, !hex.isEmpty {
            let base = Color(hexString: hex)
            return PetPixelPalette(
                primary: RGBA(color: base),
                dark: RGBA(color: base.darkened(by: 0.34)),
                light: RGBA(color: base.lightened(by: 0.28)),
                belly: RGBA(color: base.lightened(by: 0.78)),
                eye: RGBA(18, 20, 28),
                glint: RGBA(255, 255, 255),
                iris: RGBA(120, 236, 150),
                nose: pet == .bird ? RGBA(255, 196, 36) : RGBA(250, 120, 148),
                pink: RGBA(255, 158, 184),
                accent: RGBA(110, 226, 255)
            )
        }

        switch pet {
        case .cat:
            // Classic Ginger Tabby: vivid orange, bold russet stripes, emerald eyes, white paws & chin
            return PetPixelPalette(
                primary: RGBA(252, 160, 62),
                dark: RGBA(194, 92, 26),
                light: RGBA(255, 204, 122),
                belly: RGBA(255, 246, 230),
                eye: RGBA(18, 22, 28),
                glint: RGBA(255, 255, 255),
                iris: RGBA(92, 224, 118),
                nose: RGBA(252, 120, 146),
                pink: RGBA(255, 174, 192),
                accent: RGBA(110, 224, 255)
            )

        case .dog:
            // Golden Retriever: warm honey gold, chestnut floppy ears, bright red collar, pink panting tongue
            return PetPixelPalette(
                primary: RGBA(246, 194, 92),
                dark: RGBA(182, 118, 42),
                light: RGBA(255, 228, 152),
                belly: RGBA(255, 246, 224),
                eye: RGBA(20, 18, 22),
                glint: RGBA(255, 255, 255),
                iris: RGBA(246, 194, 92),
                nose: RGBA(52, 42, 46),
                pink: RGBA(255, 102, 134),
                accent: RGBA(238, 62, 62) // bright red collar!
            )

        case .bunny:
            // Snow-White Bunny: bright pure white coat, cool lavender shading, bright pink tall ears & nose
            return PetPixelPalette(
                primary: RGBA(246, 246, 254),
                dark: RGBA(184, 188, 212),
                light: RGBA(255, 255, 255),
                belly: RGBA(255, 252, 255),
                eye: RGBA(26, 22, 38),
                glint: RGBA(255, 255, 255),
                iris: RGBA(246, 246, 254),
                nose: RGBA(255, 130, 166),
                pink: RGBA(255, 156, 190),
                accent: RGBA(255, 148, 48) // carrot orange
            )

        case .bird:
            // Vibrant Bluebird/Parrot: electric sky blue, cobalt wing, bright golden beak & crest, snowy tummy
            return PetPixelPalette(
                primary: RGBA(58, 186, 255),
                dark: RGBA(28, 106, 214),
                light: RGBA(148, 226, 255),
                belly: RGBA(244, 250, 255),
                eye: RGBA(16, 20, 30),
                glint: RGBA(255, 255, 255),
                iris: RGBA(58, 186, 255),
                nose: RGBA(255, 184, 24),   // bold orange-gold beak & feet!
                pink: RGBA(255, 144, 168),  // rosy cheek
                accent: RGBA(255, 228, 68)  // yellow parrot crest & wing highlight
            )

        case .fish:
            // Fancy Goldfish: fiery tangerine body, deep vermilion fins, bright white koi stripe, aqua bubbles
            return PetPixelPalette(
                primary: RGBA(255, 126, 38),
                dark: RGBA(224, 62, 26),
                light: RGBA(255, 202, 74),
                belly: RGBA(255, 248, 232),
                eye: RGBA(16, 20, 32),
                glint: RGBA(255, 255, 255),
                iris: RGBA(255, 255, 255),
                nose: RGBA(255, 158, 84),
                pink: RGBA(255, 138, 146),
                accent: RGBA(102, 234, 255) // crisp aqua bubbles!
            )

        case .redPanda:
            // Authentic Red Panda: rich rust-orange coat, dark espresso legs & tail bands, bright white face markings
            return PetPixelPalette(
                primary: RGBA(232, 92, 38),
                dark: RGBA(88, 44, 34),     // warm espresso clearly visible above #000000
                light: RGBA(255, 146, 78),
                belly: RGBA(254, 250, 242), // crisp white cheeks/muzzle/ears
                eye: RGBA(18, 16, 22),
                glint: RGBA(255, 255, 255),
                iris: RGBA(232, 92, 38),
                nose: RGBA(48, 36, 38),
                pink: RGBA(246, 136, 148),
                accent: RGBA(92, 218, 96)   // bamboo green
            )

        case .fox:
            // Fiery Red Fox: vibrant orange-red fur, slate-charcoal ear tips & socks, big pure-white tail tip & chest
            return PetPixelPalette(
                primary: RGBA(252, 108, 32),
                dark: RGBA(76, 62, 68),     // dark charcoal clearly readable on black
                light: RGBA(255, 164, 78),
                belly: RGBA(255, 254, 250), // bright white tail tip & chest
                eye: RGBA(18, 18, 24),
                glint: RGBA(255, 255, 255),
                iris: RGBA(255, 204, 72),   // amber fox eye glint
                nose: RGBA(44, 38, 44),
                pink: RGBA(255, 160, 174),
                accent: RGBA(255, 204, 82)
            )

        case .raccoon:
            // Bandit Raccoon: crisp silver-grey fur, stark white face/eyebrows, bold charcoal bandit mask & tail rings
            return PetPixelPalette(
                primary: RGBA(170, 178, 192),
                dark: RGBA(64, 68, 84),     // bandit charcoal distinct from pure black
                light: RGBA(214, 220, 232),
                belly: RGBA(248, 250, 255), // bright white mask-frame & muzzle
                eye: RGBA(16, 18, 26),
                glint: RGBA(255, 255, 255),
                iris: RGBA(248, 250, 255),
                nose: RGBA(46, 48, 60),
                pink: RGBA(244, 158, 174),
                accent: RGBA(104, 222, 255) // water drops when washing paws
            )

        case .otter:
            // River Otter: warm chestnut-brown sleek body, soft sand-cream round face & belly, aqua ripples
            return PetPixelPalette(
                primary: RGBA(168, 112, 74),
                dark: RGBA(112, 70, 44),
                light: RGBA(204, 152, 108),
                belly: RGBA(244, 224, 192),
                eye: RGBA(20, 16, 18),
                glint: RGBA(255, 255, 255),
                iris: RGBA(244, 224, 192),
                nose: RGBA(58, 40, 36),
                pink: RGBA(244, 146, 154),
                accent: RGBA(98, 222, 250)  // bright river water / clam pearl
            )

        case .hamster:
            // Chubby Golden Hamster: warm biscuit-gold puffball, big white rosy cheeks, pink ears/paws, striped seed
            return PetPixelPalette(
                primary: RGBA(244, 184, 102),
                dark: RGBA(196, 128, 56),
                light: RGBA(255, 222, 156),
                belly: RGBA(255, 250, 240),
                eye: RGBA(20, 18, 24),
                glint: RGBA(255, 255, 255),
                iris: RGBA(255, 250, 240),
                nose: RGBA(255, 128, 156),
                pink: RGBA(255, 158, 184),
                accent: RGBA(106, 98, 86)   // sunflower seed stripes
            )
        }
    }
}

/// High-definition 20x16 pixel-art sprite sheet cache rendered at exact integer multiples with `.interpolation(.none)`.
final class PetPixelSpriteCache {
    static let shared = PetPixelSpriteCache()
    static let width = 20
    static let height = 16

    private struct CacheKey: Hashable {
        let pet: PetType
        let pose: PetSpritePose
        let eyeStyle: PetEyeStyle
        let eyeDX: Int
        let eyeDY: Int
        let palette: PetPixelPalette
    }

    private var imageCache: [CacheKey: CGImage] = [:]
    private let lock = NSLock()

    func spriteImage(
        pet: PetType,
        pose: PetSpritePose,
        eyeStyle: PetEyeStyle,
        eyeDX: Int,
        eyeDY: Int,
        customColorHex: String?
    ) -> CGImage? {
        let clampedDX = max(-1, min(1, eyeDX))
        let clampedDY = max(-1, min(1, eyeDY))
        let palette = PetPixelPalette.palette(for: pet, customHex: customColorHex)
        let key = CacheKey(
            pet: pet,
            pose: pose,
            eyeStyle: eyeStyle,
            eyeDX: clampedDX,
            eyeDY: clampedDY,
            palette: palette
        )

        lock.lock()
        if let existing = imageCache[key] {
            lock.unlock()
            return existing
        }
        lock.unlock()

        let rows = Self.rows(for: pet, pose: pose)
        guard let cgImage = Self.rasterize(
            rows: rows,
            palette: palette,
            eyeStyle: eyeStyle,
            eyeDX: clampedDX,
            eyeDY: clampedDY
        ) else {
            return nil
        }

        lock.lock()
        if imageCache.count > 450 {
            imageCache.removeAll(keepingCapacity: true)
        }
        imageCache[key] = cgImage
        lock.unlock()

        return cgImage
    }

    // MARK: - Rasterizer (20x16 RGBA -> CGImage)

    private static func rasterize(
        rows: [String],
        palette: PetPixelPalette,
        eyeStyle: PetEyeStyle,
        eyeDX: Int,
        eyeDY: Int
    ) -> CGImage? {
        let w = width
        let h = height
        var grid = Array(repeating: Array(repeating: Character("."), count: w), count: h)

        for y in 0..<min(h, rows.count) {
            let chars = Array(rows[y])
            for x in 0..<min(w, chars.count) {
                grid[y][x] = chars[x]
            }
        }

        var pixels = [UInt8](repeating: 0, count: w * h * 4)

        func setPixel(_ x: Int, _ y: Int, _ c: RGBA) {
            guard x >= 0, x < w, y >= 0, y < h else { return }
            let idx = (y * w + x) * 4
            pixels[idx] = c.r
            pixels[idx + 1] = c.g
            pixels[idx + 2] = c.b
            pixels[idx + 3] = c.a
        }

        var eyeCoords: [(Int, Int)] = []

        for y in 0..<h {
            for x in 0..<w {
                switch grid[y][x] {
                case ".": continue
                case "p": setPixel(x, y, palette.primary)
                case "d": setPixel(x, y, palette.dark)
                case "h": setPixel(x, y, palette.light)
                case "b": setPixel(x, y, palette.belly)
                case "w": setPixel(x, y, palette.glint)
                case "g": setPixel(x, y, palette.iris)
                case "n": setPixel(x, y, palette.nose)
                case "k": setPixel(x, y, palette.pink)
                case "a": setPixel(x, y, palette.accent)
                case "e":
                    eyeCoords.append((x, y))
                    setPixel(x, y, palette.eye)
                default: continue
                }
            }
        }

        // Dynamic expressive eyes on top of the base pixel face
        for (ex, ey) in eyeCoords {
            switch eyeStyle {
            case .open:
                setPixel(ex, ey, palette.eye)
                // Keep subtle gaze shift only if neighboring pixel is face/glint
                if eyeDX > 0, ex + 1 < w, grid[ey][ex + 1] == "w" {
                    setPixel(ex, ey, palette.glint)
                    setPixel(ex + 1, ey, palette.eye)
                } else if eyeDX < 0, ex - 1 >= 0, grid[ey][ex - 1] == "w" {
                    setPixel(ex, ey, palette.glint)
                    setPixel(ex - 1, ey, palette.eye)
                }
            case .blink:
                setPixel(ex, ey, palette.dark)
                if ex - 1 >= 0, grid[ey][ex - 1] == "w" || grid[ey][ex - 1] == "g" {
                    setPixel(ex - 1, ey, palette.primary)
                }
                if ex + 1 < w, grid[ey][ex + 1] == "w" || grid[ey][ex + 1] == "g" {
                    setPixel(ex + 1, ey, palette.primary)
                }
            case .happy:
                setPixel(ex, ey, palette.dark)
                if ey - 1 >= 0 { setPixel(ex, ey - 1, palette.eye) }
                if ex - 1 >= 0, grid[ey][ex - 1] == "w" || grid[ey][ex - 1] == "g" {
                    setPixel(ex - 1, ey, palette.eye)
                }
            case .dizzy:
                setPixel(ex, ey, RGBA(255, 232, 86))
                if ex - 1 >= 0, grid[ey][ex - 1] != "." {
                    setPixel(ex - 1, ey, palette.eye)
                }
                if ey - 1 >= 0, grid[ey - 1][ex] != "." {
                    setPixel(ex, ey - 1, palette.eye)
                }
            case .wide:
                setPixel(ex, ey, palette.eye)
                if ey - 1 >= 0, grid[ey - 1][ex] != "." {
                    setPixel(ex, ey - 1, palette.glint)
                }
            }
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: w,
            height: h,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

    // MARK: - 10 Unmistakable 20x16 Pixel Art Sprite Sheets (No black outlines — crisp silhouette pop!)

    private static func rows(for pet: PetType, pose: PetSpritePose) -> [String] {
        switch pet {
        case .cat: return catSprites(pose)
        case .dog: return dogSprites(pose)
        case .bunny: return bunnySprites(pose)
        case .bird: return birdSprites(pose)
        case .fish: return fishSprites(pose)
        case .redPanda: return redPandaSprites(pose)
        case .fox: return foxSprites(pose)
        case .raccoon: return raccoonSprites(pose)
        case .otter: return otterSprites(pose)
        case .hamster: return hamsterSprites(pose)
        }
    }

    // =========================================================================
    // 1. CAT — Tall pointy ears, green eyes, tabby stripes, tall S-curved tail
    // =========================================================================
    private static func catSprites(_ pose: PetSpritePose) -> [String] {
        switch pose {
        case .idleA:
            return [
                "....................",
                "..dp.......p.....p..",
                ".dpp......pkp...pkp.",
                ".pp.......ppdp.pdpp.",
                "..pp......ppphphppp.",
                "..pp......pgeppgepp.",
                "...pp.....pbbbnbbpp.",
                "...pp....pppbbbbpp..",
                "....pp..ppdpdpdpbb..",
                "....ppppppppppppbb..",
                ".....ppdpdpdpdppbb..",
                ".....pppppppppppp...",
                "......pppppppppp....",
                "......pp..pp..pp....",
                "......pp..pp..pp....",
                "......bb..bb..bb...."
            ]
        case .idleB: // Tail flicks up high!
            return [
                "...dp...............",
                "..dpp......p.....p..",
                "..pp......pkp...pkp.",
                "...pp.....ppdp.pdpp.",
                "...pp.....ppphphppp.",
                "...pp.....pgeppgepp.",
                "...pp.....pbbbnbbpp.",
                "....pp...pppbbbbpp..",
                "....pp..ppdpdpdpbb..",
                "....ppppppppppppbb..",
                ".....ppdpdpdpdppbb..",
                ".....pppppppppppp...",
                "......pppppppppp....",
                "......pp..pp..pp....",
                "......pp..pp..pp....",
                "......bb..bb..bb...."
            ]
        case .walkA: // Creeping feline stride 1
            return [
                "....................",
                "............p.....p.",
                ".dp........pkp...pkp",
                "dpp........ppdp.pdpp",
                ".pp........ppphphppp",
                "..pp.......pgeppgepp",
                "...pp......pbbbnbbpp",
                "....pp....ppbbbbppp.",
                "....ppppppdpdpdpbb..",
                ".....pppppppppppbb..",
                ".....ppdpdpdpdppbb..",
                "......ppppppppppp...",
                ".....pp...pp...pp...",
                "....pp.....pp...pp..",
                "...bb.......bb...bb.",
                "...................."
            ]
        case .walkB: // Creeping feline stride 2
            return [
                "....................",
                "............p.....p.",
                "...dp......pkp...pkp",
                "..dpp......ppdp.pdpp",
                "..pp.......ppphphppp",
                "...pp......pgeppgepp",
                "....pp.....pbbbnbbpp",
                "....pp....ppbbbbppp.",
                ".....pppppdpdpdpbb..",
                ".....pppppppppppbb..",
                ".....ppdpdpdpdppbb..",
                "......ppppppppppp...",
                ".......pp..pp..pp...",
                ".......pp..pp..pp...",
                "......bb...bb..bb...",
                "...................."
            ]
        case .action: // Grooming white paw raised to cheek!
            return [
                "....................",
                "..........p.....p...",
                ".........pkp...pkp..",
                ".........ppdp.pdpp..",
                ".........ppphphppp..",
                "..dp.....pgeppgepp..",
                ".dpp.....pbbbnbbpp..",
                ".pp.....pppbbbbbb...",
                "..pp....ppdpbbbbbb..",
                "..pp...ppppppbbbb...",
                "...pp..ppdpdpppbb...",
                "...pp.pppppppppp....",
                "....pppppppppppp....",
                ".....pppppppppp.....",
                ".....bb....ppbb.....",
                "...................."
            ]
        case .sleep: // Curled up ginger tabby loaf
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                ".......p....p.......",
                ".....ppkppppkpp.....",
                "....ppdpdpdpdppp....",
                "...ppppppppppkppp...",
                "...ppdpdpppppbnpp...",
                "...ppppbbbbbbpppp...",
                "....ppdpdpdpdppp....",
                ".....pppppppppp.....",
                "...................."
            ]
        case .stretch: // Classic rump-high, paws-out cat stretch!
            return [
                "....................",
                "...dp...............",
                "..dpp...............",
                "..pp................",
                "...pp...............",
                "...ppdpp............",
                "....ppdpp.....p...p.",
                "....pppppp...pkp.pkp",
                ".....ppdppp..ppdpdpp",
                ".....pp..ppppgeppgep",
                ".....pp...ppppbbbnpp",
                "....pp.....pppbbbbp.",
                "....pp.......pppppp.",
                "....bb........bbbbbb",
                "....................",
                "...................."
            ]
        case .duck: // Flattened low & startled
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "...........p.....p..",
                ".dpp......pkp...pkp.",
                "..pp.....pppdpdpdpp.",
                "...pppppppgeppgeppp.",
                "....ppdpdpbbbbnbbpp.",
                "....ppppppppbbbbpp..",
                ".....ppppppppppbb...",
                ".....bb......bbbb...",
                "....................",
                "...................."
            ]
        case .jump: // Playful leap up!
            return [
                "............p.....p.",
                "...........pkp...pkp",
                "...........ppdp.pdpp",
                ".dp........ppphphppp",
                "dpp.......ppgeppgepp",
                ".pp.......ppbbbnbbpp",
                "..pp.....pppbbbbpp..",
                "...pppppppdpdpbbb...",
                "....ppppppppppbb.bb.",
                "....ppdpdpdppp....bb",
                "....pp.....pp.......",
                "...bb.......bb......",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        }
    }

    // =========================================================================
    // 2. DOG (Golden Retriever) — Real dog snout, floppy ear, red collar, tongue!
    // =========================================================================
    private static func dogSprites(_ pose: PetSpritePose) -> [String] {
        switch pose {
        case .idleA:
            return [
                "....................",
                "...........hhhh.....",
                "..........dppppp....",
                ".hp......ddppweppp..",
                "hpp......ddpppppbbn.",
                ".pp......ddpppppbbb.",
                "..pp.....ddpppppkp..",
                "...pp.....daaaaap...",
                "...ppppppppppabbb...",
                "....hppppppppabbb...",
                "....ppppppppppbb....",
                ".....pppppppppp.....",
                ".....pp..pp..pp.....",
                ".....pp..pp..pp.....",
                ".....bb..bb..bb.....",
                "...................."
            ]
        case .idleB: // Wagging tail up + panting tongue!
            return [
                "...hp...............",
                "..hpp......hhhh.....",
                "..pp......dppppp....",
                "...pp....ddppweppp..",
                "...pp....ddpppppbbn.",
                "...pp....ddpppppbbb.",
                "...pp....ddppppkkp..",
                "....pp....daaaakp...",
                "....pppppppppabbb...",
                "....hppppppppabbb...",
                "....ppppppppppbb....",
                ".....pppppppppp.....",
                ".....pp..pp..pp.....",
                ".....pp..pp..pp.....",
                ".....bb..bb..bb.....",
                "...................."
            ]
        case .walkA: // Playful retriever trot 1
            return [
                "....................",
                "............hhhh....",
                "hp.........dppppp...",
                "pp........ddppweppp.",
                ".pp.......ddpppppbbn",
                "..pp......ddpppppbbb",
                "...pp.....ddppppkkp.",
                "...ppppppppaaaaakp..",
                "....hppppppppabbb...",
                "....ppppppppppbb....",
                ".....pppppppppp.....",
                "....pp...pp...pp....",
                "...pp.....pp...pp...",
                "..bb.......bb...bb..",
                "....................",
                "...................."
            ]
        case .walkB: // Playful retriever trot 2
            return [
                "....................",
                "............hhhh....",
                "..hp.......dppppp...",
                "..pp......ddppweppp.",
                "..pp......ddpppppbbn",
                "...pp.....ddpppppbbb",
                "....pp....ddppppkkp.",
                "....pppppppaaaaakp..",
                "....hppppppppabbb...",
                "....ppppppppppbb....",
                ".....pppppppppp.....",
                "......pp..pp..pp....",
                "......pp..pp..pp....",
                ".....bb...bb..bb....",
                "....................",
                "...................."
            ]
        case .action: // Sitting happily & panting with pink tongue!
            return [
                "....................",
                ".........hhhh.......",
                "........dppppp......",
                ".......ddppweppp....",
                ".......ddpppppbbn...",
                ".......ddpppppbbb...",
                ".......ddppppkkp....",
                "........daaaakp.....",
                "........pppabbb.....",
                ".hp....pppppabbb....",
                "hpp...pppppppbb.....",
                ".pp..ppppppppp......",
                "..pppppppppppp......",
                "...pppppppppp.......",
                "....bb....ppbb......",
                "...................."
            ]
        case .sleep: // Curled golden pup
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "......hhhhhhh.......",
                "....hpppppppddp.....",
                "...ppppppppppddp....",
                "...hppppppppbbbn....",
                "...ppppbbbbbbbbp....",
                "....pppaaaapppp.....",
                ".....ppppppppp......",
                "....................",
                "...................."
            ]
        case .stretch: // Play bow stretch!
            return [
                "....................",
                "..hp................",
                ".hpp................",
                "..pp................",
                "...ppp..............",
                "...pppp.....hhhh....",
                "....ppppp..dppppp...",
                "....pp..ppddppweppp.",
                "....pp...pppaaappbbn",
                "....pp....pppabbbbb.",
                "...pp......ppppbbb..",
                "...bb.......bbbbbb..",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .duck:
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "...........hhhh.....",
                "..........dppppp....",
                ".hpp.....ddppweppp..",
                "..ppppppppppppppbbn.",
                "...ppppppppaaaabbb..",
                "....ppppppppppbbb...",
                ".....ppppppppppp....",
                ".....bb......bbb....",
                "....................",
                "....................",
                "...................."
            ]
        case .jump: // Joyful golden jump!
            return [
                "............hhhh....",
                "...........dppppp...",
                "hp........ddppweppp.",
                "pp........ddpppppbbn",
                ".pp.......ddpppppbbb",
                "..pp.....ppaaaaakkp.",
                "...ppppppppppabbbb..",
                "....hppppppppbb.bb..",
                "....ppppppppp....bb.",
                "...pp.....pp........",
                "..bb.......bb.......",
                "....................",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        }
    }

    // =========================================================================
    // 3. BUNNY — HUGE tall white ears with pink centers, fluffy cotton tail!
    // =========================================================================
    private static func bunnySprites(_ pose: PetSpritePose) -> [String] {
        switch pose {
        case .idleA:
            return [
                "...........pp..pp...",
                "..........pkp.pkp...",
                "..........pkp.pkp...",
                "..........pkp.pkp...",
                "..........pkp.pkp...",
                "..........ppppppp...",
                ".........phppppppp..",
                ".........ppweppwep..",
                ".........ppppppkkn..",
                "....pppp.pppppbbbb..",
                "..bbpppppppppbbbb...",
                "..bbppppppppppbbb...",
                "...ppppppppppppp....",
                "....ppdppppppppp....",
                "....pppppp...ppp....",
                "...................."
            ]
        case .idleB: // Long ear twitch!
            return [
                "..........pp....pp..",
                ".........pkp...pkp..",
                "..........pkp..pkp..",
                "..........pkp.pkp...",
                "..........pkp.pkp...",
                "..........ppppppp...",
                ".........phppppppp..",
                ".........ppweppwep..",
                ".........ppppppkkn..",
                "....pppp.pppppbbbb..",
                "..bbpppppppppbbbb...",
                "..bbppppppppppbbb...",
                "...ppppppppppppp....",
                "....ppdppppppppp....",
                "....pppppp...ppp....",
                "...................."
            ]
        case .walkA: // Mid-air bunny hop!
            return [
                "...........pp..pp...",
                "..........pkp.pkp...",
                "..........pkp.pkp...",
                "..........pkp.pkp...",
                "..........ppppppp...",
                ".........phppppppp..",
                ".........ppweppwep..",
                "...pppp..ppppppkkn..",
                ".bbppppppppppbbbb...",
                ".bbppppppppppppp....",
                "..ppppdpppp..ppp....",
                "...ppp........ppp...",
                "..ppp...............",
                "....................",
                "....................",
                "...................."
            ]
        case .walkB: // Hop landing
            return [
                "....................",
                "..........pp..pp....",
                ".........pkp.pkp....",
                ".........pkp.pkp....",
                "..........pkp.pkp...",
                "..........ppppppp...",
                ".........phppppppp..",
                "...pppp..ppweppwep..",
                ".bbppppppppppppkkn..",
                ".bbppppppppppbbbb...",
                "..ppppppppppppbbb...",
                "...ppppppppppppp....",
                "....ppdppppppppp....",
                "....pppppp..pppp....",
                "....................",
                "...................."
            ]
        case .action: // Thumping big hind foot & holding carrot!
            return [
                "..........pp..pp....",
                ".........pkp.pkp....",
                ".........pkp.pkp....",
                ".........pkp.pkp....",
                ".........pkp.pkp....",
                ".........ppppppp....",
                "........phppppppp...",
                "........ppweppwep...",
                "........ppppppkkn...",
                "...ppp..pppppbbba...",
                "..bbppppppppppbaa...",
                "..bbppppppppppba....",
                "...pppppppppppp.....",
                "...ppdpppppppp......",
                "..ppppppp..ppp......",
                "...................."
            ]
        case .sleep: // Cozy bunny loaf with pink ears folded back
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "......ppppppppp.....",
                "....ppkkkppppppp....",
                "...pppppppppppppp...",
                "..bbppppppppppkkn...",
                "..bbppppppppppbbb...",
                "...ppppppppppppp....",
                "....ppppppppppp.....",
                "....................",
                "...................."
            ]
        case .stretch:
            return [
                "....................",
                "....................",
                "....................",
                "..........ppppp.....",
                ".........pkkkkpp....",
                "...pppp...ppppppp...",
                ".bbppppppphppppppp..",
                ".bbppppppppweppwep..",
                "..pppppppppppppkkn..",
                "...ppdppppppbbbbpp..",
                "..pppppp.....ppppp..",
                "....................",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .duck: // Ears flattened back low
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                ".......pppppppp.....",
                ".....ppkkkppppppp...",
                "..bbppppphpppppppp..",
                "..bbppppppweppwepn..",
                "...ppppppppppppkkp..",
                "....ppppppppppppp...",
                "....pppppp...pppp...",
                "....................",
                "....................",
                "...................."
            ]
        case .jump: // Binky joy leap!
            return [
                "..........pp..pp....",
                ".........pkp.pkp....",
                ".........pkp.pkp....",
                "..........ppppppp...",
                ".........phppppppp..",
                "...pppp..ppweppwep..",
                ".bbppppppppppppkkn..",
                ".bbppppppppppbbbb...",
                "..ppppdpppp...ppp...",
                "..pppppp............",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        }
    }

    // =========================================================================
    // 4. BIRD (Bluebird/Parrot) — Golden crest & beak, cobalt wing, blue tail!
    // =========================================================================
    private static func birdSprites(_ pose: PetSpritePose) -> [String] {
        switch pose {
        case .idleA:
            return [
                "....................",
                "...........aa.......",
                "..........appp......",
                ".........phpppp.....",
                "........pppweppp....",
                "........ppppppnnn...",
                ".......ppppkppnn....",
                "......pppddppbbp....",
                ".....pppdaappbbp....",
                "....dppppdddppbb....",
                "...dppppppppppbb....",
                "..ddpp..ppppppp.....",
                ".ddp.....n...n......",
                ".........n...n......",
                "........nnn.nnn.....",
                "...................."
            ]
        case .idleB: // Cute head tilt forward
            return [
                "....................",
                "............aa......",
                "...........appp.....",
                "..........phpppp....",
                ".........pppweppp...",
                ".........ppppppnnn..",
                "........ppppkppnn...",
                "......pppddppbbp....",
                ".....pppdaappbbp....",
                "...dppppddddppbb....",
                "..ddppppppppppbb....",
                "..dd....ppppppp.....",
                ".........n...n......",
                ".........n...n......",
                "........nnn.nnn.....",
                "...................."
            ]
        case .walkA: // Perched hop up!
            return [
                "...........aa.......",
                "..........appp......",
                ".........phpppp.....",
                "........pppweppp....",
                "....dd..ppppppnnn...",
                "...dddaapppkppnn....",
                "....ddddppppbbbp....",
                "....dppppppppbbp....",
                "...dpp..ppppppp.....",
                "..dd.....n...n......",
                "........nnn.nnn.....",
                "....................",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .walkB:
            return [
                "....................",
                "...........aa.......",
                "..........appp......",
                ".........phpppp.....",
                "........pppweppp....",
                "........ppppppnnn...",
                ".......ppppkppnn....",
                "......pppddppbbp....",
                ".....pppdaappbbp....",
                "....dppppdddppbb....",
                "...dppppppppppbb....",
                "..ddpp..ppppppp.....",
                ".........n....n.....",
                ".........n....n.....",
                "........nnn..nnn....",
                "...................."
            ]
        case .action: // Fluttering outstretched cobalt & gold wings!
            return [
                "...ddd......aa......",
                "..ddadd....appp.....",
                "..ddddpp..phpppp....",
                "...dddpp.pppweppp...",
                "....ddppppppppnnnn..",
                ".....ppppppkpppnn...",
                ".....ppppppppbbbp...",
                "....dppppppppbbbp...",
                "...dpp..ppppppbb....",
                "..ddp....pppppp.....",
                ".........n...n......",
                "........nnn.nnn.....",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .sleep: // Puffed-up perched sleeping bird
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                ".........apppp......",
                ".......phpppppp.....",
                "......pppppppppnn...",
                ".....pppddppbbbbp...",
                "....dppdaappbbbb....",
                "...ddpppdddppppp....",
                "....d....pppppp.....",
                ".........n...n......",
                "........nnn.nnn.....",
                "...................."
            ]
        case .stretch: // Wing stretch out back
            return [
                "....................",
                "...........aa.......",
                "..........appp......",
                ".........phpppp.....",
                "........pppweppp....",
                "........ppppppnnn...",
                "......pppppkppnn....",
                "...ddddpppppbbbp....",
                "..ddaaddppppbbbp....",
                ".ddddddppppppbb.....",
                "..dddd..ppppppp.....",
                ".........n...n......",
                ".........n...n......",
                "........nnn.nnn.....",
                "....................",
                "...................."
            ]
        case .duck:
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "...........aa.......",
                ".........appppp.....",
                ".......phppppppp....",
                "......ppppwepppnnn..",
                ".....pppddppbbbpn...",
                "....dppdaappbbbb....",
                "...ddpppdddppppp....",
                ".........nnn.nnn....",
                "....................",
                "....................",
                "...................."
            ]
        case .jump: // Wing-flap joy hover!
            return [
                "..ddd.......aa......",
                ".ddadd.....appp.....",
                ".ddddpp...phpppp....",
                "..dddpp..pppweppp...",
                "...ddpppppppppnnnn..",
                "....pppppppkpppnn...",
                "....pppppppppbbbp...",
                "...dpppppppppbbb....",
                "..ddp...ppppppp.....",
                ".........n...n......",
                "........nnn.nnn.....",
                "....................",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        }
    }

    // =========================================================================
    // 5. FISH (Goldfish/Betta) — Big veil tail fan, koi stripe, bright bubbles!
    // =========================================================================
    private static func fishSprites(_ pose: PetSpritePose) -> [String] {
        switch pose {
        case .idleA:
            return [
                "....................",
                "........hhhh........",
                ".......hdddh........",
                ".ddd...hdppd........",
                "ddhhd..pppppppp.....",
                "ddppd.pphppbbppppp..",
                ".dppdpppppbbppweppp.",
                "..dpppppppbbppweppp.",
                ".dppdpppppbbppppppn.",
                "ddppd.pppppppbbpppp.",
                "ddhhd..ppppdddpppp..",
                ".ddd....hhdddhppp...",
                ".........hhhh.......",
                "....................",
                "....................",
                "...................."
            ]
        case .idleB:
            return [
                "....................",
                ".......hhhh.........",
                "......hdddh.........",
                "..ddd.hdppd.........",
                ".ddhhdppppppppp.....",
                ".ddppdpphppbbppppp..",
                "..dpppppppbbppweppp.",
                "..dpppppppbbppweppp.",
                "..dpppppppbbppppppn.",
                ".ddppdpppppppbbpppp.",
                ".ddhhd.ppppdddpppp..",
                "..ddd...hhdddhppp...",
                ".........hhhh.......",
                "....................",
                "....................",
                "...................."
            ]
        case .walkA: // Flowing swim wave up
            return [
                ".......hhhh.........",
                "ddd...hdddh.........",
                "dhhd..hdppd.........",
                "dppd.pppppppppp.....",
                ".dppdpphppbbpppppp..",
                "..dpppppppbbppweppp.",
                "..dpppppppbbppweppp.",
                ".ddpdpppppbbppppppn.",
                "ddhhd.pppppppbbpppp.",
                ".ddd...ppppdddpppp..",
                "........hhdddhppp...",
                ".........hhhh.......",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .walkB: // Flowing swim wave down
            return [
                "....................",
                "....................",
                "........hhhh........",
                ".......hdddh........",
                "..ddd..hdppd........",
                ".ddhhdppppppppp.....",
                "..dppdpphppbbppppp..",
                "..dpppppppbbppweppp.",
                ".dppdpppppbbppweppp.",
                "dppd.pppppbbppppppn.",
                "dhhd..pppppppbbpppp.",
                "ddd....ppppdddpppp..",
                "........hhdddhppp...",
                ".........hhhh.......",
                "....................",
                "...................."
            ]
        case .action: // Fanning big veil tail & blowing bright cyan bubbles!
            return [
                ".................aa.",
                ".......hhhh.....a..a",
                "dddd..hdddh......aa.",
                "dhhdd.hdppd.........",
                "dppddppppppppp......",
                ".dppdpphppbbppp..aa.",
                "..dpppppppbbweppp...",
                ".dppppppppbbweppp...",
                "dppddpppppbbpppn.a..",
                "dhhdd.ppppppbbpp....",
                "dddd...pppdddppp....",
                ".......hhdddhpp.....",
                "........hhhh........",
                "....................",
                "....................",
                "...................."
            ]
        case .sleep: // Resting softly low
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "........hhhh........",
                "..ddd..hdppd........",
                ".ddhhdpppppppppp....",
                ".ddppdpphppbbppppp..",
                "..dpppppppbbppppppn.",
                ".ddhhdpppppppbbpppp.",
                "..ddd..ppppdddpppp..",
                ".........hhhhhh.....",
                "....................",
                "...................."
            ]
        case .stretch: // Full fin flare!
            return [
                ".......hhhhhh.......",
                "dddd..hdddddh.......",
                "dhhdd.hdppppd.......",
                "dppdddppppppppp.....",
                ".dpppdpphppbbppppp..",
                "..dpppppppbbppweppp.",
                ".dppppppppbbppweppp.",
                "dppdddppppbbppppppn.",
                "dhhdd.pppppppbbpppp.",
                "dddd...ppppdddpppp..",
                ".......hdddddhppp...",
                "........hhhhhh......",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .duck:
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "........hhhhh.......",
                ".dddd..pppppppppp...",
                "ddppd.pphppbbppppp..",
                ".dppdpppppbbppweppp.",
                "ddppd.ppppbbppppppn.",
                ".dddd..pppppppbbppp.",
                "........ppppdddppp..",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .jump: // Leaping splash with bubbles!
            return [
                ".......hhhh......aa.",
                "ddd...hdddh......aa.",
                "dhhd..hdppd.........",
                "dppd.pppppppppp.....",
                ".dppdpphppbbppppp...",
                "..dpppppppbbppweppp.",
                ".dppdpppppbbppppppn.",
                "dhhd..pppppppbbpppp.",
                ".ddd...ppppdddpppp..",
                "........hhdddhppp...",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        }
    }

    // =========================================================================
    // 6. RED PANDA — Bushy ringed tail, white ears/cheeks, stands on hind legs!
    // =========================================================================
    private static func redPandaSprites(_ pose: PetSpritePose) -> [String] {
        switch pose {
        case .idleA:
            return [
                "....................",
                "...........bb...bb..",
                "..........bpppppbb..",
                "..........phpppphp..",
                ".........pbweppewbp.",
                ".ppp.....pbbbbbnbbp.",
                "pdpdp....ppbbbbbppp.",
                "pdpdppppp.pppppppp..",
                ".pdpdppppppppppppp..",
                "..ppppppddddddddp...",
                "....ppppddddddddp...",
                "....pppdddddddddp...",
                "....ddd..dd...ddd...",
                "....ddd..dd...ddd...",
                "....ddd..dd...ddd...",
                "...................."
            ]
        case .idleB: // Bushy ringed tail swishes up!
            return [
                "....................",
                "...........bb...bb..",
                "..ppp.....bpppppbb..",
                ".pdpdp....phpppphp..",
                "pdpdpd...pbweppewbp.",
                ".pdpdp...pbbbbbnbbp.",
                "..pdpdpp..ppbbbbbpp.",
                "...ppppppppppppppp..",
                "....ppppddddddddpp..",
                "....ppppddddddddp...",
                "....pppdddddddddp...",
                "....ddd..dd...ddd...",
                "....ddd..dd...ddd...",
                "....ddd..dd...ddd...",
                "....................",
                "...................."
            ]
        case .walkA: // Cute waddle 1
            return [
                "....................",
                "............bb...bb.",
                "...........bpppppbb.",
                "...........phpppphp.",
                "ppp.......pbweppewbp",
                "dpdp......pbbbbbnbbp",
                "pdpdppppp.ppbbbbbppp",
                ".pdpdpppppppppppppp.",
                "..ppppppddddddddpp..",
                "....ppppddddddddp...",
                "....pppdddddddddp...",
                "...ddd...ddd...ddd..",
                "..ddd.....ddd...ddd.",
                "....................",
                "....................",
                "...................."
            ]
        case .walkB: // Cute waddle 2
            return [
                "....................",
                "............bb...bb.",
                "...........bpppppbb.",
                "...........phpppphp.",
                ".ppp......pbweppewbp",
                ".dpdp.....pbbbbbnbbp",
                ".pdpdpppp.ppbbbbbppp",
                "..pdpdppppppppppppp.",
                "...pppppddddddddpp..",
                "....ppppddddddddp...",
                "....pppdddddddddp...",
                ".....ddd..ddd..ddd..",
                ".....ddd..ddd..ddd..",
                "....................",
                "....................",
                "...................."
            ]
        case .action: // Iconic Red Panda STANDING TALL ON HIND LEGS with paws raised!
            return [
                "........bb...bb.....",
                ".......bpppppbb.....",
                ".......phpppphp.....",
                "......pbweppewbp....",
                "...dd.pbbbbbnbbp.dd.",
                "..ddp..ppbbbbpp..pdd",
                "...ddppppppppppppdd.",
                ".....pppddddddppp...",
                ".....pppddddddppp...",
                ".ppp.pppddddddppp...",
                "pdpdppppddddddppp...",
                "pdpdpdppddddddppp...",
                ".pdpdp..ddd..ddd....",
                "..ppp...ddd..ddd....",
                "........ddd..ddd....",
                "...................."
            ]
        case .sleep: // Curled with bushy ringed tail across face
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                ".......bb....bb.....",
                ".....bbppppppbb.....",
                "....pppppppppppp....",
                "...pppbbbbbbbbppp...",
                "...pdpdpdpdpdpdpp...",
                "...pdpdpdpdpdpdpp...",
                "....pppppppppppp....",
                "....................",
                "....................",
                "...................."
            ]
        case .stretch:
            return [
                "....................",
                "..ppp...............",
                ".pdpdp..............",
                "..pdpdp.............",
                "...pppppp....bb..bb.",
                "....pppppp..bppppbb.",
                "....ppddppp.pbwepbnp",
                "....ddd.ppppppbbbbp.",
                "....ddd..pppddddppp.",
                "...ddd....ddddddddd.",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .duck:
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "...........bb...bb..",
                "..........bpppppbb..",
                ".ppp.....pbweppewbp.",
                "pdpdpppppppbbbbnbbp.",
                ".pdpdpppddddddddpp..",
                "..ppppppddddddddp...",
                "....ddd.......ddd...",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .jump: // Playful standing hop!
            return [
                "........bb...bb.....",
                ".......bpppppbb.....",
                ".......phpppphp.....",
                "...dd.pbweppewbp.dd.",
                "..ddp.pbbbbbnbbp.pdd",
                "...ddppppbbbbppppdd.",
                ".....pppddddddppp...",
                ".ppp.pppddddddppp...",
                "pdpdppppddddddppp...",
                ".pdpdp..ddd..ddd....",
                "........ddd..ddd....",
                "....................",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        }
    }

    // =========================================================================
    // 7. FOX — Big dark-tipped ears, sharp snout, huge white-tipped bushy tail!
    // =========================================================================
    private static func foxSprites(_ pose: PetSpritePose) -> [String] {
        switch pose {
        case .idleA:
            return [
                "....................",
                "...........dd...dd..",
                "..........dkp..dkp..",
                "..........pppppppp..",
                ".bbb......phpppppp..",
                "bbppp....ppweppwepp.",
                "bbpppp...ppppppbbbbn",
                ".ppppppppppppbbbbbb.",
                "..pppppppppppbbbb...",
                "...ppppppppppbbb....",
                "....ppppppppppbb....",
                "....ppppppppppp.....",
                "....dd...pp..dd.....",
                "....dd...pp..dd.....",
                "....dd...dd..dd.....",
                "...................."
            ]
        case .idleB: // Bushy white-tipped tail lifted high!
            return [
                "..bbb...............",
                ".bbppp.....dd...dd..",
                ".bbppp....dkp..dkp..",
                "..ppppp...pppppppp..",
                "...ppppp..phpppppp..",
                "...ppppp.ppweppwepp.",
                "....ppppp.pppppbbbn.",
                "....pppppppppbbbbbb.",
                "....pppppppppbbbb...",
                ".....ppppppppbbb....",
                ".....pppppppppbb....",
                ".....pppppppppp.....",
                ".....dd..pp..dd.....",
                ".....dd..pp..dd.....",
                ".....dd..dd..dd.....",
                "...................."
            ]
        case .walkA: // Sleek fox trot 1
            return [
                "....................",
                "............dd...dd.",
                "...........dkp..dkp.",
                "bbb........pppppppp.",
                "bppp......phpppppp..",
                "bpppp....ppweppwepp.",
                ".ppppppppppppppbbbn.",
                "..pppppppppppbbbbbb.",
                "...ppppppppppbbbb...",
                "....pppppppppppp....",
                "....ppppppppppp.....",
                "...dd...dd...dd.....",
                "..dd.....dd...dd....",
                ".dd.......dd...dd...",
                "....................",
                "...................."
            ]
        case .walkB:
            return [
                "....................",
                "............dd...dd.",
                "...........dkp..dkp.",
                "..bbb......pppppppp.",
                ".bbppp....phpppppp..",
                ".bbpppp..ppweppwepp.",
                "..pppppppppppppbbbn.",
                "...ppppppppppbbbbbb.",
                "...ppppppppppbbbb...",
                "....pppppppppppp....",
                "....ppppppppppp.....",
                ".....dd..dd..dd.....",
                ".....dd..dd..dd.....",
                ".....dd..dd..dd.....",
                "....................",
                "...................."
            ]
        case .action: // Iconic Fox diving/leaping pounce with white-tipped tail high!
            return [
                "..bbb...............",
                ".bbppp..............",
                ".bbppp......dd...dd.",
                "..ppppp....dkp..dkp.",
                "...ppppp...phpppppp.",
                "....pppppppweppwepp.",
                ".....ppppppppppbbbn.",
                ".....ppppppppbbbbbb.",
                ".....ppppppbbbb.....",
                "....dd...pppp..dd...",
                "...dd...........dd..",
                "..dd................",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .sleep: // Famous curled fox ball with fluffy white tail tip!
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                ".......dd....dd.....",
                ".....ppppppppppp....",
                "....phppppppppppp...",
                "...ppppppppppppppp..",
                "...pppppbbbbbbbppp..",
                "...ppppbbbbbbppppp..",
                "....ppppppppppppp...",
                "....................",
                "....................",
                "...................."
            ]
        case .stretch:
            return [
                "....................",
                "..bbb...............",
                ".bbppp..............",
                "..ppppp.............",
                "...ppppp.....dd..dd.",
                "....pppppp..dkp.dkp.",
                "....dd.ppppppwepppnp",
                "....dd..ppppppbbbbp.",
                "...dd....ppppbbbb...",
                "...dd......dddddd...",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .duck:
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "...........dd...dd..",
                "..........dkp..dkp..",
                "bbb......phppppppp..",
                "bppppppppppweppwepp.",
                "bppppppppppppppbbbn.",
                ".ppppppppppppbbbbbb.",
                "..ppppppppppppbbb...",
                "...dd........ddd....",
                "....................",
                "....................",
                "...................."
            ]
        case .jump: // High fox pounce!
            return [
                "............dd...dd.",
                "...........dkp..dkp.",
                "bbb.......phppppppp.",
                "bppp......ppweppwepp",
                "bpppp....ppppppbbbn.",
                ".ppppppppppppbbbbbb.",
                "..pppppppppppbbb.dd.",
                "...ppppppppp......dd",
                "..dd.....dd.........",
                ".dd.......dd........",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        }
    }

    // =========================================================================
    // 8. RACCOON — Bold white/charcoal bandit eye-mask, ringed tail, paw wash!
    // =========================================================================
    private static func raccoonSprites(_ pose: PetSpritePose) -> [String] {
        switch pose {
        case .idleA:
            return [
                "....................",
                "...........bp...bp..",
                "..........pppppppp..",
                ".........pbbppppbbp.",
                ".........ddweppwedd.",
                ".pdp.....dddbbbbddd.",
                "dpdpd....pppbbnbbpp.",
                "dpdpdpppp.ppbbbbpp..",
                ".dpdpdpppppppppppp..",
                "..pppppppphpppppp...",
                "....ppppppppppppp...",
                "....pppppppppppp....",
                "....dd...pp..dd.....",
                "....dd...pp..dd.....",
                "....dd...dd..dd.....",
                "...................."
            ]
        case .idleB: // Ringed tail swish!
            return [
                "....................",
                "...........bp...bp..",
                "..pdp.....pppppppp..",
                ".dpdpd...pbbppppbbp.",
                "dpdpdp...ddweppwedd.",
                ".dpdpd...dddbbbbddd.",
                "..dpdpp..pppbbnbbpp.",
                "...pppppppppbbbbpp..",
                "....ppppppphpppppp..",
                "....ppppppppppppp...",
                "....pppppppppppp....",
                "....dd...pp..dd.....",
                "....dd...pp..dd.....",
                "....dd...dd..dd.....",
                "....................",
                "...................."
            ]
        case .walkA: // Scuttling waddle 1
            return [
                "....................",
                "............bp...bp.",
                "...........pppppppp.",
                "..........pbbppppbbp",
                "pdp.......ddweppwedd",
                "dpdp......dddbbbbddd",
                "dpdpdpppp.pppbbnbbpp",
                ".dpdpdppppppbbbbppp.",
                "..pppppppphppppppp..",
                "....ppppppppppppp...",
                "....pppppppppppp....",
                "...dd...dd...dd.....",
                "..dd.....dd...dd....",
                "....................",
                "....................",
                "...................."
            ]
        case .walkB:
            return [
                "....................",
                "............bp...bp.",
                "...........pppppppp.",
                "..........pbbppppbbp",
                ".pdp......ddweppwedd",
                ".dpdp.....dddbbbbddd",
                ".dpdpdppp.pppbbnbbpp",
                "..dpdpdpppppbbbbppp.",
                "...ppppppphppppppp..",
                "....ppppppppppppp...",
                "....pppppppppppp....",
                ".....dd..dd..dd.....",
                ".....dd..dd..dd.....",
                "....................",
                "....................",
                "...................."
            ]
        case .action: // Sitting upright washing paws with aqua water drops!
            return [
                "........bp...bp.....",
                ".......pppppppp.....",
                "......pbbppppbbp....",
                "......ddweppwedd....",
                "......dddbbbbddd....",
                "......pppbbnbbpp..a.",
                ".....ppppbbbbpppp...",
                "....ppppppdddddpp.a.",
                ".pdp.pppphdddddpp...",
                "dpdpdppppppppppp....",
                "dpdpdpppppppppp.....",
                ".dpdpd..pppppp......",
                "..ppp...dd..dd......",
                "........dd..dd......",
                "....................",
                "...................."
            ]
        case .sleep: // Curled up bandit with striped tail
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                ".......bp....bp.....",
                ".....ppppppppppp....",
                "....pbbppppppbbpp...",
                "...ppddbbbbbbddpp...",
                "...dpdpdpdpdpdpdp...",
                "...dpdpdpdpdpdpdp...",
                "....pppppppppppp....",
                "....................",
                "....................",
                "...................."
            ]
        case .stretch:
            return [
                "....................",
                "..pdp...............",
                ".dpdpd..............",
                "..dpdpd.............",
                "...pppppp....bp..bp.",
                "....pppppp..ppppppp.",
                "....dd.ppppddwepddnp",
                "....dd..ppppppbbbbp.",
                "...dd....ppppppppp..",
                "...dd......ddddddd..",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .duck:
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "...........bp...bp..",
                "..........pppppppp..",
                ".pdp.....pbbppppbbp.",
                "dpdpdppppddweppwedd.",
                ".dpdpdpppdddbbbbddd.",
                "..ppppppppppbbnbbpp.",
                "....dd.........ddd..",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .jump:
            return [
                "...........bp...bp..",
                "..........pppppppp..",
                "pdp......pbbppppbbp.",
                "dpdp.....ddweppwedd.",
                "dpdpdppp.dddbbbbddd.",
                ".dpdpdppppppbbnbbpp.",
                "..pppppppppbbbb..dd.",
                "...ppppppppp......dd",
                "..dd.....dd.........",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        }
    }

    // =========================================================================
    // 9. OTTER — Long streamlined body, pale cream whiskered face, back float!
    // =========================================================================
    private static func otterSprites(_ pose: PetSpritePose) -> [String] {
        switch pose {
        case .idleA:
            return [
                "....................",
                "....................",
                "............d...d...",
                "............pppppp..",
                "...........phpppppp.",
                "...........ppwepwep.",
                "...........ppbbbnbb.",
                "..........pppbbbbbp.",
                ".ddpp.....ppppbbbbp.",
                "ddppppppppppppbbbb..",
                ".ddpppppppppppbbbb..",
                "..ppppppppppppbbb...",
                "....ppppppppppppp...",
                "....dd...dd...dd....",
                "....ddd..ddd..ddd...",
                "...................."
            ]
        case .idleB:
            return [
                "....................",
                "....................",
                "....................",
                ".............pppp...",
                "............phpppp..",
                "...........ppwepwep.",
                "ddp........ppbbbbnp.",
                "dppp......pppbbbbbp.",
                ".dpppp....ppppbbbbp.",
                "..ppppppppppppbbbb..",
                "..ppppppppppppbbbb..",
                "...pppppppppppbbb...",
                "....ppppppppppppp...",
                "....dd...dd...dd....",
                "....ddd..ddd..ddd...",
                "...................."
            ]
        case .walkA: // Rolling streamlined waddle 1
            return [
                "....................",
                "....................",
                ".............pppp...",
                "............phpppp..",
                "...........ppwepwep.",
                ".....ddpp..ppbbbbnp.",
                "..dddppppppppbbbbbp.",
                ".ddpppppppppppbbbb..",
                "..ppppppppppppbbbb..",
                "...pppppppppppbbb...",
                "...dd....dd....dd...",
                "..ddd.....ddd...ddd.",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .walkB:
            return [
                "....................",
                "....................",
                "....................",
                ".............pppp...",
                "............phpppp..",
                "...........ppwepwep.",
                "ddp........ppbbbbnp.",
                "dppppppppppppbbbbbp.",
                ".ddpppppppppppbbbb..",
                "..ppppppppppppbbbb..",
                "...pppppppppppbbb...",
                ".....dd..dd...dd....",
                ".....ddd.ddd..ddd...",
                "....................",
                "....................",
                "...................."
            ]
        case .action: // Iconic Otter FLOATING ON ITS BACK holding a clam on aqua water!
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                ".........bb.........",
                "........bkkb...pppp.",
                "...dd...dddd..phpppp",
                "..dpp..ppbbpp.pwepwp",
                ".dppppppbbbbpppbbbnp",
                ".dpppppppbbbbppbbbp.",
                "..pppppppppppppppp..",
                "aaa.pppppppppppp.aaa",
                ".aaaaa..aaaaa..aaaa.",
                "....................",
                "....................",
                "...................."
            ]
        case .sleep: // Curled otter nap
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "......ppppppppp.....",
                "....phppppppppppp...",
                "...ppppppppppbbbb...",
                "...ddppppppppbbnp...",
                "...ddppbbbbbbbbpp...",
                "....pppppppppppp....",
                "....................",
                "....................",
                "...................."
            ]
        case .stretch: // Extra long streamlined otter stretch!
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "..............pppp..",
                ".............phpppp.",
                "ddpp........ppwepwep",
                ".dppppppppppppbbbbnp",
                "..ppppppppppppbbbbbp",
                "...ppppppppppppbbbb.",
                "...ddd........ddddd.",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .duck:
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                ".............pppp...",
                "............phpppp..",
                ".ddppppppppppwepwep.",
                "ddppppppppppppbbbbnp",
                ".ddpppppppppppbbbbp.",
                "...ddd........dddd..",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .jump: // River splash hop!
            return [
                ".............pppp...",
                "............phpppp..",
                "...........ppwepwep.",
                ".ddp.......ppbbbbnp.",
                "dppppppppppppbbbbbp.",
                ".ddpppppppppppbbbb..",
                "..ppppppppppp...dd..",
                "..dd.....dd......ddd",
                ".ddd......ddd.......",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        }
    }

    // =========================================================================
    // 10. HAMSTER — Super chubby golden puffball, giant rosy cheeks, seed!
    // =========================================================================
    private static func hamsterSprites(_ pose: PetSpritePose) -> [String] {
        switch pose {
        case .idleA:
            return [
                "....................",
                "....................",
                "....................",
                ".........pkp...pkp..",
                ".......pppppppppp...",
                "......phpppppppppp..",
                ".....ppppwepppweppp.",
                "....ppppkbbpnppbbkpp",
                "....ppppbbbbbbbbbbp.",
                "...bppppbbbbbbbbbbp.",
                "....ppppbbbbbbbbbp..",
                ".....ppppbbbbbbbp...",
                "......ppppbbbbbp....",
                ".......kk....kk.....",
                ".......kk....kk.....",
                "...................."
            ]
        case .idleB: // Cheek pouch puff!
            return [
                "....................",
                "....................",
                "....................",
                ".........pkp...pkp..",
                ".......pppppppppp...",
                "......phpppppppppp..",
                ".....ppppwepppweppp.",
                "...ppbbbkbbpnppbbkbb",
                "...ppbbbbbbbbbbbbbbb",
                "...bppppbbbbbbbbbbp.",
                "....ppppbbbbbbbbbp..",
                ".....ppppbbbbbbbp...",
                "......ppppbbbbbp....",
                ".......kk....kk.....",
                ".......kk....kk.....",
                "...................."
            ]
        case .walkA: // Chubby scurry 1
            return [
                "....................",
                "....................",
                "..........pkp...pkp.",
                "........pppppppppp..",
                ".......phpppppppppp.",
                "......ppppwepppweppp",
                ".....ppppkbbpnppbbkp",
                ".....ppppbbbbbbbbbbp",
                "....bppppbbbbbbbbbbp",
                ".....ppppbbbbbbbbbp.",
                "......ppppbbbbbbbp..",
                "......kk......kk....",
                ".....kk........kk...",
                "....................",
                "....................",
                "...................."
            ]
        case .walkB:
            return [
                "....................",
                "....................",
                "....................",
                "..........pkp...pkp.",
                "........pppppppppp..",
                ".......phpppppppppp.",
                "......ppppwepppweppp",
                ".....ppppkbbpnppbbkp",
                ".....ppppbbbbbbbbbbp",
                "....bppppbbbbbbbbbbp",
                ".....ppppbbbbbbbbbp.",
                "......ppppbbbbbbbp..",
                "........kk..kk......",
                "........kk..kk......",
                "....................",
                "...................."
            ]
        case .action: // Giant puffed cheeks nibbling striped sunflower seed!
            return [
                "....................",
                ".......pkp...pkp....",
                ".....ppppppppppp....",
                "....phppppppppppp...",
                "...ppppwepppwepppp..",
                "..pbbbbkbbnbbkbbbbp.",
                "..pbbbbbbbbbbbbbbbp.",
                "..ppbbbkkbaakkbbbpp.",
                "...ppbbbbaabbabppp..",
                "...pppbbbbabbbpppp..",
                "....pppbbbbbbbppp...",
                ".....pppbbbbbppp....",
                "......kk....kk......",
                "......kk....kk......",
                "....................",
                "...................."
            ]
        case .sleep: // Round sleeping hamster fluffball
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                ".......pkp...pkp....",
                ".....phpppppppppp...",
                "....pppppppppppppp..",
                "...ppppbbbbbbbbbbpp.",
                "...ppppbbbbbbbbknpp.",
                "....pppbbbbbbbbppp..",
                ".....pppppppppppp...",
                "....................",
                "....................",
                "...................."
            ]
        case .stretch: // Long pancake hamster stretch!
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "...........pkp..pkp.",
                "....ppppppppppppppp.",
                "...phpppppppweppwepp",
                "..bppppppppppbbbkbbn",
                "...ppppppbbbbbbbbbp.",
                "....pppppppbbbbbbp..",
                "....kk.........kkk..",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .duck: // Pancake squish
            return [
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                ".........pkp...pkp..",
                "......phpppppppppp..",
                "....pppppwepppweppp.",
                "...bpppppkbbpnppbbkp",
                "....ppppbbbbbbbbbbp.",
                ".....kk........kkk..",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        case .jump: // Chubby hop!
            return [
                ".........pkp...pkp..",
                ".......pppppppppp...",
                "......phpppppppppp..",
                ".....ppppwepppweppp.",
                "....ppppkbbpnppbbkpp",
                "....ppppbbbbbbbbbbp.",
                "...bppppbbbbbbbbbbp.",
                "....ppppbbbbbbbbbp..",
                ".....kk......kk.....",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "....................",
                "...................."
            ]
        }
    }
}
