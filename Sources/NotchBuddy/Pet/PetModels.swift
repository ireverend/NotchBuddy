import Foundation
import SwiftUI

enum PetType: String, CaseIterable, Identifiable {
    case cat
    case dog
    case fish
    case bird
    case bunny

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .cat: return "Cat"
        case .dog: return "Dog"
        case .fish: return "Fish"
        case .bird: return "Bird"
        case .bunny: return "Bunny"
        }
    }

    var accentColor: Color {
        switch self {
        case .cat: return Color(red: 1.0, green: 0.67, blue: 0.32)
        case .dog: return Color(red: 0.94, green: 0.72, blue: 0.38)
        case .fish: return Color(red: 1.0, green: 0.48, blue: 0.28)
        case .bird: return Color(red: 0.36, green: 0.78, blue: 1.0)
        case .bunny: return Color(red: 1.0, green: 0.72, blue: 0.82)
        }
    }
}

enum PetActivity: Equatable {
    case idle
    case walking
    case sprinting
    case bonked
    case chasing
    case pouncing
    case playing
    case eating
    case sleeping
}

enum PetReaction: Equatable {
    case none
    case happy
    case charging
}

@MainActor
final class PetStateEngine: ObservableObject {
    private static let petStorageKey = "NotchBuddy.selectedPet"

    @Published var selectedPet: PetType {
        didSet {
            UserDefaults.standard.set(selectedPet.rawValue, forKey: Self.petStorageKey)
            wakeAndReact(.happy, duration: 1.4)
        }
    }

    @Published private(set) var activity: PetActivity = .idle
    @Published private(set) var isBlinking: Bool = false
    @Published private(set) var accentPhase: Bool = false
    @Published private(set) var walkOffset: CGFloat = 0
    @Published private(set) var facingRight: Bool = true
    @Published private(set) var eyeLookX: CGFloat = 0
    @Published private(set) var eyeLookY: CGFloat = 0
    @Published private(set) var reaction: PetReaction = .none

    private(set) var isTrackingCursor: Bool = false
    private var isInteractiveEnabled: Bool = true
    private var roamLimit: CGFloat = 72
    private var isPaused: Bool = false

    private var timer: Timer?
    private var tickCount: Int = 0
    private var stateTicksRemaining: Int = 3
    private var lastInteractionDate: Date = Date()
    private var reactionResetWorkItem: DispatchWorkItem?
    private var blinkResetWorkItem: DispatchWorkItem?
    private var bonkWorkItem: DispatchWorkItem?
    private var bonkRecoverWorkItem: DispatchWorkItem?

    var isSleepy: Bool { activity == .sleeping }

    init() {
        if let saved = UserDefaults.standard.string(forKey: Self.petStorageKey),
           let pet = PetType(rawValue: saved) {
            self.selectedPet = pet
        } else {
            self.selectedPet = .cat
        }
        startTimer(interval: 2.8)
    }

    deinit {
        timer?.invalidate()
        reactionResetWorkItem?.cancel()
        blinkResetWorkItem?.cancel()
        bonkWorkItem?.cancel()
        bonkRecoverWorkItem?.cancel()
    }

    func updateRoamLimit(_ limit: CGFloat) {
        roamLimit = max(42, min(115, limit))
        if abs(walkOffset) > roamLimit {
            walkOffset = min(roamLimit, max(-roamLimit, walkOffset))
        }
    }

    func setInteractiveEnabled(_ enabled: Bool) {
        isInteractiveEnabled = enabled
        if !enabled && isTrackingCursor {
            handleCursorLeft()
        }
    }

    func setPaused(_ paused: Bool) {
        guard isPaused != paused else { return }
        isPaused = paused
        if paused {
            timer?.invalidate()
            timer = nil
            blinkResetWorkItem?.cancel()
            reactionResetWorkItem?.cancel()
            bonkWorkItem?.cancel()
            bonkRecoverWorkItem?.cancel()
        } else {
            startTimer(interval: cadenceForActivity(activity))
        }
    }

    func notifyHoverOrExpand() {
        lastInteractionDate = Date()
        wakeAndReact(.happy, duration: 1.5)
    }

    func notifyChargerPluggedIn() {
        lastInteractionDate = Date()
        wakeAndReact(.charging, duration: 2.8)
    }

    func triggerReaction(_ newReaction: PetReaction, duration: TimeInterval) {
        reactionResetWorkItem?.cancel()
        withAnimation(.spring(response: 0.28, dampingFraction: 0.65)) {
            reaction = newReaction
        }
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                withAnimation(.easeInOut(duration: 0.22)) {
                    self.reaction = .none
                }
            }
        }
        reactionResetWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    // MARK: - Interactive Cursor Tracking, Chasing & Pouncing

    func handleCursorNearby(relativeX: CGFloat, relativeY: CGFloat) {
        guard !isPaused, isInteractiveEnabled else { return }
        guard activity != .bonked else { return }

        lastInteractionDate = Date()
        isTrackingCursor = true

        let targetX = min(roamLimit, max(-roamLimit, relativeX))
        let deltaX = relativeX - walkOffset

        // Eye & head tracking toward the cursor
        let normalizedX = max(-1.0, min(1.0, deltaX / 60.0))
        let normalizedY = max(-0.7, min(1.0, relativeY / 80.0))
        eyeLookX = normalizedX * 1.4
        eyeLookY = normalizedY * 0.9

        if abs(deltaX) > 4 {
            facingRight = deltaX >= 0
        }

        // If cursor is close to the pet, playfully pounce/paw at it!
        if abs(deltaX) < 34 && relativeY < 85 {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.55)) {
                activity = .pouncing
                accentPhase.toggle()
            }
        } else {
            // Chase smoothly toward the cursor along the notch width
            let step = (targetX - walkOffset) * 0.45
            let nextX = min(roamLimit, max(-roamLimit, walkOffset + step))
            withAnimation(.easeOut(duration: 0.16)) {
                activity = .chasing
                walkOffset = nextX
                accentPhase.toggle()
            }
        }
    }

    func handleCursorLeft() {
        guard isTrackingCursor else { return }
        isTrackingCursor = false
        withAnimation(.easeOut(duration: 0.22)) {
            eyeLookX = 0
            eyeLookY = 0
            if activity == .chasing || activity == .pouncing {
                activity = .idle
            }
        }
        stateTicksRemaining = 2
        startTimer(interval: cadenceForActivity(.idle))
    }

    // MARK: - Autonomous Living State Machine + Sprint & Wall Bonk Physics

    private func wakeAndReact(_ newReaction: PetReaction, duration: TimeInterval) {
        if activity == .sleeping {
            transition(to: .idle)
        }
        triggerReaction(newReaction, duration: duration)
    }

    private func cadenceForActivity(_ state: PetActivity) -> TimeInterval {
        switch state {
        case .idle: return 3.2
        case .walking: return 1.9
        case .sprinting: return 1.4
        case .bonked: return 1.4
        case .chasing, .pouncing: return 1.8
        case .playing: return 1.5
        case .eating: return 1.5
        case .sleeping: return 4.5
        }
    }

    private func startTimer(interval: TimeInterval) {
        guard !isPaused else { return }
        timer?.invalidate()
        let newTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tick()
            }
        }
        newTimer.tolerance = min(0.7, interval * 0.22)
        timer = newTimer
    }

    private func transition(to next: PetActivity) {
        activity = next
        switch next {
        case .idle:
            stateTicksRemaining = Int.random(in: 2...4)
        case .walking:
            stateTicksRemaining = Int.random(in: 3...5)
        case .sprinting:
            stateTicksRemaining = 1
            performSprintAndWallBonk()
            return
        case .bonked:
            stateTicksRemaining = 1
        case .playing:
            stateTicksRemaining = Int.random(in: 3...4)
        case .eating:
            stateTicksRemaining = Int.random(in: 3...4)
        case .sleeping:
            stateTicksRemaining = Int.random(in: 5...8)
        case .chasing, .pouncing:
            stateTicksRemaining = 2
        }
        startTimer(interval: cadenceForActivity(next))
    }

    private func performSprintAndWallBonk() {
        bonkWorkItem?.cancel()
        bonkRecoverWorkItem?.cancel()

        // Sprint toward the farther edge so it builds real momentum across the notch!
        let goRight = walkOffset <= 0
        let wallX: CGFloat = goRight ? roamLimit : -roamLimit
        let bounceBackX: CGFloat = goRight ? (roamLimit - 15) : (-roamLimit + 15)

        facingRight = goRight
        eyeLookX = goRight ? 1.1 : -1.1
        eyeLookY = 0

        withAnimation(.easeIn(duration: 0.42)) {
            activity = .sprinting
            walkOffset = wallX
            accentPhase.toggle()
        }

        // Hit the wall -> bonk + spring rebound + dizzy stars!
        let impact = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, !self.isPaused else { return }
                withAnimation(.spring(response: 0.26, dampingFraction: 0.48)) {
                    self.activity = .bonked
                    self.walkOffset = bounceBackX
                    self.eyeLookX = 0
                    self.accentPhase.toggle()
                }

                // Recover cleanly after brief dizzy moment
                let recover = DispatchWorkItem { [weak self] in
                    Task { @MainActor [weak self] in
                        guard let self, !self.isPaused else { return }
                        if self.activity == .bonked {
                            self.transition(to: .idle)
                        }
                    }
                }
                self.bonkRecoverWorkItem = recover
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.25, execute: recover)
            }
        }
        bonkWorkItem = impact
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.43, execute: impact)
    }

    private func tick() {
        guard !isPaused else { return }
        if isTrackingCursor || activity == .sprinting || activity == .bonked {
            return
        }

        tickCount += 1
        stateTicksRemaining -= 1

        let animDuration: Double = (activity == .playing || activity == .eating) ? 0.20 : 0.24
        withAnimation(.easeInOut(duration: animDuration)) {
            accentPhase.toggle()
        }

        if activity == .walking {
            let nextTarget = pickRoamDestination(from: walkOffset)
            facingRight = nextTarget >= walkOffset
            withAnimation(.easeInOut(duration: 0.42)) {
                walkOffset = nextTarget
            }
        } else if activity == .sleeping && abs(walkOffset) > roamLimit * 0.45 {
            facingRight = walkOffset < 0
            withAnimation(.easeInOut(duration: 0.38)) {
                walkOffset = 0
            }
        }

        if activity != .sleeping && activity != .eating && tickCount % 3 == 0 {
            performBlink()
        }

        if stateTicksRemaining <= 0 {
            chooseNextActivity()
        }
    }

    private func chooseNextActivity() {
        let idleSeconds = Date().timeIntervalSince(lastInteractionDate)

        if idleSeconds > 45 && activity != .sleeping && Int.random(in: 0..<100) < 35 {
            transition(to: .sleeping)
            return
        }

        if activity == .sleeping {
            transition(to: Int.random(in: 0..<100) < 55 ? .walking : .idle)
            return
        }

        let roll = Int.random(in: 0..<100)
        switch activity {
        case .idle:
            if roll < 38 {
                transition(to: .walking)
            } else if roll < 58 {
                transition(to: .sprinting)
            } else if roll < 78 {
                transition(to: .playing)
            } else if roll < 94 {
                transition(to: .eating)
            } else {
                transition(to: .sleeping)
            }
        case .walking:
            if roll < 28 {
                transition(to: .sprinting)
            } else if roll < 56 {
                transition(to: .playing)
            } else if roll < 80 {
                transition(to: .eating)
            } else {
                transition(to: .idle)
            }
        case .playing, .eating:
            transition(to: roll < 55 ? .walking : .idle)
        default:
            transition(to: .idle)
        }
    }

    private func pickRoamDestination(from current: CGFloat) -> CGFloat {
        let stepA = roamLimit * 0.88
        let stepB = roamLimit * 0.45
        let spots: [CGFloat] = [-stepA, -stepB, 0, stepB, stepA]
        let candidates = spots.filter { abs($0 - current) >= 24 }
        return candidates.randomElement() ?? 0
    }

    private func performBlink() {
        blinkResetWorkItem?.cancel()
        withAnimation(.easeInOut(duration: 0.08)) {
            isBlinking = true
        }
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                withAnimation(.easeInOut(duration: 0.1)) {
                    self.isBlinking = false
                }
            }
        }
        blinkResetWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }
}
