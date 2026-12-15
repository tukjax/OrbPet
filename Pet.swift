import AppKit
import CoreGraphics
import QuartzCore

private let logURL = URL(fileURLWithPath: "/tmp/orbpet.log")
private let defaultBuiltInSkinId = "starlight_orb"

// MARK: - Data Models

struct SkinDialogue: Codable, Equatable {
    let roam: [String]?
    let roamTier0: [String]?
    let roamTier1: [String]?
    let roamTier2: [String]?
    let roamTier3: [String]?
    let click: [String]?
    let clickWarm: [String]?
    let typing: [String]?
    let typingWarm: [String]?
    let rest: [String]?
    let welcomeBack: [String]?
    let lateNight: [String]?
    let lateNightTier01: [String]?
    let lateNightTier2: [String]?
    let lateNightTier3: [String]?
    let followOn: String?
    let waterTitle: String?
    let waterBody: String?
    let standupTitle: String?
    let standupBody: String?

    init(
        roam: [String]? = nil,
        roamTier0: [String]? = nil,
        roamTier1: [String]? = nil,
        roamTier2: [String]? = nil,
        roamTier3: [String]? = nil,
        click: [String]? = nil,
        clickWarm: [String]? = nil,
        typing: [String]? = nil,
        typingWarm: [String]? = nil,
        rest: [String]? = nil,
        welcomeBack: [String]? = nil,
        lateNight: [String]? = nil,
        lateNightTier01: [String]? = nil,
        lateNightTier2: [String]? = nil,
        lateNightTier3: [String]? = nil,
        followOn: String? = nil,
        waterTitle: String? = nil,
        waterBody: String? = nil,
        standupTitle: String? = nil,
        standupBody: String? = nil
    ) {
        self.roam = roam
        self.roamTier0 = roamTier0
        self.roamTier1 = roamTier1
        self.roamTier2 = roamTier2
        self.roamTier3 = roamTier3
        self.click = click
        self.clickWarm = clickWarm
        self.typing = typing
        self.typingWarm = typingWarm
        self.rest = rest
        self.welcomeBack = welcomeBack
        self.lateNight = lateNight
        self.lateNightTier01 = lateNightTier01
        self.lateNightTier2 = lateNightTier2
        self.lateNightTier3 = lateNightTier3
        self.followOn = followOn
        self.waterTitle = waterTitle
        self.waterBody = waterBody
        self.standupTitle = standupTitle
        self.standupBody = standupBody
    }

    static func nonEmpty(_ list: [String]?) -> [String]? {
        guard let list else { return nil }
        let filtered = list.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return filtered.isEmpty ? nil : filtered
    }

    static func nonEmpty(_ text: String?) -> String? {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return text
    }

    static func merge(base: SkinDialogue?, override: SkinDialogue?) -> SkinDialogue? {
        if base == nil { return override }
        if override == nil { return base }
        guard let b = base, let o = override else { return override ?? base }

        let oRoam = nonEmpty(o.roam)
        let oRoamT0 = nonEmpty(o.roamTier0)
        let mergedRoam = oRoam ?? nonEmpty(b.roam)
        let mergedRoamT0 = oRoamT0 ?? (oRoam != nil ? nil : nonEmpty(b.roamTier0))

        let oLate = nonEmpty(o.lateNight)
        let oLateT01 = nonEmpty(o.lateNightTier01)
        let mergedLate = oLate ?? nonEmpty(b.lateNight)
        let mergedLateT01 = oLateT01 ?? (oLate != nil ? nil : nonEmpty(b.lateNightTier01))

        return SkinDialogue(
            roam: mergedRoam,
            roamTier0: mergedRoamT0,
            roamTier1: nonEmpty(o.roamTier1) ?? nonEmpty(b.roamTier1),
            roamTier2: nonEmpty(o.roamTier2) ?? nonEmpty(b.roamTier2),
            roamTier3: nonEmpty(o.roamTier3) ?? nonEmpty(b.roamTier3),
            click: nonEmpty(o.click) ?? nonEmpty(b.click),
            clickWarm: nonEmpty(o.clickWarm) ?? nonEmpty(b.clickWarm),
            typing: nonEmpty(o.typing) ?? nonEmpty(b.typing),
            typingWarm: nonEmpty(o.typingWarm) ?? nonEmpty(b.typingWarm),
            rest: nonEmpty(o.rest) ?? nonEmpty(b.rest),
            welcomeBack: nonEmpty(o.welcomeBack) ?? nonEmpty(b.welcomeBack),
            lateNight: mergedLate,
            lateNightTier01: mergedLateT01,
            lateNightTier2: nonEmpty(o.lateNightTier2) ?? nonEmpty(b.lateNightTier2),
            lateNightTier3: nonEmpty(o.lateNightTier3) ?? nonEmpty(b.lateNightTier3),
            followOn: nonEmpty(o.followOn) ?? nonEmpty(b.followOn),
            waterTitle: nonEmpty(o.waterTitle) ?? nonEmpty(b.waterTitle),
            waterBody: nonEmpty(o.waterBody) ?? nonEmpty(b.waterBody),
            standupTitle: nonEmpty(o.standupTitle) ?? nonEmpty(b.standupTitle),
            standupBody: nonEmpty(o.standupBody) ?? nonEmpty(b.standupBody)
        )
    }
}

struct SkinGroupEntry: Codable, Equatable {
    let id: String
    let title: String
}

struct PackSkinEntry: Codable {
    let id: String
    let name: String
    let group: String?
    let image: String?
    let cellSize: Int?
    let cols: Int?
    let rows: Int?
    let rowNames: [String]?
    let scaleFactor: Double?
    let fps: Double?
    let stripGroundShadow: Bool?
    let dialogue: SkinDialogue?
}

struct SkinPackManifest: Codable {
    let packName: String?
    let cellSize: Int?
    let cols: Int?
    let rows: Int?
    let rowNames: [String]?
    let fps: Double?
    let spritesDir: String?
    let soundsDir: String?
    let stripGroundShadow: Bool?
    let dialogue: SkinDialogue?
    let groups: [SkinGroupEntry]?
    let skins: [PackSkinEntry]
}

struct ExternalSkinPackMeta: Equatable {
    let id: String
    let name: String
    let groups: [SkinGroupEntry]
    let skinIds: [String]
}

struct BuiltInSkinEntry: Codable {
    let id: String
    let name: String
    let image: String?
    let cellSize: Int?
    let cols: Int?
    let rows: Int?
    let rowNames: [String]?
    let scaleFactor: Double?
    let fps: Double?
    let stripGroundShadow: Bool?
    let dialogue: SkinDialogue?
}

struct BuiltInCatalog: Codable {
    let cellSize: Int
    let cols: Int
    let rows: Int
    let rowNames: [String]
    let fps: Double?
    let skins: [BuiltInSkinEntry]
}

struct ExternalSkinManifest: Codable {
    let id: String?
    let name: String?
    let group: String?
    let image: String?
    let cellSize: Int?
    let cols: Int?
    let rows: Int?
    let rowNames: [String]?
    let scaleFactor: Double?
    let fps: Double?
    let stripGroundShadow: Bool?
    let dialogue: SkinDialogue?
}

struct SkinSpec: Equatable {
    let id: String
    let name: String
    let isBuiltIn: Bool
    let packId: String?
    let packName: String?
    let groupId: String?
    let imageURL: URL
    let soundsDir: URL?
    let cellSize: Int
    let cols: Int
    let rows: Int
    let rowNames: [String]
    let scaleFactor: Double
    let fps: Double?
    let stripGroundShadow: Bool
    let dialogue: SkinDialogue?
}

struct CellCacheKey: Hashable {
    let row: Int
    let frame: Int
}

struct DeviceCellCacheKey: Hashable {
    let row: Int
    let frame: Int
    let mirrored: Bool
    let pxW: Int
    let pxH: Int
}

enum ColorChip: String, CaseIterable {
    case original = "original"
    case snowWhite = "white"
    case obsidianBlack = "black"
    case auroraBlue = "blue"
    case crimson = "crimson"

    var title: String {
        switch self {
        case .original: return "原色"
        case .snowWhite: return "雪绒白"
        case .obsidianBlack: return "曜石黑"
        case .auroraBlue: return "极光蓝"
        case .crimson: return "绯红"
        }
    }
}

enum MovementMode: String {
    case roam = "roam"
    case follow = "follow"
}

enum WorkContext: String {
    case normal = "normal"
    case typing = "typing"
    case rest = "rest"
    case latenight = "latenight"
}

enum BehaviorIntent: String, CaseIterable {
    case roam = "roam"
    case hover = "hover"
    case jump = "jump"
    case spin = "spin"
    case scan = "scan"
    case orbit = "orbit"
    case chargeAura = "charge_aura"
    // Tier 1+
    case figure8 = "figure8"
    case wallSlide = "wall_slide"
    // Tier 2+
    case divePullup = "dive_pullup"
    case peekNod = "peek_nod"
    case curiousApproach = "curious_approach"
    // Tier 3+
    case doubleHopCheer = "double_hop_cheer"
    case spiralStar = "spiral_star"
    case heartSpark = "heart_spark"

    var minimumBondTier: Int {
        switch self {
        case .roam, .hover, .jump, .spin, .scan, .orbit, .chargeAura:
            return 0
        case .figure8, .wallSlide:
            return 1
        case .divePullup, .peekNod, .curiousApproach:
            return 2
        case .doubleHopCheer, .spiralStar, .heartSpark:
            return 3
        }
    }
}

enum ReminderKind: String {
    case water = "water"
    case standup = "standup"

    var title: String {
        switch self {
        case .water: return "💧 OrbPet · 喝水提醒"
        case .standup: return "🧍 OrbPet · 起身提醒"
        }
    }

    var bodyText: String {
        switch self {
        case .water: return "工作辛苦啦！喝口温水润润喉，补充一下水分吧~"
        case .standup: return "久坐容易累哦~ 站起来舒展肩颈，活动两分钟吧！"
        }
    }

    var soundName: String {
        switch self {
        case .water: return "water"
        case .standup: return "standup"
        }
    }
}

// MARK: - Offline Sound Engine (With Per-Skin Override Support)

@MainActor
final class SoundEngine {
    private var prototypes: [String: NSSound] = [:]
    private var active: [String: NSSound] = [:]
    var muted: Bool = false
    var suppressedForHeadless: Bool = false

    private let soundKeys: [String] = [
        "greet",
        "switch",
        "water",
        "standup",
        "cheer",
        "reward",
        "sleep"
    ]
    private let overrideExtensions: [String] = ["wav", "aiff", "m4a", "mp3"]

    var loadedCount: Int { prototypes.count }

    func preload(defaultSoundsDir: URL?, skinSoundsDir: URL? = nil) {
        prototypes.removeAll()
        let fm = FileManager.default
        for key in soundKeys {
            var loadedSound: NSSound?

            // 1. Optional per-skin / per-pack sounds/ override (.wav / .aiff / .m4a / .mp3)
            if let skinDir = skinSoundsDir {
                for ext in overrideExtensions {
                    let candidate = skinDir.appendingPathComponent("\(key).\(ext)")
                    if fm.fileExists(atPath: candidate.path),
                       let snd = NSSound(contentsOf: candidate, byReference: false) {
                        loadedSound = snd
                        break
                    }
                }
            }

            // 2. App bundle Resources/sounds/
            if loadedSound == nil {
                for ext in overrideExtensions {
                    if let u = Bundle.main.url(forResource: key, withExtension: ext, subdirectory: "sounds"),
                       let snd = NSSound(contentsOf: u, byReference: false) {
                        loadedSound = snd
                        break
                    }
                }
            }

            // 3. Fallback local assets/sounds/ directory
            if loadedSound == nil, let defDir = defaultSoundsDir {
                for ext in overrideExtensions {
                    let candidate = defDir.appendingPathComponent("\(key).\(ext)")
                    if fm.fileExists(atPath: candidate.path),
                       let snd = NSSound(contentsOf: candidate, byReference: false) {
                        loadedSound = snd
                        break
                    }
                }
            }

            if let snd = loadedSound {
                prototypes[key] = snd
            }
        }
    }

    func play(_ key: String, volume: Float = 0.80) {
        guard !muted, !suppressedForHeadless, let proto = prototypes[key] else { return }
        if let prev = active[key], prev.isPlaying { prev.stop() }
        if let copy = proto.copy() as? NSSound {
            copy.volume = volume
            copy.play()
            active[key] = copy
        }
    }

    func playCheckinCheer() {
        play("cheer", volume: 0.85)
        play("reward", volume: 0.72)
    }
}

// MARK: - Non-Activating First-Mouse Controls & Bubble Panel

final class FirstMouseButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class BubbleCardController {
    let panel: NSPanel
    private let effectView: NSVisualEffectView
    private let titleLabel = NSTextField(labelWithString: "")
    private let badgeLabel = NSTextField(labelWithString: "")
    private let bodyLabel = NSTextField(wrappingLabelWithString: "")
    private let toastLabel = NSTextField(wrappingLabelWithString: "")
    private let doneButton = FirstMouseButton(frame: .zero)
    private let snoozeButton = FirstMouseButton(frame: .zero)
    private let skipButton = FirstMouseButton(frame: .zero)

    var onDone: (() -> Void)?
    var onSnooze: (() -> Void)?
    var onSkip: (() -> Void)?

    private(set) var isReminderVisible = false
    private(set) var toastDismissAt: Date?
    private(set) var lastSpeechText: String = ""
    private(set) var lastReminderTitle: String = ""
    private(set) var lastReminderBody: String = ""

    init() {
        let rect = NSRect(x: 0, y: 0, width: 292, height: 112)
        panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.appearance = NSAppearance(named: .darkAqua)

        effectView = NSVisualEffectView(frame: rect)
        effectView.material = .hudWindow
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 14
        effectView.layer?.masksToBounds = true
        effectView.layer?.borderWidth = 1
        effectView.layer?.borderColor = NSColor(calibratedRed: 0.38, green: 0.88, blue: 1.0, alpha: 0.48).cgColor
        panel.contentView = effectView

        titleLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = NSColor(calibratedRed: 0.52, green: 0.94, blue: 1.0, alpha: 1.0)
        titleLabel.lineBreakMode = .byTruncatingTail

        badgeLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        badgeLabel.textColor = NSColor(calibratedWhite: 0.82, alpha: 0.9)
        badgeLabel.alignment = .right

        bodyLabel.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        bodyLabel.textColor = NSColor(calibratedWhite: 0.96, alpha: 0.95)
        bodyLabel.lineBreakMode = .byWordWrapping
        bodyLabel.maximumNumberOfLines = 0
        bodyLabel.usesSingleLineMode = false
        bodyLabel.cell?.wraps = true
        bodyLabel.cell?.isScrollable = false

        toastLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        toastLabel.textColor = NSColor(calibratedWhite: 0.97, alpha: 0.98)
        toastLabel.alignment = .center
        toastLabel.lineBreakMode = .byWordWrapping
        toastLabel.maximumNumberOfLines = 0
        toastLabel.usesSingleLineMode = false
        toastLabel.cell?.wraps = true
        toastLabel.cell?.isScrollable = false

        effectView.addSubview(titleLabel)
        effectView.addSubview(badgeLabel)
        effectView.addSubview(bodyLabel)
        effectView.addSubview(toastLabel)
        effectView.addSubview(doneButton)
        effectView.addSubview(snoozeButton)
        effectView.addSubview(skipButton)

        configureButton(doneButton, title: "已完成 ✓", primary: true, action: #selector(handleDone))
        configureButton(snoozeButton, title: "稍后 10 分钟", primary: false, action: #selector(handleSnooze))
        configureButton(skipButton, title: "今日跳过", primary: false, action: #selector(handleSkip))
    }

    private func configureButton(_ btn: FirstMouseButton, title: String, primary: Bool, action: Selector) {
        btn.isBordered = false
        btn.wantsLayer = true
        btn.layer?.cornerRadius = 8
        if primary {
            btn.layer?.backgroundColor = NSColor(calibratedRed: 0.12, green: 0.68, blue: 0.88, alpha: 0.92).cgColor
            btn.layer?.borderWidth = 1
            btn.layer?.borderColor = NSColor(calibratedRed: 0.62, green: 0.96, blue: 1.0, alpha: 0.70).cgColor
        } else {
            btn.layer?.backgroundColor = NSColor(calibratedWhite: 1.0, alpha: 0.12).cgColor
            btn.layer?.borderWidth = 1
            btn.layer?.borderColor = NSColor(calibratedWhite: 1.0, alpha: 0.20).cgColor
        }
        let attr = NSAttributedString(
            string: title,
            attributes: [
                .font: NSFont.systemFont(ofSize: 11.5, weight: primary ? .semibold : .medium),
                .foregroundColor: NSColor.white
            ]
        )
        btn.attributedTitle = attr
        btn.target = self
        btn.action = action
    }

    @objc private func handleDone() { onDone?() }
    @objc private func handleSnooze() { onSnooze?() }
    @objc private func handleSkip() { onSkip?() }

    func showReminder(kind: ReminderKind, title: String? = nil, body: String? = nil, todayCount: Int, anchorSpriteRect: NSRect, visibleFrame: NSRect) {
        isReminderVisible = true
        toastDismissAt = nil
        panel.ignoresMouseEvents = false

        let w: CGFloat = 304
        toastLabel.isHidden = true
        titleLabel.isHidden = false
        badgeLabel.isHidden = false
        bodyLabel.isHidden = false
        doneButton.isHidden = false
        snoozeButton.isHidden = false
        skipButton.isHidden = false

        let resolvedTitle = SkinDialogue.nonEmpty(title) ?? kind.title
        let resolvedBody = SkinDialogue.nonEmpty(body) ?? kind.bodyText
        lastReminderTitle = resolvedTitle
        lastReminderBody = resolvedBody

        titleLabel.stringValue = resolvedTitle
        badgeLabel.stringValue = "今日 \(todayCount) 次"
        bodyLabel.stringValue = resolvedBody

        let bodyW = w - 28
        let measuredBody = bodyLabel.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: bodyW, height: 240))
            ?? NSSize(width: bodyW, height: 36)
        let bodyH = max(34, ceil(measuredBody.height) + 4)
        let h = max(114, 44 + bodyH + 34)

        effectView.frame = NSRect(x: 0, y: 0, width: w, height: h)
        effectView.layer?.cornerRadius = 14

        titleLabel.frame = NSRect(x: 14, y: h - 28, width: 204, height: 18)
        badgeLabel.frame = NSRect(x: w - 86, y: h - 27, width: 72, height: 16)
        bodyLabel.frame = NSRect(x: 14, y: 44, width: bodyW, height: bodyH)

        doneButton.frame = NSRect(x: 14, y: 11, width: 92, height: 26)
        snoozeButton.frame = NSRect(x: 112, y: 11, width: 98, height: 26)
        skipButton.frame = NSRect(x: 216, y: 11, width: 74, height: 26)

        panel.setContentSize(NSSize(width: w, height: h))
        reposition(anchorSpriteRect: anchorSpriteRect, visibleFrame: visibleFrame)
        panel.orderFrontRegardless()
    }

    func showSpeech(_ text: String, duration: TimeInterval = 4.0, anchorSpriteRect: NSRect, visibleFrame: NSRect) {
        guard !isReminderVisible else { return }
        lastSpeechText = text
        toastDismissAt = Date().addingTimeInterval(duration)
        panel.ignoresMouseEvents = true

        titleLabel.isHidden = true
        badgeLabel.isHidden = true
        bodyLabel.isHidden = true
        doneButton.isHidden = true
        snoozeButton.isHidden = true
        skipButton.isHidden = true
        toastLabel.isHidden = false

        toastLabel.stringValue = text
        let maxTextW: CGFloat = 264
        let padX: CGFloat = 16
        let padY: CGFloat = 10
        let cellMeasured = toastLabel.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: maxTextW, height: 360))
            ?? NSSize(width: maxTextW, height: 24)
        let textW = min(maxTextW, max(96, ceil(cellMeasured.width) + 6))
        let finalMeasured = toastLabel.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: textW, height: 360))
            ?? cellMeasured
        let textH = max(18, ceil(finalMeasured.height) + 4)

        let w = textW + padX * 2
        let h = max(38, textH + padY * 2)

        effectView.frame = NSRect(x: 0, y: 0, width: w, height: h)
        effectView.layer?.cornerRadius = min(14, h / 2)
        toastLabel.frame = NSRect(x: padX, y: (h - textH) / 2, width: textW, height: textH)

        panel.setContentSize(NSSize(width: w, height: h))
        reposition(anchorSpriteRect: anchorSpriteRect, visibleFrame: visibleFrame)
        panel.orderFrontRegardless()
    }

    func hide() {
        isReminderVisible = false
        toastDismissAt = nil
        panel.orderOut(nil)
    }

    func tick(now: Date, anchorSpriteRect: NSRect, visibleFrame: NSRect) {
        if !isReminderVisible, let dismiss = toastDismissAt, now >= dismiss {
            hide()
            return
        }
        if panel.isVisible {
            reposition(anchorSpriteRect: anchorSpriteRect, visibleFrame: visibleFrame)
        }
    }

    func reposition(anchorSpriteRect: NSRect, visibleFrame: NSRect) {
        let size = panel.frame.size
        var x = anchorSpriteRect.midX - size.width / 2
        var y = anchorSpriteRect.maxY + 6
        if y + size.height > visibleFrame.maxY - 6 {
            y = anchorSpriteRect.minY - size.height - 6
        }
        x = min(max(x, visibleFrame.minX + 8), max(visibleFrame.minX + 8, visibleFrame.maxX - size.width - 8))
        y = min(max(y, visibleFrame.minY + 8), max(visibleFrame.minY + 8, visibleFrame.maxY - size.height - 8))
        let targetOrigin = NSPoint(x: x.rounded(), y: y.rounded())
        if panel.frame.origin != targetOrigin {
            panel.setFrameOrigin(targetOrigin)
        }
    }
}

// MARK: - 8-bit sRGB Layer-Contents Pet View (Zero float16 resampling)

final class PetView: NSView {
    weak var controller: PetController?
    override var isFlipped: Bool { false }
    private var buffer: CGContext?

    /// Render into our own 8-bit sRGB bitmap and assign directly to layer.contents.
    /// Leaving draw(_:) empty bypasses AppKit's wide-gamut float16 backing store completely.
    func redraw() {
        guard let controller, let layer else { return }
        let scaleF = window?.backingScaleFactor ?? 2
        let pxW = max(1, Int((bounds.width * scaleF).rounded()))
        let pxH = max(1, Int((bounds.height * scaleF).rounded()))
        if buffer == nil || buffer?.width != pxW || buffer?.height != pxH {
            let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
            buffer = CGContext(
                data: nil, width: pxW, height: pxH,
                bitsPerComponent: 8, bytesPerRow: pxW * 4,
                space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            buffer?.interpolationQuality = .medium
        }
        guard let ctx = buffer else { return }
        ctx.clear(CGRect(x: 0, y: 0, width: pxW, height: pxH))
        ctx.saveGState()
        ctx.scaleBy(x: scaleF, y: scaleF)
        controller.backingScale = scaleF
        controller.drawCount += 1
        let t0 = CACurrentMediaTime()
        controller.drawScene(in: ctx, panelSize: bounds.size)
        controller.drawNanos += CACurrentMediaTime() - t0
        ctx.restoreGState()

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.contentsScale = scaleF
        layer.contents = ctx.makeImage()
        CATransaction.commit()
    }

    override func draw(_ dirtyRect: NSRect) {}

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let controller, controller.spriteHitTest(point) else { return nil }
        return self
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { controller?.mouseDown(event) }
    override func mouseDragged(with event: NSEvent) { controller?.mouseDragged(event) }
    override func mouseUp(with event: NSEvent) { controller?.mouseUp(event) }
    override func rightMouseDown(with event: NSEvent) { controller?.rightMouseDown(event) }
}

// MARK: - Main Controller

@MainActor
final class PetController: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private var panel: NSPanel!
    private var view: PetView!
    private var bubble: BubbleCardController!
    private var statusItem: NSStatusItem!
    private var tickSource: DispatchSourceTimer?
    private var secondTimer: Timer!
    private var activityToken: NSObjectProtocol?
    private var logHandle: FileHandle?

    // Offline built-in assets & external user skin packs
    private var spritesDir: URL?
    private var soundsDir: URL?
    private var externalSkinsDir: URL!
    private var builtInSkins: [SkinSpec] = []
    private var externalSkins: [SkinSpec] = []
    private var externalPacks: [ExternalSkinPackMeta] = []
    private var allSkins: [SkinSpec] { builtInSkins + externalSkins }
    private var skinMap: [String: SkinSpec] = [:]
    private let soundEngine = SoundEngine()

    // Per-skin dynamic sprite sheet metadata & caches (supports 1-row GIF packs & 6-row sheets)
    private var sheet: CGImage!
    private var activeSkin: SkinSpec!
    private var skinId = defaultBuiltInSkinId
    private var cellW: CGFloat = 256
    private var cellH: CGFloat = 256
    private var cols: Int = 24
    private var rows: Int = 6
    private var colorChip: ColorChip = .original
    private var scale: CGFloat = 0.72
    var backingScale: CGFloat = 2
    private var cellCache: [CellCacheKey: CGImage] = [:]
    private var deviceCellCache: [DeviceCellCacheKey: CGImage] = [:]
    private var auraCache: [Int: CGImage] = [:]
    private var shadowVisBuffer: [UInt8] = []
    private var shadowQueueBuffer: [Int] = []

    // Animation & directional state (safely adapts to 1-row, 2-row, or 6-row skins)
    // Standard 6-row layout: 0=down, 1=rightdown, 2=rightup, 3=downWalk, 4=rightdownWalk, 5=rightupWalk
    private var row = 0
    private var mirrored = false
    private var facingBaseRow = 0
    private var facingMirrored = false
    private var isWalkAnimActive = false
    private var lastFacingChangeAt = Date.distantPast
    private var frame = 0
    private var framePhase: Double = 0.0
    private var state = "idle"
    private var frameInterval: TimeInterval = 1.0 / 24.0
    private var lastRedrawMediaTime: TimeInterval = 0
    private var stationarySince: Date? = Date()

    // Sub-pixel continuous sprite screen origin to eliminate 1pt integer drift/quantization jumps
    private var preciseSpriteOrigin = NSPoint.zero
    private var hasPreciseSpriteOrigin = false

    // Movement & interaction state
    private var movementMode: MovementMode = .roam
    private var paused = false
    private let cruiseSpeed: CGFloat = 72
    private var velocity = CGVector.zero
    private var targetPoint: NSPoint?
    private var targetSpeed: CGFloat = 72
    private var nextIntent = Date().addingTimeInterval(1.6)
    private var lastUpdate = Date()
    private var dragging = false
    private var dragStartScreen = NSPoint.zero
    private var grabOffset = NSPoint.zero
    private var dragSamples: [(NSPoint, Date)] = []
    private var flingV = CGVector.zero
    private var flingUntil: Date?
    private var mouseNow: () -> NSPoint = { NSEvent.mouseLocation }
    private var cachedMouse = NSEvent.mouseLocation
    private var lastMousePoint = NSEvent.mouseLocation
    private var lastInteraction = Date()
    private var lastClickAt = Date.distantPast
    private var hoverSince: Date?
    private var hoverGreeted = false
    private var sleepy = false
    private var sleepAfter: TimeInterval {
        Double(ProcessInfo.processInfo.environment["ORBPET_SLEEP_AFTER"] ?? "") ?? 90
    }

    // Zero-permission work-context awareness (CGEventSource.secondsSinceLastEventType)
    private var workContext: WorkContext = .normal
    private var overrideTestContext: WorkContext?
    private var typingSustainedSeconds: TimeInterval = 0
    private var lastKeyIdleSec: TimeInterval = 0
    private var lastMouseIdleSec: TimeInterval = 0
    private var nextTypingCareAt = Date().addingTimeInterval(45)
    private var nextLateNightCareAt = Date().addingTimeInterval(45)
    private var nextRestYawnAt = Date.distantPast
    private var nextWelcomeBackAt = Date.distantPast
    private var politeMarginAnchor: NSPoint?

    // Hidden organic companionship / affinity state (internal only, zero visible UI)
    private var bondScore: Double = 0
    private var debugTierOverride: Int?
    private var activeCompanionSecAccum: Int = 0
    private var lastPetBondCreditAt = Date.distantPast
    private var lastDragBondCreditAt = Date.distantPast

    private var effectiveBondTier: Int {
        if let d = debugTierOverride { return min(max(d, 0), 3) }
        if bondScore >= 300 { return 3 }
        if bondScore >= 120 { return 2 }
        if bondScore >= 35  { return 1 }
        return 0
    }

    // Rich Behavior Runtime (14+ expressive behaviors)
    private struct TrickRuntime {
        let kind: BehaviorIntent
        let startedAt: Date
        let duration: TimeInterval
        var anchorOrigin: NSPoint
        var secondaryOrigin: NSPoint
        var slideStartOrigin: NSPoint = .zero
        var dirSign: CGFloat
        var stage: Int = 0
        var lastTrailAt: TimeInterval = 0
    }
    private var activeTrick: TrickRuntime?
    private var forcedIntentEnv: String?
    private var lastForcedIntentAt = Date.distantPast

    // Visual flourish, tilt, particles & energy rings
    private var glowPhase: CGFloat = 0
    private var glowBoost: CGFloat = 0
    private var spin: CGFloat = 0
    private var tiltAngle: CGFloat = 0
    private var extraOffsetY: CGFloat = 0
    private var spinStart: Date?
    private var transformStart: Date?
    private var cheerUntil: Date?
    private var jumpBaseY: CGFloat = 0
    private var jumpStart: Date?

    private enum SparkKind {
        case cyan
        case gold
        case warmHeart
    }
    private struct Spark {
        var p: NSPoint
        var vx: CGFloat
        var vy: CGFloat
        var life: CGFloat
        var size: CGFloat
        var kind: SparkKind
    }
    private struct EnergyRing {
        var radius: CGFloat
        var maxRadius: CGFloat
        var life: CGFloat
        var warm: Bool
    }
    private var sparks: [Spark] = []
    private var rings: [EnergyRing] = []

    // Friendly original OrbPet speech bubble lines
    private var nextSpeechAt = Date().addingTimeInterval(36)
    private let roamLinesTier0 = [
        "星光充能完毕，随时陪你一起工作 ✨",
        "状态满分，今天也要保持好心情哦~",
        "悬浮核心平稳运行中，桌面巡航模式已开启！",
        "累了的话可以轻轻点我一下放松片刻 ✨",
        "桌面秩序良好，请放心专注手头的事情吧~",
        "微风拂过屏幕，陪你度过高效的一天 🌟"
    ]
    private let roamLinesTier1 = [
        "和你待在一起，桌面都变得暖融融的呢~",
        "刚刚巡逻了一圈，一切井井有条 ✨"
    ]
    private let roamLinesTier2 = [
        "刚才认真做事的样子超赞的！",
        "需要一点灵感吗？把幸运星光分给你 🌟"
    ]
    private let roamLinesTier3 = [
        "有你在屏幕前，每一秒都闪闪发光 ✨",
        "无论多忙，我都会安静陪在你的桌面上~",
        "今天也是元气满满的好日子呀 💖"
    ]
    private let clickLinesBase = [
        "嗨~ 找我有什么事吗？",
        "收到信号！星核能量满格 ✨",
        "嘿嘿，被轻轻戳了一下，好开心~"
    ]
    private let clickLinesWarm = [
        "贴贴指尖~ 能量瞬间充满 ✨",
        "最喜欢你偶尔来打招呼啦 💖"
    ]
    private let typingCareLinesBase = [
        "检测到你正在专注输入，我在角落安静陪你 ✨",
        "思路全开！已为你开启安静护航模式~"
    ]
    private let typingCareLinesWarm = [
        "敲字节奏好流畅，今天状态超棒！",
        "专注的时光最闪耀，我在一旁替你加油 🌟"
    ]
    private let restYawnLines = [
        "呼~ 离开一会儿休息了吗？我也轻轻打个盹 💤",
        "记得远眺放松一下眼睛哦，我先帮你守着桌面 💤"
    ]
    private let welcomeBackLines = [
        "欢迎回来！休息好了就继续出发吧 ✨",
        "回来啦！我已经准备好继续陪伴咯 🌟"
    ]
    private let lateNightLinesTier01 = [
        "这么晚还在忙呀，辛苦了！记得早点休息哦 🌙",
        "夜色很深啦，要注意身体，别熬太晚 🌙"
    ]
    private let lateNightLinesTier2 = [
        "夜深啦~ 忙完这一段就去好好睡一觉吧 🌙"
    ]
    private let lateNightLinesTier3 = [
        "星光都快睡着啦，我陪你收尾这一段，早点休息哟 🌙✨"
    ]

    // Health reminder scheduler & persisted check-ins
    private var activeReminder: ReminderKind?
    private var remindersPaused = false
    private var waterIntervalMin = 45
    private var standupIntervalMin = 60
    private var nextWaterAt = Date().addingTimeInterval(45 * 60)
    private var nextStandupAt = Date().addingTimeInterval(60 * 60)
    private var waterCountToday = 0
    private var standupCountToday = 0
    private var checkinDay = ""
    private var waterSkippedDay = ""
    private var standupSkippedDay = ""
    private var isDiagnosticRun = false

    // Telemetry & CLI modes
    private var dumpFrameDirectory: URL?
    private var tickCount = 0
    private var ticksSinceLog = 0
    var drawCount = 0
    var drawNanos: Double = 0
    var tickNanos: Double = 0
    private var tickSamples = 0
    private var still = !(ProcessInfo.processInfo.environment["ORBPET_STILL"] ?? "").isEmpty

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        isDiagnosticRun = CommandLine.arguments.contains("--selftest") || CommandLine.arguments.contains("--dump-frame")
        soundEngine.suppressedForHeadless = isDiagnosticRun
        setupLog()
        resolveResourceDirectories()
        ensureExternalSkinsDirectory()

        guard loadBuiltInCatalog() else {
            showMissingAssetsAlert()
            return
        }
        scanExternalSkins()
        loadPreferences()
        configureDebugHooksFromEnvironment()

        guard let initialSpec = skinMap[skinId] ?? skinMap[defaultBuiltInSkinId] ?? allSkins.first,
              applySkin(initialSpec, preserveCenter: false, playEffects: false) else {
            showMissingAssetsAlert()
            return
        }

        setupPanel()
        setupBubble()
        setupStatusItem()

        if let i = CommandLine.arguments.firstIndex(of: "--dump-frame"), i + 1 < CommandLine.arguments.count {
            dumpFrameDirectory = URL(fileURLWithPath: CommandLine.arguments[i + 1], isDirectory: true)
            try? FileManager.default.createDirectory(at: dumpFrameDirectory!, withIntermediateDirectories: true)
        }

        activityToken = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
            reason: "OrbPet 60Hz desktop companion animation"
        )

        let hz = Double(ProcessInfo.processInfo.environment["ORBPET_HZ"] ?? "") ?? 60.0
        let src = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
        let intervalNs = max(1_000_000, Int((1_000_000_000.0 / hz).rounded()))
        src.schedule(deadline: .now(), repeating: .nanoseconds(intervalNs), leeway: .microseconds(250))
        src.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                self?.onTickTimer()
            }
        }
        src.resume()
        tickSource = src

        secondTimer = Timer(timeInterval: 1.0, target: self, selector: #selector(onSecondTimer), userInfo: nil, repeats: true)
        secondTimer.tolerance = 0.04
        RunLoop.main.add(secondTimer, forMode: .common)

        log("launched v1.0 cell=\(Int(cellW))x\(Int(cellH)) cols=\(cols) rows=\(rows) builtIn=\(builtInSkins.count) external=\(externalSkins.count) sounds=\(soundEngine.loadedCount) skin=\(skinId) chip=\(colorChip.rawValue) scale=\(String(format: "%.2f", scale)) mode=\(movementMode.rawValue) skinsDir=\(externalSkinsDir.path)")

        if dumpFrameDirectory != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.20) { [weak self] in self?.dumpFrames() }
            return
        }
        if CommandLine.arguments.contains("--selftest") {
            runSelfTest()
            return
        }
        if let testRemind = ProcessInfo.processInfo.environment["ORBPET_TEST_REMIND"]?.lowercased() {
            let kind: ReminderKind? = testRemind == "water" ? .water : (testRemind == "standup" ? .standup : nil)
            if let kind {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                    self?.triggerReminder(kind, manual: true)
                }
            }
        }
        if overrideTestContext != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                guard let self else { return }
                self.nextTypingCareAt = .distantPast
                self.nextLateNightCareAt = .distantPast
                self.pollWorkContext(now: Date())
            }
        }
        if let forced = forcedIntentEnv, !forced.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                _ = self?.triggerForcedIntent(forced, now: Date())
            }
        }
    }

    private func configureDebugHooksFromEnvironment() {
        let env = ProcessInfo.processInfo.environment
        if let tierStr = env["ORBPET_DEBUG_TIER"], let t = Int(tierStr) {
            debugTierOverride = min(max(t, 0), 3)
        }
        if let ctxStr = env["ORBPET_TEST_CONTEXT"]?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           let ctx = WorkContext(rawValue: ctxStr) {
            overrideTestContext = ctx
        }
        if let fi = env["ORBPET_FORCE_INTENT"]?.trimmingCharacters(in: .whitespacesAndNewlines), !fi.isEmpty {
            forcedIntentEnv = fi
        }
    }

    // MARK: - Built-In Assets, External Skin Packs & Preference Loading

    private func resolveResourceDirectories() {
        let fm = FileManager.default
        if let res = Bundle.main.resourceURL {
            let sp = res.appendingPathComponent("sprites", isDirectory: true)
            if fm.fileExists(atPath: sp.appendingPathComponent("catalog.json").path) {
                spritesDir = sp
            }
            let sn = res.appendingPathComponent("sounds", isDirectory: true)
            if fm.fileExists(atPath: sn.path) {
                soundsDir = sn
            }
        }
        let exeDir = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        let cwd = URL(fileURLWithPath: fm.currentDirectoryPath)
        if spritesDir == nil {
            for candidate in [
                exeDir.appendingPathComponent("assets/sprites"),
                cwd.appendingPathComponent("assets/sprites")
            ] where fm.fileExists(atPath: candidate.appendingPathComponent("catalog.json").path) {
                spritesDir = candidate
                break
            }
        }
        if soundsDir == nil {
            for candidate in [
                exeDir.appendingPathComponent("assets/sounds"),
                cwd.appendingPathComponent("assets/sounds")
            ] where fm.fileExists(atPath: candidate.path) {
                soundsDir = candidate
                break
            }
        }
    }

    private func ensureExternalSkinsDirectory() {
        let fm = FileManager.default
        if let envDir = ProcessInfo.processInfo.environment["ORBPET_SKINS_DIR"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !envDir.isEmpty {
            let expanded = (envDir as NSString).expandingTildeInPath
            externalSkinsDir = URL(fileURLWithPath: expanded, isDirectory: true)
        } else {
            externalSkinsDir = fm.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/OrbPet/Skins", isDirectory: true)
        }
        if !fm.fileExists(atPath: externalSkinsDir.path) {
            try? fm.createDirectory(at: externalSkinsDir, withIntermediateDirectories: true)
        }
    }

    private func loadBuiltInCatalog() -> Bool {
        let url = Bundle.main.url(forResource: "catalog", withExtension: "json", subdirectory: "sprites")
            ?? spritesDir?.appendingPathComponent("catalog.json")
        guard let u = url,
              let data = try? Data(contentsOf: u),
              let decoded = try? JSONDecoder().decode(BuiltInCatalog.self, from: data),
              !decoded.skins.isEmpty else { return false }

        let baseDir = u.deletingLastPathComponent()
        var loaded: [SkinSpec] = []
        for entry in decoded.skins {
            let imgName = entry.image ?? "\(entry.id).png"
            let imgURL = baseDir.appendingPathComponent(imgName)
            guard FileManager.default.fileExists(atPath: imgURL.path) else { continue }
            let spec = SkinSpec(
                id: entry.id,
                name: entry.name,
                isBuiltIn: true,
                packId: nil,
                packName: nil,
                groupId: nil,
                imageURL: imgURL,
                soundsDir: nil,
                cellSize: max(32, entry.cellSize ?? decoded.cellSize),
                cols: max(1, entry.cols ?? decoded.cols),
                rows: max(1, entry.rows ?? decoded.rows),
                rowNames: entry.rowNames ?? decoded.rowNames,
                scaleFactor: entry.scaleFactor ?? 1.0,
                fps: entry.fps ?? decoded.fps,
                stripGroundShadow: entry.stripGroundShadow ?? false,
                dialogue: entry.dialogue
            )
            loaded.append(spec)
        }
        guard !loaded.isEmpty else { return false }
        builtInSkins = loaded
        rebuildSkinMap()
        return true
    }

    private func scanExternalSkins() {
        let fm = FileManager.default
        var found: [SkinSpec] = []
        var foundPacks: [ExternalSkinPackMeta] = []
        let builtInIds = Set(builtInSkins.map(\.id))
        var seenIds = builtInIds

        func reserveUniqueId(preferred: String, fallbackPrefix: String) -> String {
            var candidate = preferred.trimmingCharacters(in: .whitespacesAndNewlines)
            if candidate.isEmpty { candidate = fallbackPrefix }
            if !seenIds.contains(candidate) {
                seenIds.insert(candidate)
                return candidate
            }
            var prefixed = "\(fallbackPrefix)_\(candidate)"
            if !seenIds.contains(prefixed) {
                seenIds.insert(prefixed)
                return prefixed
            }
            var suffix = 2
            while seenIds.contains("\(prefixed)_\(suffix)") {
                suffix += 1
            }
            prefixed = "\(prefixed)_\(suffix)"
            seenIds.insert(prefixed)
            return prefixed
        }

        func makeSkinSpec(
            id: String,
            name: String,
            packId: String?,
            packName: String?,
            groupId: String?,
            imageURL: URL,
            soundsDir: URL?,
            cellSizeOpt: Int?,
            colsOpt: Int?,
            rowsOpt: Int?,
            rowNamesOpt: [String]?,
            scaleFactorOpt: Double?,
            fpsOpt: Double?,
            stripShadowOpt: Bool?,
            dialogue: SkinDialogue?
        ) -> SkinSpec? {
            guard fm.fileExists(atPath: imageURL.path),
                  let rep = NSImageRep(contentsOf: imageURL),
                  rep.pixelsWide > 0, rep.pixelsHigh > 0 else {
                return nil
            }
            let rowsCount = max(1, rowsOpt ?? 1)
            let inferredCell = max(32, cellSizeOpt ?? (rep.pixelsHigh / rowsCount))
            let safeCell = min(inferredCell, min(rep.pixelsWide, rep.pixelsHigh))
            let inferredCols = max(1, colsOpt ?? max(1, rep.pixelsWide / max(1, safeCell)))
            let safeCols = max(1, min(inferredCols, rep.pixelsWide / max(1, safeCell)))
            let safeRows = max(1, min(rowsCount, rep.pixelsHigh / max(1, safeCell)))

            let defaultRowNames: [String] = safeRows >= 6
                ? ["down", "rightdown", "rightup", "downWalk", "rightdownWalk", "rightupWalk"]
                : (safeRows == 2 ? ["idle", "walk"] : ["idle"])

            let clampedScale = min(max(scaleFactorOpt ?? 1.0, 0.2), 3.0)
            let validFps: Double?
            if let f = fpsOpt, f > 0 {
                validFps = min(max(f, 1.0), 60.0)
            } else {
                validFps = nil
            }

            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let displayName = trimmedName.isEmpty ? id : trimmedName

            return SkinSpec(
                id: id,
                name: displayName,
                isBuiltIn: false,
                packId: packId,
                packName: packName,
                groupId: groupId,
                imageURL: imageURL,
                soundsDir: soundsDir,
                cellSize: safeCell,
                cols: safeCols,
                rows: safeRows,
                rowNames: rowNamesOpt ?? defaultRowNames,
                scaleFactor: clampedScale,
                fps: validFps,
                stripGroundShadow: stripShadowOpt ?? false,
                dialogue: dialogue
            )
        }

        guard let entries = try? fm.contentsOfDirectory(
            at: externalSkinsDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            externalSkins = []
            externalPacks = []
            rebuildSkinMap()
            return
        }

        let sortedDirs = entries.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        for dirURL in sortedDirs {
            let isDir = (try? dirURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard isDir else { continue }

            let folderName = dirURL.lastPathComponent
            let packURL = dirURL.appendingPathComponent("pack.json")
            let manifestURL = dirURL.appendingPathComponent("skin.json")

            if fm.fileExists(atPath: packURL.path) {
                guard let data = try? Data(contentsOf: packURL),
                      let pack = try? JSONDecoder().decode(SkinPackManifest.self, from: data),
                      !pack.skins.isEmpty else {
                    continue
                }

                let rawPackName = pack.packName?.trimmingCharacters(in: .whitespacesAndNewlines)
                let packName = (rawPackName?.isEmpty == false) ? rawPackName! : folderName

                let spritesRel = pack.spritesDir?.trimmingCharacters(in: .whitespacesAndNewlines)
                let spritesBaseDir: URL
                if let rel = spritesRel, !rel.isEmpty, rel != "." {
                    spritesBaseDir = dirURL.appendingPathComponent(rel, isDirectory: true)
                } else {
                    spritesBaseDir = dirURL
                }

                let soundsRel = pack.soundsDir?.trimmingCharacters(in: .whitespacesAndNewlines)
                let soundsCandidate = dirURL.appendingPathComponent((soundsRel?.isEmpty == false) ? soundsRel! : "sounds", isDirectory: true)
                var isSoundsDir: ObjCBool = false
                let hasSounds = fm.fileExists(atPath: soundsCandidate.path, isDirectory: &isSoundsDir) && isSoundsDir.boolValue
                let packSoundsDir: URL? = hasSounds ? soundsCandidate : nil

                var packSkinIds: [String] = []
                for entry in pack.skins {
                    let trimmedEntryId = entry.id.trimmingCharacters(in: .whitespacesAndNewlines)
                    let imgRaw = entry.image?.trimmingCharacters(in: .whitespacesAndNewlines)
                    let imgFileName = (imgRaw?.isEmpty == false) ? imgRaw! : "\(trimmedEntryId).png"
                    let imageURL = spritesBaseDir.appendingPathComponent(imgFileName)

                    guard fm.fileExists(atPath: imageURL.path) else { continue }
                    let uniqueId = reserveUniqueId(preferred: trimmedEntryId, fallbackPrefix: folderName)
                    let groupRaw = entry.group?.trimmingCharacters(in: .whitespacesAndNewlines)
                    let groupId = (groupRaw?.isEmpty == false) ? groupRaw : nil
                    let mergedDialogue = SkinDialogue.merge(base: pack.dialogue, override: entry.dialogue)

                    if let spec = makeSkinSpec(
                        id: uniqueId,
                        name: entry.name,
                        packId: folderName,
                        packName: packName,
                        groupId: groupId,
                        imageURL: imageURL,
                        soundsDir: packSoundsDir,
                        cellSizeOpt: entry.cellSize ?? pack.cellSize,
                        colsOpt: entry.cols ?? pack.cols,
                        rowsOpt: entry.rows ?? pack.rows,
                        rowNamesOpt: entry.rowNames ?? pack.rowNames,
                        scaleFactorOpt: entry.scaleFactor,
                        fpsOpt: entry.fps ?? pack.fps,
                        stripShadowOpt: entry.stripGroundShadow ?? pack.stripGroundShadow,
                        dialogue: mergedDialogue
                    ) {
                        found.append(spec)
                        packSkinIds.append(spec.id)
                    }
                }

                if !packSkinIds.isEmpty {
                    foundPacks.append(ExternalSkinPackMeta(
                        id: folderName,
                        name: packName,
                        groups: pack.groups ?? [],
                        skinIds: packSkinIds
                    ))
                }
                continue
            }

            if fm.fileExists(atPath: manifestURL.path) {
                guard let data = try? Data(contentsOf: manifestURL),
                      let manifest = try? JSONDecoder().decode(ExternalSkinManifest.self, from: data) else {
                    continue
                }

                let imageFile = manifest.image?.trimmingCharacters(in: .whitespacesAndNewlines)
                let imageURL = dirURL.appendingPathComponent((imageFile?.isEmpty == false) ? imageFile! : "spritesheet.png")
                guard fm.fileExists(atPath: imageURL.path) else { continue }

                let rawId = manifest.id?.trimmingCharacters(in: .whitespacesAndNewlines)
                let preferredId = (rawId?.isEmpty == false) ? rawId! : folderName
                let uniqueId = reserveUniqueId(preferred: preferredId, fallbackPrefix: "ext_\(folderName)")

                let rawName = manifest.name?.trimmingCharacters(in: .whitespacesAndNewlines)
                let displayName = (rawName?.isEmpty == false) ? rawName! : uniqueId
                let groupRaw = manifest.group?.trimmingCharacters(in: .whitespacesAndNewlines)
                let groupId = (groupRaw?.isEmpty == false) ? groupRaw : nil

                let soundsCandidate = dirURL.appendingPathComponent("sounds", isDirectory: true)
                var isSoundsDir: ObjCBool = false
                let hasSounds = fm.fileExists(atPath: soundsCandidate.path, isDirectory: &isSoundsDir) && isSoundsDir.boolValue

                if let spec = makeSkinSpec(
                    id: uniqueId,
                    name: displayName,
                    packId: nil,
                    packName: nil,
                    groupId: groupId,
                    imageURL: imageURL,
                    soundsDir: hasSounds ? soundsCandidate : nil,
                    cellSizeOpt: manifest.cellSize,
                    colsOpt: manifest.cols,
                    rowsOpt: manifest.rows,
                    rowNamesOpt: manifest.rowNames,
                    scaleFactorOpt: manifest.scaleFactor,
                    fpsOpt: manifest.fps,
                    stripShadowOpt: manifest.stripGroundShadow,
                    dialogue: manifest.dialogue
                ) {
                    found.append(spec)
                }
            }
        }

        externalSkins = found
        externalPacks = foundPacks
        rebuildSkinMap()
    }

    private func rebuildSkinMap() {
        var map: [String: SkinSpec] = [:]
        for s in builtInSkins { map[s.id] = s }
        for s in externalSkins { map[s.id] = s }
        skinMap = map
    }

    private func loadSheetImage(from url: URL) -> CGImage? {
        guard let raw = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        let w = raw.width, h = raw.height
        guard w > 0, h > 0 else { return nil }
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let c = CGContext(
                  data: nil, width: w, height: h,
                  bitsPerComponent: 8, bytesPerRow: w * 4,
                  space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return raw }
        c.draw(raw, in: CGRect(x: 0, y: 0, width: w, height: h))
        return c.makeImage() ?? raw
    }

    @discardableResult
    private func applySkin(_ spec: SkinSpec, preserveCenter: Bool, playEffects: Bool) -> Bool {
        guard let loaded = loadSheetImage(from: spec.imageURL) else { return false }
        let oldCenter: NSPoint? = (preserveCenter && panel != nil)
            ? NSPoint(x: spriteScreenRect.midX, y: spriteScreenRect.midY)
            : nil

        let effCell = max(1, min(spec.cellSize, min(loaded.width, loaded.height)))
        let effCols = max(1, min(spec.cols, loaded.width / effCell))
        let effRows = max(1, min(spec.rows, loaded.height / effCell))

        sheet = loaded
        activeSkin = spec
        skinId = spec.id
        cellW = CGFloat(effCell)
        cellH = CGFloat(effCell)
        cols = effCols
        rows = effRows

        // Safely reset animation indices for new skin dimensions
        row = 0
        facingBaseRow = 0
        facingMirrored = false
        mirrored = false
        frame = 0
        framePhase = 0.0

        clearCellCaches()
        auraCache.removeAll()
        soundEngine.preload(defaultSoundsDir: soundsDir, skinSoundsDir: spec.soundsDir)

        if !isDiagnosticRun {
            UserDefaults.standard.set(spec.id, forKey: "orbpet_skin")
        }

        if let panel, let view {
            let newSize = panelSize
            panel.setContentSize(newSize)
            view.frame = NSRect(origin: .zero, size: newSize)
            if let oldCenter {
                let newOrigin = NSPoint(x: oldCenter.x - spriteSize.width / 2, y: oldCenter.y - spriteSize.height / 2)
                setSpriteScreenOrigin(newOrigin)
            }
            if playEffects {
                soundEngine.play("switch", volume: 0.80)
                transformStart = Date()
                glowBoost = 1.0
                spawnBurst(count: 18, spread: 1.0, kind: .gold)
            }
            updateFrame()
        }
        return true
    }

    private func loadPreferences() {
        let ud = UserDefaults.standard
        let storedScale = ud.double(forKey: "orbpet_scale")
        scale = storedScale >= 0.4 && storedScale <= 2.0 ? CGFloat(storedScale) : 0.72

        let rawSkin = ud.string(forKey: "orbpet_skin") ?? defaultBuiltInSkinId
        skinId = skinMap[rawSkin] != nil ? rawSkin : defaultBuiltInSkinId
        if !isDiagnosticRun && skinId != rawSkin {
            ud.set(skinId, forKey: "orbpet_skin")
        }

        if let chipRaw = ud.string(forKey: "orbpet_colorChip"), let chip = ColorChip(rawValue: chipRaw) {
            colorChip = chip
        }
        if let modeRaw = ud.string(forKey: "orbpet_movementMode"), let mode = MovementMode(rawValue: modeRaw) {
            movementMode = mode
        }
        paused = ud.bool(forKey: "orbpet_paused")
        soundEngine.muted = ud.bool(forKey: "orbpet_muted")

        let wMin = ud.integer(forKey: "orbpet_waterIntervalMin")
        waterIntervalMin = [15, 30, 45, 60, 90].contains(wMin) ? wMin : 45
        let sMin = ud.integer(forKey: "orbpet_standupIntervalMin")
        standupIntervalMin = [15, 30, 45, 60, 90].contains(sMin) ? sMin : 60
        remindersPaused = ud.bool(forKey: "orbpet_remindersPaused")

        nextWaterAt = Date().addingTimeInterval(Double(waterIntervalMin) * 60)
        nextStandupAt = Date().addingTimeInterval(Double(standupIntervalMin) * 60)

        checkinDay = ud.string(forKey: "orbpet_checkinDay") ?? ""
        waterCountToday = ud.integer(forKey: "orbpet_waterCountToday")
        standupCountToday = ud.integer(forKey: "orbpet_standupCountToday")
        waterSkippedDay = ud.string(forKey: "orbpet_waterSkippedDay") ?? ""
        standupSkippedDay = ud.string(forKey: "orbpet_standupSkippedDay") ?? ""
        bondScore = max(0, ud.double(forKey: "orbpet_companionScore"))
        syncTodayCounters()
    }

    private func addBondPoints(_ delta: Double, reason: String) {
        guard delta > 0 else { return }
        let prevTier = effectiveBondTier
        bondScore += delta
        if !isDiagnosticRun {
            UserDefaults.standard.set(bondScore, forKey: "orbpet_companionScore")
        }
        let newTier = effectiveBondTier
        if newTier != prevTier {
            log("bond tier-shift \(prevTier)->\(newTier) score=\(String(format: "%.1f", bondScore)) reason=\(reason)")
        }
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private func todayKey() -> String {
        Self.dayFormatter.string(from: Date())
    }

    private func syncTodayCounters() {
        let today = todayKey()
        if checkinDay != today {
            checkinDay = today
            waterCountToday = 0
            standupCountToday = 0
            if !isDiagnosticRun {
                let ud = UserDefaults.standard
                ud.set(today, forKey: "orbpet_checkinDay")
                ud.set(0, forKey: "orbpet_waterCountToday")
                ud.set(0, forKey: "orbpet_standupCountToday")
            }
        }
    }

    private func showMissingAssetsAlert() {
        let a = NSAlert()
        a.messageText = "找不到 OrbPet 内置资源"
        a.informativeText = "请先运行 tools/generate_builtin_assets.py 和 build.sh 生成内置皮肤与音效。"
        a.alertStyle = .warning
        a.runModal()
        NSApp.terminate(nil)
    }

    // MARK: - Window, Bubble & Menu Setup

    private let padFactor: CGFloat = 1.32
    private var skinScaleFactor: CGFloat { CGFloat(activeSkin?.scaleFactor ?? 1.0) }
    private var effectiveScale: CGFloat { scale * skinScaleFactor }
    private var panelSize: NSSize { NSSize(width: (cellW * effectiveScale * padFactor).rounded(), height: (cellH * effectiveScale * padFactor).rounded()) }
    private var spriteSize: NSSize { NSSize(width: (cellW * effectiveScale).rounded(), height: (cellH * effectiveScale).rounded()) }
    private var spriteOriginInPanel: NSPoint {
        NSPoint(x: (panel.frame.width - spriteSize.width) / 2, y: (panel.frame.height - spriteSize.height) / 2)
    }
    private var spriteScreenRect: NSRect {
        NSRect(
            x: panel.frame.minX + (panel.frame.width - spriteSize.width) / 2,
            y: panel.frame.minY + (panel.frame.height - spriteSize.height) / 2,
            width: spriteSize.width,
            height: spriteSize.height
        )
    }

    private func setupPanel() {
        let size = panelSize
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = false
        panel.delegate = self

        view = PetView(frame: NSRect(origin: .zero, size: size))
        view.controller = self
        view.wantsLayer = true
        view.layer?.drawsAsynchronously = true
        panel.contentView = view

        let vf = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let start = NSPoint(x: vf.maxX - spriteSize.width - 28, y: vf.minY + spriteSize.height * 0.85)
        setSpriteScreenOrigin(start)
        panel.orderFrontRegardless()
        updateFrame()
    }

    private func setupBubble() {
        bubble = BubbleCardController()
        bubble.onDone = { [weak self] in self?.completeActiveReminder() }
        bubble.onSnooze = { [weak self] in self?.snoozeActiveReminder() }
        bubble.onSkip = { [weak self] in self?.skipActiveReminderToday() }
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: 20)
        statusItem.button?.image = statusIcon()
        let m = buildMenu()
        m.delegate = self
        statusItem.menu = m
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        syncTodayCounters()
        menu.removeAllItems()
        populateMenu(menu)
    }

    /// Clean original OrbPet status bar template icon (floating orb + tilted orbital ring + visor eyes)
    private func statusIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18))
        image.lockFocus()
        NSColor.black.setStroke()
        NSColor.black.setFill()

        // Tilted orbital ring
        let ring = NSBezierPath(ovalIn: NSRect(x: 1.0, y: 6.2, width: 16.0, height: 5.6))
        ring.lineWidth = 1.35
        let t = AffineTransform(translationByX: 9, byY: 9)
        var rot = AffineTransform(rotationByDegrees: 22)
        rot.prepend(AffineTransform(translationByX: -9, byY: -9))
        rot.append(t)
        ring.transform(using: rot)
        ring.stroke()

        // Central orb body
        NSBezierPath(ovalIn: NSRect(x: 3.6, y: 3.6, width: 10.8, height: 10.8)).fill()

        // Cut out two cute capsule eyes
        NSColor.clear.set()
        NSGraphicsContext.current?.compositingOperation = .clear
        NSBezierPath(roundedRect: NSRect(x: 6.1, y: 7.4, width: 1.9, height: 3.4), xRadius: 0.95, yRadius: 0.95).fill()
        NSBezierPath(roundedRect: NSRect(x: 10.0, y: 7.4, width: 1.9, height: 3.4), xRadius: 0.95, yRadius: 0.95).fill()

        image.unlockFocus()
        image.isTemplate = true
        return image
    }

    private func buildMenu() -> NSMenu {
        syncTodayCounters()
        let m = NSMenu()
        populateMenu(m)
        return m
    }

    private func populateMenu(_ m: NSMenu) {
        let currentName = activeSkin?.name ?? skinId
        let header = NSMenuItem(title: "OrbPet · \(currentName) (\(colorChip.title))", action: nil, keyEquivalent: "")
        header.isEnabled = false
        m.addItem(header)

        let stats = NSMenuItem(title: "今日打卡：💧 喝水 \(waterCountToday) 次  ｜  🧍 起身 \(standupCountToday) 次", action: nil, keyEquivalent: "")
        stats.isEnabled = false
        m.addItem(stats)
        m.addItem(.separator())

        // Movement modes
        let roamItem = NSMenuItem(title: "自由漫游", action: #selector(selectRoamMode), keyEquivalent: "")
        roamItem.target = self
        roamItem.state = (!paused && movementMode == .roam) ? .on : .off
        m.addItem(roamItem)

        let followItem = NSMenuItem(title: "跟随鼠标", action: #selector(selectFollowMode), keyEquivalent: "")
        followItem.target = self
        followItem.state = (!paused && movementMode == .follow) ? .on : .off
        m.addItem(followItem)

        let pauseItem = NSMenuItem(title: "暂停漫游", action: #selector(togglePause), keyEquivalent: "")
        pauseItem.target = self
        pauseItem.state = paused ? .on : .off
        m.addItem(pauseItem)
        m.addItem(.separator())

        // Skins submenu: Built-in + External custom skins + Folder / Hot-reload actions
        let skinsRoot = NSMenuItem(title: "外观与皮肤 (共 \(allSkins.count) 款)", action: nil, keyEquivalent: "")
        let skinsMenu = NSMenu()

        let builtInItem = NSMenuItem(title: "内置外观 (\(builtInSkins.count))", action: nil, keyEquivalent: "")
        let builtInSub = NSMenu()
        var builtInActive = false
        for spec in builtInSkins {
            let item = NSMenuItem(title: spec.name, action: #selector(selectSkin(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = spec.id
            if spec.id == skinId {
                item.state = .on
                builtInActive = true
            }
            builtInSub.addItem(item)
        }
        if builtInActive { builtInItem.state = .mixed }
        builtInItem.submenu = builtInSub
        skinsMenu.addItem(builtInItem)

        let externalItem = NSMenuItem(title: "自定义皮肤 (\(externalSkins.count))", action: nil, keyEquivalent: "")
        let externalSub = NSMenu()
        if externalSkins.isEmpty {
            let hint = NSMenuItem(title: "暂无自定义皮肤（放入皮肤文件夹后重载）", action: nil, keyEquivalent: "")
            hint.isEnabled = false
            externalSub.addItem(hint)
        } else {
            var extActive = false

            func makeSkinMenuItem(_ spec: SkinSpec) -> (item: NSMenuItem, active: Bool) {
                let item = NSMenuItem(title: spec.name, action: #selector(selectSkin(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = spec.id
                let isActive = (spec.id == skinId)
                if isActive { item.state = .on }
                return (item, isActive)
            }

            // 1. Standalone external skins (skin.json)
            let standalone = externalSkins.filter { $0.packId == nil }
            let ungroupedStandalone = standalone.filter { $0.groupId == nil }
            let groupedStandalone = standalone.filter { $0.groupId != nil }

            for spec in ungroupedStandalone {
                let res = makeSkinMenuItem(spec)
                if res.active { extActive = true }
                externalSub.addItem(res.item)
            }

            if !groupedStandalone.isEmpty {
                var groupOrder: [String] = []
                var groupBuckets: [String: [SkinSpec]] = [:]
                for spec in groupedStandalone {
                    guard let g = spec.groupId else { continue }
                    if groupBuckets[g] == nil {
                        groupOrder.append(g)
                        groupBuckets[g] = []
                    }
                    groupBuckets[g]?.append(spec)
                }
                for g in groupOrder {
                    guard let list = groupBuckets[g], !list.isEmpty else { continue }
                    let gItem = NSMenuItem(title: "\(g) (\(list.count))", action: nil, keyEquivalent: "")
                    let gSub = NSMenu()
                    var gActive = false
                    for spec in list {
                        let res = makeSkinMenuItem(spec)
                        if res.active { gActive = true }
                        gSub.addItem(res.item)
                    }
                    if gActive {
                        gItem.state = .mixed
                        extActive = true
                    }
                    gItem.submenu = gSub
                    externalSub.addItem(gItem)
                }
            }

            // 2. Multi-skin packs (pack.json)
            if !standalone.isEmpty && !externalPacks.isEmpty {
                externalSub.addItem(.separator())
            }

            for pack in externalPacks {
                let packSkins = pack.skinIds.compactMap { skinMap[$0] }
                guard !packSkins.isEmpty else { continue }

                let packItem = NSMenuItem(title: "\(pack.name) (\(packSkins.count))", action: nil, keyEquivalent: "")
                let packSub = NSMenu()
                var packActive = false

                var buckets: [(id: String, title: String, skins: [SkinSpec])] = []
                var knownGroupIds: Set<String> = []
                for g in pack.groups {
                    knownGroupIds.insert(g.id)
                    let members = packSkins.filter { $0.groupId == g.id }
                    if !members.isEmpty {
                        buckets.append((id: g.id, title: g.title, skins: members))
                    }
                }
                // Include any extra non-empty group IDs referenced by skins but not listed in pack.groups
                var extraOrder: [String] = []
                var extraMap: [String: [SkinSpec]] = [:]
                for spec in packSkins {
                    if let gid = spec.groupId, !knownGroupIds.contains(gid) {
                        if extraMap[gid] == nil {
                            extraOrder.append(gid)
                            extraMap[gid] = []
                        }
                        extraMap[gid]?.append(spec)
                    }
                }
                for gid in extraOrder {
                    if let members = extraMap[gid], !members.isEmpty {
                        buckets.append((id: gid, title: gid, skins: members))
                    }
                }
                let ungroupedInPack = packSkins.filter { $0.groupId == nil }

                if buckets.count > 1 {
                    for bucket in buckets {
                        let gItem = NSMenuItem(title: "\(bucket.title) (\(bucket.skins.count))", action: nil, keyEquivalent: "")
                        let gSub = NSMenu()
                        var gActive = false
                        for spec in bucket.skins {
                            let res = makeSkinMenuItem(spec)
                            if res.active { gActive = true }
                            gSub.addItem(res.item)
                        }
                        if gActive {
                            gItem.state = .mixed
                            packActive = true
                        }
                        gItem.submenu = gSub
                        packSub.addItem(gItem)
                    }
                    if !ungroupedInPack.isEmpty {
                        packSub.addItem(.separator())
                        for spec in ungroupedInPack {
                            let res = makeSkinMenuItem(spec)
                            if res.active { packActive = true }
                            packSub.addItem(res.item)
                        }
                    }
                } else {
                    for spec in packSkins {
                        let res = makeSkinMenuItem(spec)
                        if res.active { packActive = true }
                        packSub.addItem(res.item)
                    }
                }

                if packActive {
                    packItem.state = .mixed
                    extActive = true
                }
                packItem.submenu = packSub
                externalSub.addItem(packItem)
            }

            if extActive { externalItem.state = .mixed }
        }
        externalItem.submenu = externalSub
        skinsMenu.addItem(externalItem)

        skinsMenu.addItem(.separator())

        let openFolderItem = NSMenuItem(title: "打开皮肤文件夹…", action: #selector(openSkinsFolder), keyEquivalent: "")
        openFolderItem.target = self
        skinsMenu.addItem(openFolderItem)

        let reloadItem = NSMenuItem(title: "重新加载皮肤", action: #selector(reloadSkinsAction), keyEquivalent: "")
        reloadItem.target = self
        skinsMenu.addItem(reloadItem)

        skinsRoot.submenu = skinsMenu
        m.addItem(skinsRoot)

        // 5 Color Filters
        let chipRoot = NSMenuItem(title: "主题配色 (\(colorChip.title))", action: nil, keyEquivalent: "")
        let chipMenu = NSMenu()
        for chip in ColorChip.allCases {
            let item = NSMenuItem(title: chip.title, action: #selector(selectColorChip(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = chip.rawValue
            item.state = (chip == colorChip) ? .on : .off
            chipMenu.addItem(item)
        }
        chipRoot.submenu = chipMenu
        m.addItem(chipRoot)

        // Scale presets
        let sizeRoot = NSMenuItem(title: "体型大小", action: nil, keyEquivalent: "")
        let sizeMenu = NSMenu()
        for (label, val) in [
            ("小巧 (0.55x)", 0.55),
            ("紧凑 (0.65x)", 0.65),
            ("标准高清 (0.72x)", 0.72),
            ("偏大 (0.95x)", 0.95),
            ("超大 (1.25x)", 1.25)
        ] {
            let item = NSMenuItem(title: label, action: #selector(selectScale(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = CGFloat(val)
            item.state = abs(scale - CGFloat(val)) < 0.035 ? .on : .off
            sizeMenu.addItem(item)
        }
        sizeRoot.submenu = sizeMenu
        m.addItem(sizeRoot)
        m.addItem(.separator())

        // Health Reminders
        let remindWaterNow = NSMenuItem(title: "立即提醒喝水 💧", action: #selector(triggerWaterNow), keyEquivalent: "")
        remindWaterNow.target = self
        m.addItem(remindWaterNow)

        let remindStandNow = NSMenuItem(title: "立即提醒起身 🧍", action: #selector(triggerStandupNow), keyEquivalent: "")
        remindStandNow.target = self
        m.addItem(remindStandNow)

        let healthRoot = NSMenuItem(title: "健康提醒设置", action: nil, keyEquivalent: "")
        let healthMenu = NSMenu()

        let waterIntItem = NSMenuItem(title: "喝水间隔 (\(waterIntervalMin) 分钟)", action: nil, keyEquivalent: "")
        let waterSub = NSMenu()
        for mins in [15, 30, 45, 60, 90] {
            let item = NSMenuItem(title: "\(mins) 分钟", action: #selector(selectWaterInterval(_:)), keyEquivalent: "")
            item.target = self
            item.tag = mins
            item.state = (waterIntervalMin == mins) ? .on : .off
            waterSub.addItem(item)
        }
        waterIntItem.submenu = waterSub
        healthMenu.addItem(waterIntItem)

        let standIntItem = NSMenuItem(title: "起身间隔 (\(standupIntervalMin) 分钟)", action: nil, keyEquivalent: "")
        let standSub = NSMenu()
        for mins in [15, 30, 45, 60, 90] {
            let item = NSMenuItem(title: "\(mins) 分钟", action: #selector(selectStandupInterval(_:)), keyEquivalent: "")
            item.target = self
            item.tag = mins
            item.state = (standupIntervalMin == mins) ? .on : .off
            standSub.addItem(item)
        }
        standIntItem.submenu = standSub
        healthMenu.addItem(standIntItem)

        healthMenu.addItem(.separator())
        let pauseRemindItem = NSMenuItem(title: "暂停健康提醒", action: #selector(toggleRemindersPaused), keyEquivalent: "")
        pauseRemindItem.target = self
        pauseRemindItem.state = remindersPaused ? .on : .off
        healthMenu.addItem(pauseRemindItem)

        healthRoot.submenu = healthMenu
        m.addItem(healthRoot)

        // Sound Mute Toggle
        let muteItem = NSMenuItem(title: "静音音效", action: #selector(toggleMute), keyEquivalent: "")
        muteItem.target = self
        muteItem.state = soundEngine.muted ? .on : .off
        m.addItem(muteItem)

        m.addItem(.separator())
        let quitItem = NSMenuItem(title: "退出", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        m.addItem(quitItem)
    }

    // MARK: - Cached Cell Pipeline (Optional Shadow Stripping + Color Filter + 1:1 Device Bake)

    private func clearCellCaches() {
        cellCache.removeAll()
        deviceCellCache.removeAll()
    }

    private static let snowWhiteLumaLUT: [Float] = (0..<256).map { i in
        let luma = Float(i) / 255.0
        return 0.22 + 0.78 * powf(luma, 0.72)
    }

    private static let obsidianBlackLumaLUT: [Float] = (0..<256).map { i in
        let luma = Float(i) / 255.0
        return 0.12 + 0.27 * powf(luma, 1.55)
    }

    /// Optional 8-connected component scan for skins that explicitly opt into `stripGroundShadow: true`.
    private func stripGroundShadow(px: UnsafeMutablePointer<UInt8>, width w: Int, height h: Int) {
        let total = w * h
        let ratio = Double(w) / 192.0
        let areaRatio = ratio * ratio
        let minShadowY = min(h - 1, Int((115.0 * ratio).rounded()))
        let maxShadowH = Int((45.0 * ratio).rounded())
        let minShadowPx = max(16, Int((32.0 * areaRatio).rounded()))
        let maxShadowPx = Int((2500.0 * areaRatio).rounded())

        let seedRowFloor = max(0, minShadowY - 1)
        let startIdx = minShadowY * w
        let scanStart = seedRowFloor * w
        if shadowVisBuffer.count != total {
            shadowVisBuffer = [UInt8](repeating: 0, count: total)
        } else {
            shadowVisBuffer.withUnsafeMutableBufferPointer { buf in
                if let base = buf.baseAddress {
                    memset(base.advanced(by: scanStart), 0, total - scanStart)
                }
            }
        }
        if shadowQueueBuffer.capacity < 4096 {
            shadowQueueBuffer.reserveCapacity(4096)
        }

        for start in startIdx..<total {
            if shadowVisBuffer[start] != 0 || px[start * 4 + 3] == 0 { continue }
            shadowQueueBuffer.removeAll(keepingCapacity: true)
            shadowQueueBuffer.append(start)
            shadowVisBuffer[start] = 1

            var minX = w, maxX = 0, minY = h, maxY = 0
            var lumaSum = 0, satSum = 0
            var touchesUpperBody = false
            var head = 0
            while head < shadowQueueBuffer.count {
                let cur = shadowQueueBuffer[head]; head += 1
                let cy = cur / w, cx = cur % w
                if cy < minShadowY {
                    touchesUpperBody = true
                }
                if cx < minX { minX = cx }
                if cx > maxX { maxX = cx }
                if cy < minY { minY = cy }
                if cy > maxY { maxY = cy }

                let p = cur * 4
                let a = Int(px[p + 3])
                let r = a > 0 ? min(255, Int(px[p]) * 255 / a) : 0
                let g = a > 0 ? min(255, Int(px[p + 1]) * 255 / a) : 0
                let b = a > 0 ? min(255, Int(px[p + 2]) * 255 / a) : 0
                lumaSum += (r + g + b) / 3
                satSum += max(r, max(g, b)) - min(r, min(g, b))

                let yLo = max(seedRowFloor, cy - 1), yHi = min(h - 1, cy + 1)
                let xLo = max(0, cx - 1), xHi = min(w - 1, cx + 1)
                if yLo <= yHi && xLo <= xHi {
                    for ny in yLo...yHi {
                        let rowOff = ny * w
                        for nx in xLo...xHi {
                            let nidx = rowOff + nx
                            if shadowVisBuffer[nidx] == 0 && px[nidx * 4 + 3] > 0 {
                                shadowVisBuffer[nidx] = 1
                                shadowQueueBuffer.append(nidx)
                            }
                        }
                    }
                }
            }

            if touchesUpperBody { continue }
            let count = shadowQueueBuffer.count
            let compW = maxX - minX + 1
            let compH = maxY - minY + 1
            let avgLuma = lumaSum / count
            let avgSat = satSum / count

            if minY >= minShadowY && compH <= maxShadowH && compW >= compH
                && count >= minShadowPx && count <= maxShadowPx
                && avgLuma <= 65 && avgSat <= 18 {
                for idx in shadowQueueBuffer {
                    let p = idx * 4
                    px[p] = 0; px[p + 1] = 0; px[p + 2] = 0; px[p + 3] = 0
                }
            }
        }
    }

    private func processCell(_ rawCell: CGImage) -> CGImage {
        let needsShadowStrip = activeSkin?.stripGroundShadow ?? false
        if !needsShadowStrip && colorChip == .original {
            return rawCell
        }

        let w = max(1, Int(cellW)), h = max(1, Int(cellH))
        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let c = CGContext(
            data: nil, width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: w * 4,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let buf = c.data else { return rawCell }

        c.draw(rawCell, in: CGRect(x: 0, y: 0, width: w, height: h))
        let px = buf.assumingMemoryBound(to: UInt8.self)
        let total = w * h

        if needsShadowStrip {
            stripGroundShadow(px: px, width: w, height: h)
        }

        if colorChip != .original {
            for idx in 0..<total {
                let p = idx * 4
                let a8 = px[p + 3]
                if a8 == 0 { continue }
                let af = Float(a8) / 255.0
                let r = min(1.0, Float(px[p]) / (255.0 * af))
                let g = min(1.0, Float(px[p + 1]) / (255.0 * af))
                let b = min(1.0, Float(px[p + 2]) / (255.0 * af))

                let maxC = max(r, max(g, b))
                if maxC < 0.21 { continue }

                let minC = min(r, min(g, b))
                let sat = maxC > 0.001 ? (maxC - minC) / maxC : 0
                let luma = 0.299 * r + 0.587 * g + 0.114 * b

                let lumaIdx = min(255, max(0, Int((luma * 255.0).rounded())))
                var nr = r, ng = g, nb = b
                switch colorChip {
                case .original:
                    break
                case .snowWhite:
                    let lifted = Self.snowWhiteLumaLUT[lumaIdx]
                    let tr = min(1.0, lifted * 0.96 + 0.03)
                    let tg = min(1.0, lifted * 0.98 + 0.03)
                    let tb = min(1.0, lifted * 1.02 + 0.05)
                    nr = r * 0.16 + tr * 0.84
                    ng = g * 0.16 + tg * 0.84
                    nb = b * 0.18 + tb * 0.82
                case .obsidianBlack:
                    if sat < 0.22 {
                        let v = Self.obsidianBlackLumaLUT[lumaIdx]
                        nr = v * 0.94
                        ng = v * 0.97
                        nb = min(1.0, v * 1.06)
                    } else if luma < 0.74 {
                        let v = 0.15 + 0.36 * luma
                        nr = r * 0.32 + v * 0.62
                        ng = g * 0.36 + v * 0.64
                        nb = min(1.0, b * 0.42 + v * 0.68)
                    } else {
                        nr = min(1.0, luma * 0.76)
                        ng = min(1.0, luma * 0.96 + 0.03)
                        nb = min(1.0, luma * 1.04 + 0.05)
                    }
                case .auroraBlue:
                    if sat < 0.22 {
                        nr = luma * 0.44
                        ng = luma * 0.76
                        nb = min(1.0, luma * 0.98 + 0.04)
                    } else if luma > 0.80 {
                        nr = min(1.0, maxC * 0.65)
                        ng = min(1.0, maxC * 0.95 + 0.03)
                        nb = min(1.0, maxC * 1.04 + 0.04)
                    } else {
                        nr = maxC * 0.15
                        ng = min(1.0, maxC * 0.76)
                        nb = min(1.0, maxC * 1.04 + 0.03)
                    }
                case .crimson:
                    if sat < 0.22 {
                        nr = min(1.0, luma * 0.94 + 0.05)
                        ng = luma * 0.23
                        nb = luma * 0.27
                    } else if luma > 0.78 {
                        nr = min(1.0, maxC * 1.04 + 0.04)
                        ng = min(1.0, maxC * 0.50)
                        nb = min(1.0, maxC * 0.44)
                    } else {
                        nr = min(1.0, maxC * 1.02 + 0.04)
                        ng = maxC * 0.16
                        nb = maxC * 0.21
                    }
                }

                px[p]     = UInt8(min(255, max(0, Int((nr * af * 255.0).rounded()))))
                px[p + 1] = UInt8(min(255, max(0, Int((ng * af * 255.0).rounded()))))
                px[p + 2] = UInt8(min(255, max(0, Int((nb * af * 255.0).rounded()))))
            }
        }

        return c.makeImage() ?? rawCell
    }

    private func baseCellImage(row r: Int, frame f: Int) -> CGImage? {
        let safeRows = max(1, rows)
        let safeCols = max(1, cols)
        let clampedRow = min(max(r, 0), safeRows - 1)
        let clampedFrame = ((f % safeCols) + safeCols) % safeCols
        let key = CellCacheKey(row: clampedRow, frame: clampedFrame)
        if let hit = cellCache[key] { return hit }
        let cropRect = CGRect(x: CGFloat(clampedFrame) * cellW, y: CGFloat(clampedRow) * cellH, width: cellW, height: cellH)
        guard let raw = sheet?.cropping(to: cropRect) else { return nil }
        let processed = processCell(raw)
        if cellCache.count > 256 { cellCache.removeAll() }
        cellCache[key] = processed
        return processed
    }

    /// Pre-scaled, pre-mirrored 8-bit sRGB sprite at exact device pixel dimensions for 1:1 Retina blit.
    private func deviceCellImage(row r: Int, frame f: Int, mirrored m: Bool) -> CGImage? {
        let safeRows = max(1, rows)
        let safeCols = max(1, cols)
        let clampedRow = min(max(r, 0), safeRows - 1)
        let clampedFrame = ((f % safeCols) + safeCols) % safeCols
        let pxW = max(1, Int((spriteSize.width * backingScale).rounded()))
        let pxH = max(1, Int((spriteSize.height * backingScale).rounded()))
        let key = DeviceCellCacheKey(row: clampedRow, frame: clampedFrame, mirrored: m, pxW: pxW, pxH: pxH)
        if let hit = deviceCellCache[key] { return hit }
        guard let base = baseCellImage(row: clampedRow, frame: clampedFrame) else { return nil }

        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let c = CGContext(
            data: nil, width: pxW, height: pxH,
            bitsPerComponent: 8, bytesPerRow: pxW * 4,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return base }

        c.interpolationQuality = .high
        if m {
            c.translateBy(x: CGFloat(pxW), y: 0)
            c.scaleBy(x: -1, y: 1)
        }
        c.draw(base, in: CGRect(x: 0, y: 0, width: pxW, height: pxH))
        guard let made = c.makeImage() else { return base }
        if deviceCellCache.count > 340 { deviceCellCache.removeAll() }
        deviceCellCache[key] = made
        return made
    }

    private func auraImage(_ alpha: CGFloat) -> (CGImage, CGFloat)? {
        let bucket = max(0, min(16, Int((alpha / 0.015).rounded())))
        if bucket == 0 { return nil }
        let sidePt = (spriteSize.width * 1.15).rounded()
        let sidePx = max(16, Int((sidePt * backingScale).rounded()))
        let key = bucket * 10000 + sidePx
        if let hit = auraCache[key] { return (hit, sidePt) }
        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let c = CGContext(
            data: nil, width: sidePx, height: sidePx,
            bitsPerComponent: 8, bytesPerRow: sidePx * 4,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let a = CGFloat(bucket) * 0.015
        if let g = CGGradient(
            colorsSpace: cs,
            colors: [
                NSColor(calibratedRed: 0.72, green: 0.96, blue: 1.0, alpha: a * 0.80).cgColor,
                NSColor(calibratedRed: 0.30, green: 0.84, blue: 1.0, alpha: a * 0.42).cgColor,
                NSColor(calibratedRed: 0.18, green: 0.65, blue: 1.0, alpha: 0.0).cgColor
            ] as CFArray,
            locations: [0.0, 0.38, 0.76]
        ) {
            let mid = CGFloat(sidePx) / 2
            c.drawRadialGradient(g, startCenter: CGPoint(x: mid, y: mid), startRadius: 0,
                                 endCenter: CGPoint(x: mid, y: mid), endRadius: CGFloat(sidePx) * 0.48, options: [])
        }
        guard let made = c.makeImage() else { return nil }
        auraCache[key] = made
        return (made, sidePt)
    }

    // MARK: - Scene Drawing (1:1 Retina Blit + Crisp Aura, Rings, Star & Heart Particles)

    func drawScene(in ctx: CGContext, panelSize: NSSize, overrideRow: Int? = nil, overrideMirrored: Bool? = nil) {
        let drawRow = min(max(overrideRow ?? row, 0), max(0, rows - 1))
        let drawMirror = overrideMirrored ?? mirrored
        let origin = NSPoint(x: (panelSize.width - spriteSize.width) / 2, y: (panelSize.height - spriteSize.height) / 2)
        let cx0 = origin.x + spriteSize.width / 2
        let cy0 = origin.y + spriteSize.height / 2
        let bobY = overrideRow != nil ? 0 : (sin(glowPhase) * 2.2 * scale + extraOffsetY)

        ctx.saveGState()

        // 1. Subtle clean cyan hover aura behind OrbPet (1:1 device-pixel blit, zero resampling)
        let baseGlow: CGFloat = sleepy ? 0.036 : (workContext == .typing ? 0.068 : 0.085)
        let pulseGlow = 0.024 * sin(glowPhase * 1.1)
        let glowA = min(0.24, max(0, baseGlow + pulseGlow + glowBoost * 0.10))
        if let (aura, sidePt) = auraImage(glowA) {
            let ax = ((cx0 - sidePt / 2) * backingScale).rounded() / backingScale
            let ay = ((cy0 + bobY - sidePt / 2) * backingScale).rounded() / backingScale
            let devSide = CGFloat(aura.width) / backingScale
            ctx.interpolationQuality = .none
            ctx.draw(aura, in: CGRect(x: ax, y: ay, width: devSide, height: devSide))
        }

        // 2. Expanding radar / energy rings
        for ring in rings {
            let a = max(0, min(1, ring.life))
            if ring.warm {
                ctx.setStrokeColor(NSColor(calibratedRed: 1.0, green: 0.72, blue: 0.84, alpha: a * 0.62).cgColor)
            } else {
                ctx.setStrokeColor(NSColor(calibratedRed: 0.46, green: 0.94, blue: 1.0, alpha: a * 0.58).cgColor)
            }
            ctx.setLineWidth(1.6 * scale)
            let rx = ring.radius
            let ry = ring.radius * 0.82
            ctx.strokeEllipse(in: CGRect(x: cx0 - rx, y: cy0 + bobY - ry, width: rx * 2, height: ry * 2))
        }

        // 3. Transform / cheer pulse calculation
        var pulse: CGFloat = 1.0
        var flash: CGFloat = 0.0
        if let ts = transformStart {
            let p = min(Date().timeIntervalSince(ts) / 0.55, 1.0)
            pulse = 1.0 + 0.14 * CGFloat(sin(Double.pi * p))
            flash = CGFloat(1.0 - p) * 0.22
            if p >= 1.0 { transformStart = nil }
        }

        let totalAngle = overrideRow != nil ? 0 : (spin + tiltAngle)

        // 4. Crisp sprite draw (1:1 device-pixel blit in steady state; fast bilinear blit during spin/tilt/pulse)
        if let devImg = deviceCellImage(row: drawRow, frame: frame, mirrored: drawMirror) {
            let devW = CGFloat(devImg.width) / backingScale
            let devH = CGFloat(devImg.height) / backingScale
            if abs(totalAngle) < 0.001 && abs(pulse - 1.0) < 0.001 {
                let drawX = (origin.x * backingScale).rounded() / backingScale
                let drawY = ((origin.y + bobY) * backingScale).rounded() / backingScale
                ctx.interpolationQuality = .none
                ctx.draw(devImg, in: CGRect(x: drawX, y: drawY, width: devW, height: devH))
            } else {
                ctx.saveGState()
                ctx.interpolationQuality = .low
                ctx.translateBy(x: cx0, y: cy0 + bobY)
                ctx.rotate(by: totalAngle)
                ctx.scaleBy(x: pulse, y: pulse)
                ctx.draw(devImg, in: CGRect(x: -devW / 2, y: -devH / 2, width: devW, height: devH))
                ctx.restoreGState()
            }
        }

        // 5. Crisp particles (cyan orbs, gold stars, warm hearts)
        for s in sparks {
            let a = max(0, min(1, s.life))
            let r = s.size * (0.52 + 0.48 * a) * scale
            switch s.kind {
            case .cyan:
                ctx.setFillColor(NSColor(calibratedRed: 0.38, green: 0.90, blue: 1.0, alpha: a * 0.26).cgColor)
                ctx.fillEllipse(in: CGRect(x: s.p.x - r * 2.1, y: s.p.y - r * 2.1, width: r * 4.2, height: r * 4.2))
                ctx.setFillColor(NSColor(calibratedRed: 0.88, green: 1.0, blue: 1.0, alpha: a * 0.92).cgColor)
                ctx.fillEllipse(in: CGRect(x: s.p.x - r, y: s.p.y - r, width: r * 2, height: r * 2))
            case .gold:
                ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.32, alpha: a * 0.28).cgColor)
                ctx.fillEllipse(in: CGRect(x: s.p.x - r * 2.2, y: s.p.y - r * 2.2, width: r * 4.4, height: r * 4.4))
                drawStarParticle(in: ctx, center: s.p, radius: r * 1.45,
                                 color: NSColor(calibratedRed: 1.0, green: 0.95, blue: 0.62, alpha: a * 0.95).cgColor)
            case .warmHeart:
                drawHeartParticle(in: ctx, center: s.p, size: r * 1.65,
                                  color: NSColor(calibratedRed: 1.0, green: 0.56, blue: 0.74, alpha: a * 0.92).cgColor)
            }
        }

        // 6. Crisp transform ring flash
        if flash > 0.01 {
            let ringR = spriteSize.width * (0.44 + 0.22 * (1.0 - flash / 0.22))
            ctx.setStrokeColor(NSColor(calibratedRed: 0.70, green: 0.98, blue: 1.0, alpha: flash * 2.2).cgColor)
            ctx.setLineWidth(2.0 * scale)
            ctx.strokeEllipse(in: CGRect(x: cx0 - ringR, y: cy0 + bobY - ringR * 0.85, width: ringR * 2, height: ringR * 1.7))
        }

        ctx.restoreGState()
    }

    private func drawStarParticle(in ctx: CGContext, center: NSPoint, radius: CGFloat, color: CGColor) {
        let inner = radius * 0.38
        ctx.beginPath()
        for i in 0..<8 {
            let ang = CGFloat(i) * (.pi / 4)
            let rad = (i % 2 == 0) ? radius : inner
            let pt = CGPoint(x: center.x + cos(ang) * rad, y: center.y + sin(ang) * rad)
            if i == 0 { ctx.move(to: pt) } else { ctx.addLine(to: pt) }
        }
        ctx.closePath()
        ctx.setFillColor(color)
        ctx.fillPath()
    }

    private func drawHeartParticle(in ctx: CGContext, center: NSPoint, size: CGFloat, color: CGColor) {
        let s = max(1.5, size)
        let x = center.x, y = center.y
        ctx.beginPath()
        ctx.move(to: CGPoint(x: x, y: y - s * 0.85))
        ctx.addCurve(to: CGPoint(x: x - s, y: y + s * 0.25),
                     control1: CGPoint(x: x - s * 0.55, y: y - s * 0.45),
                     control2: CGPoint(x: x - s, y: y - s * 0.15))
        ctx.addCurve(to: CGPoint(x: x, y: y + s * 0.45),
                     control1: CGPoint(x: x - s, y: y + s * 0.80),
                     control2: CGPoint(x: x - s * 0.25, y: y + s * 0.80))
        ctx.addCurve(to: CGPoint(x: x + s, y: y + s * 0.25),
                     control1: CGPoint(x: x + s * 0.25, y: y + s * 0.80),
                     control2: CGPoint(x: x + s, y: y + s * 0.80))
        ctx.addCurve(to: CGPoint(x: x, y: y - s * 0.85),
                     control1: CGPoint(x: x + s, y: y - s * 0.15),
                     control2: CGPoint(x: x + s * 0.55, y: y - s * 0.45))
        ctx.closePath()
        ctx.setFillColor(color)
        ctx.fillPath()
    }

    private func updateFrame() {
        lastRedrawMediaTime = CACurrentMediaTime()
        view?.redraw()
    }

    // MARK: - Direction, Safe Single-Row Fallback & Animation Row Logic

    private func resolvedRow(baseRow: Int, walking: Bool) -> Int {
        if rows <= 1 { return 0 }
        if rows >= 6 {
            let b = min(max(baseRow, 0), 2)
            return walking ? min(rows - 1, b + 3) : b
        }
        if rows == 2 {
            return walking ? 1 : 0
        }
        return min(max(baseRow, 0), rows - 1)
    }

    private func resolvedFrameInterval(walking: Bool, fastWalk: Bool) -> TimeInterval {
        if let customFps = activeSkin?.fps, customFps > 0 {
            let mult: Double
            if sleepy {
                mult = 0.55
            } else if cheerUntil != nil || fastWalk {
                mult = 1.15
            } else if walking {
                mult = 1.05
            } else {
                mult = 1.0
            }
            let targetFps = min(60.0, max(2.0, customFps * mult))
            return 1.0 / targetFps
        }
        if sleepy { return 1.0 / 12.0 }
        if cheerUntil != nil || fastWalk { return 1.0 / 24.0 }
        return 1.0 / 22.0
    }

    private func setFacingImmediate(baseRow: Int, mirrored m: Bool, now: Date) {
        let clamped = rows <= 1 ? 0 : min(max(baseRow, 0), min(2, rows - 1))
        if facingBaseRow != clamped || facingMirrored != m {
            facingBaseRow = clamped
            facingMirrored = m
            lastFacingChangeAt = now
        }
    }

    private func decayTransientPose(dt: TimeInterval) {
        let k = CGFloat(exp(-12.0 * dt))
        extraOffsetY *= k
        tiltAngle *= k
        if abs(extraOffsetY) < 0.005 { extraOffsetY = 0 }
        if abs(tiltAngle) < 0.0005 { tiltAngle = 0 }
    }

    private func decayVelocity(dt: TimeInterval, rate: Double = 12.0) {
        let k = CGFloat(exp(-rate * dt))
        velocity.dx *= k
        velocity.dy *= k
        if hypot(velocity.dx, velocity.dy) < 0.25 {
            velocity = .zero
        }
    }

    private func updateDirectionAndRow(now: Date) {
        if let trick = activeTrick {
            switch trick.kind {
            case .scan, .peekNod, .chargeAura, .heartSpark, .doubleHopCheer:
                isWalkAnimActive = false
                row = resolvedRow(baseRow: facingBaseRow, walking: false)
                mirrored = facingMirrored
                state = trick.kind.rawValue
                frameInterval = resolvedFrameInterval(walking: false, fastWalk: true)
                return
            case .curiousApproach where trick.stage >= 1:
                isWalkAnimActive = false
                row = resolvedRow(baseRow: facingBaseRow, walking: false)
                mirrored = facingMirrored
                state = trick.kind.rawValue
                frameInterval = resolvedFrameInterval(walking: false, fastWalk: false)
                return
            default:
                break
            }
        }

        let spd = hypot(velocity.dx, velocity.dy)
        if dragging || paused || sleepy || activeReminder != nil {
            isWalkAnimActive = false
        } else if isWalkAnimActive {
            if spd < 8.0 { isWalkAnimActive = false }
        } else {
            if spd > 18.0 { isWalkAnimActive = true }
        }

        let canChangeFacing = now.timeIntervalSince(lastFacingChangeAt) >= 0.22

        if isWalkAnimActive {
            stationarySince = nil
            var desiredBase = facingBaseRow
            var desiredMirror = facingMirrored
            if rows <= 1 {
                desiredBase = 0
                if velocity.dx > 10 {
                    desiredMirror = false
                } else if velocity.dx < -10 {
                    desiredMirror = true
                }
            } else if abs(velocity.dx) < 14 && velocity.dy < -12 {
                desiredBase = 0
                desiredMirror = false
            } else {
                if velocity.dx > 10 {
                    desiredMirror = false
                } else if velocity.dx < -10 {
                    desiredMirror = true
                }
                if velocity.dy > 18 {
                    desiredBase = 2
                } else if velocity.dy < 4 {
                    desiredBase = 1
                } else if desiredBase == 0 && abs(velocity.dx) > 10 {
                    desiredBase = 1
                }
            }
            if canChangeFacing && (desiredBase != facingBaseRow || desiredMirror != facingMirrored) {
                facingBaseRow = rows <= 1 ? 0 : min(desiredBase, rows - 1)
                facingMirrored = desiredMirror
                lastFacingChangeAt = now
            }
            row = resolvedRow(baseRow: facingBaseRow, walking: true)
            mirrored = facingMirrored
            state = activeTrick?.kind.rawValue ?? "walk"
            frameInterval = resolvedFrameInterval(walking: true, fastWalk: spd > 130)
        } else {
            if stationarySince == nil { stationarySince = now }
            if activeReminder != nil || paused || sleepy {
                setFacingImmediate(baseRow: 0, mirrored: false, now: now)
            } else {
                var desiredBase = facingBaseRow
                var desiredMirror = facingMirrored
                if movementMode == .follow {
                    let dx = cachedMouse.x - currentSpriteOrigin.x - spriteSize.width / 2
                    if abs(dx) > 26 {
                        desiredBase = rows <= 1 ? 0 : 1
                        desiredMirror = dx < 0
                    } else if let st = stationarySince, now.timeIntervalSince(st) > 1.8 {
                        desiredBase = 0
                        desiredMirror = false
                    }
                } else if workContext == .typing {
                    let vf = currentVisibleFrame()
                    let onRightMargin = (currentSpriteOrigin.x + spriteSize.width / 2) > vf.midX
                    desiredBase = rows <= 1 ? 0 : 1
                    desiredMirror = onRightMargin
                } else if let st = stationarySince, now.timeIntervalSince(st) > 1.8 {
                    desiredBase = 0
                    desiredMirror = false
                }
                if canChangeFacing && (desiredBase != facingBaseRow || desiredMirror != facingMirrored) {
                    facingBaseRow = rows <= 1 ? 0 : min(desiredBase, rows - 1)
                    facingMirrored = desiredMirror
                    lastFacingChangeAt = now
                }
            }
            row = resolvedRow(baseRow: facingBaseRow, walking: false)
            mirrored = facingMirrored
            state = sleepy ? "sleep" : (cheerUntil != nil ? "cheer" : (workContext == .typing ? "accompany" : "idle"))
            frameInterval = resolvedFrameInterval(walking: false, fastWalk: false)
        }
    }

    // MARK: - 60Hz Main Tick & Tiered Redraw Loop

    @objc private func onTickTimer() {
        let t0 = CACurrentMediaTime()
        defer { tickNanos += CACurrentMediaTime() - t0; tickSamples += 1 }

        let now = Date()
        let dt = min(now.timeIntervalSince(lastUpdate), 0.05)
        lastUpdate = now
        tickCount += 1
        ticksSinceLog += 1

        if movementMode == .follow || tickCount % 3 == 0 {
            cachedMouse = NSEvent.mouseLocation
        }
        let mouse = cachedMouse
        if hypot(mouse.x - lastMousePoint.x, mouse.y - lastMousePoint.y) > 4 {
            lastMousePoint = mouse
            lastInteraction = now
            if sleepy && overrideTestContext != .rest {
                wakeFromRestWithHop(now: now, showWelcome: true)
            }
        }

        if spriteScreenRect.insetBy(dx: -8, dy: -8).contains(mouse) {
            if hoverSince == nil {
                hoverSince = now
                glowBoost = max(glowBoost, 0.35)
            }
            lastInteraction = now
            if !hoverGreeted, let hs = hoverSince, now.timeIntervalSince(hs) > 0.85, !dragging, !sleepy {
                hoverGreeted = true
                spawnBurst(count: 7, spread: 0.45, kind: effectiveBondTier >= 3 ? .warmHeart : .cyan)
            }
        } else {
            hoverSince = nil
            hoverGreeted = false
        }

        if let s = spinStart {
            let p = min(now.timeIntervalSince(s) / 0.76, 1.0)
            let eased = CGFloat(0.5 - 0.5 * cos(Double.pi * p))
            spin = 2 * .pi * eased
            if p >= 1.0 { spin = 0; spinStart = nil }
        }
        if let cu = cheerUntil, now >= cu { cheerUntil = nil }

        if !sparks.isEmpty {
            for i in sparks.indices.reversed() {
                sparks[i].life -= CGFloat(dt) * 1.65
                sparks[i].p.x += sparks[i].vx * CGFloat(dt)
                sparks[i].p.y += sparks[i].vy * CGFloat(dt)
                if sparks[i].life <= 0 { sparks.remove(at: i) }
            }
        }
        if !rings.isEmpty {
            for i in rings.indices.reversed() {
                rings[i].life -= CGFloat(dt) * 1.35
                let grow = (rings[i].maxRadius - rings[i].radius) * min(1, CGFloat(dt) * 5.2)
                rings[i].radius += max(22 * CGFloat(dt), grow)
                if rings[i].life <= 0 { rings.remove(at: i) }
            }
        }

        glowPhase += CGFloat(dt) * (sleepy ? 1.25 : 2.45)
        glowBoost = max(0, glowBoost - CGFloat(dt) * 0.85)

        if !dragging {
            if let js = jumpStart {
                decayTransientPose(dt: dt)
                decayVelocity(dt: dt)
                let p = min(now.timeIntervalSince(js) / 0.64, 1.0)
                let baseSpriteX = currentSpriteOrigin.x
                let newY = jumpBaseY + CGFloat(34.0 * sin(Double.pi * p))
                setSpriteScreenOrigin(NSPoint(x: baseSpriteX, y: newY))
                if p >= 1.0 {
                    jumpStart = nil
                    setSpriteScreenOrigin(NSPoint(x: baseSpriteX, y: jumpBaseY))
                }
            } else if let fu = flingUntil, now < fu {
                decayTransientPose(dt: dt)
                stepFling(dt: dt, now: now)
            } else if activeTrick != nil {
                stepActiveTrick(dt: dt, now: now)
            } else if !paused && !sleepy && !still {
                decayTransientPose(dt: dt)
                switch movementMode {
                case .roam:
                    stepRoam(dt: dt, now: now)
                case .follow:
                    stepFollowCursor(dt: dt)
                }
            } else {
                decayTransientPose(dt: dt)
                decayVelocity(dt: dt)
            }
        } else {
            decayTransientPose(dt: dt)
        }

        updateDirectionAndRow(now: now)

        // Advance sprite animation with continuous fractional phase (safe for any cols >= 1)
        let prevFrame = frame
        let safeCols = max(1, cols)
        if safeCols == 1 {
            framePhase = 0
            frame = 0
        } else {
            let fps = 1.0 / max(1.0 / 60.0, frameInterval)
            framePhase += dt * fps
            let colsD = Double(safeCols)
            if framePhase >= colsD || framePhase < 0 {
                framePhase = framePhase.truncatingRemainder(dividingBy: colsD)
                if framePhase < 0 { framePhase += colsD }
            }
            frame = min(safeCols - 1, max(0, Int(framePhase)))
        }
        let didAdvanceFrame = (frame != prevFrame)

        let isHighRateActive = dragging
            || hypot(velocity.dx, velocity.dy) > 6
            || abs(tiltAngle) > 0.002
            || abs(extraOffsetY) > 0.05
            || activeTrick != nil
            || jumpStart != nil
            || flingUntil != nil
            || spinStart != nil
            || transformStart != nil
            || !sparks.isEmpty
            || !rings.isEmpty

        let elapsedSinceDraw = t0 - lastRedrawMediaTime
        let shouldRedraw: Bool
        if isHighRateActive {
            shouldRedraw = true
        } else if sleepy {
            shouldRedraw = didAdvanceFrame || elapsedSinceDraw >= (1.0 / 12.0 - 0.004)
        } else {
            shouldRedraw = didAdvanceFrame || elapsedSinceDraw >= (1.0 / 24.0 - 0.003)
        }

        if shouldRedraw {
            updateFrame()
        }

        bubble.tick(now: now, anchorSpriteRect: spriteScreenRect, visibleFrame: currentVisibleFrame())
    }

    // MARK: - Work-Context Awareness (Zero Permission Prompts via CGEventSource)

    private func sampleSystemInputIdleSeconds() -> (keyIdle: TimeInterval, mouseIdle: TimeInterval, hour: Int) {
        if let forced = overrideTestContext {
            switch forced {
            case .typing:
                return (0.6, 12.0, 14)
            case .rest:
                return (130.0, 130.0, 15)
            case .latenight:
                return (1.2, 4.0, 23)
            case .normal:
                return (20.0, 3.0, 14)
            }
        }
        if isDiagnosticRun {
            return (12.0, 4.0, 14)
        }
        let kIdle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
        let mMove = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .mouseMoved)
        let mDown = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown)
        let mScroll = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .scrollWheel)
        let mIdle = min(mMove, min(mDown, mScroll))
        let hr = Calendar.current.component(.hour, from: Date())
        return (max(0, kIdle), max(0, mIdle), hr)
    }

    private func pollWorkContext(now: Date) {
        let sample = sampleSystemInputIdleSeconds()
        lastKeyIdleSec = sample.keyIdle
        lastMouseIdleSec = sample.mouseIdle
        let hour = sample.hour
        let isLateHour = (hour >= 22 || hour < 5)

        if overrideTestContext == .typing {
            typingSustainedSeconds = max(typingSustainedSeconds + 1, 16)
        } else if sample.keyIdle < 3.5 {
            typingSustainedSeconds += 1.0
        } else if sample.keyIdle > 9.0 {
            typingSustainedSeconds = 0
        } else {
            typingSustainedSeconds = max(0, typingSustainedSeconds - 0.5)
        }

        if sample.keyIdle < 90 || sample.mouseIdle < 90 {
            activeCompanionSecAccum += 1
            if activeCompanionSecAccum >= 60 {
                activeCompanionSecAccum = 0
                addBondPoints(isLateHour ? 2.0 : 1.0, reason: isLateHour ? "latenight_minute" : "active_minute")
            }
        }

        let prevContext = workContext
        let restThreshold = max(10.0, sleepAfter)

        if sample.keyIdle > restThreshold && sample.mouseIdle > restThreshold {
            if workContext != .rest {
                workContext = .rest
                enterRestState(now: now)
            }
            return
        }

        if prevContext == .rest || sleepy {
            wakeFromRestWithHop(now: now, showWelcome: !isDiagnosticRun)
        }

        if isLateHour && sample.keyIdle < 15.0 {
            workContext = .latenight
            if now >= nextLateNightCareAt && activeReminder == nil && !dragging {
                triggerLateNightCare(now: now)
            }
            if typingSustainedSeconds >= 12.0 {
                ensurePoliteMarginAccompaniment(now: now, allowBubble: false)
            }
            return
        }

        if typingSustainedSeconds >= 12.0 {
            if workContext != .typing {
                workContext = .typing
                log("context=typing sustained=\(Int(typingSustainedSeconds))s")
            }
            ensurePoliteMarginAccompaniment(now: now, allowBubble: true)
            return
        }

        if workContext != .normal {
            workContext = .normal
            politeMarginAnchor = nil
            log("context=normal")
        }
    }

    private func enterRestState(now: Date) {
        sleepy = true
        activeTrick = nil
        targetPoint = nil
        setFacingImmediate(baseRow: 0, mirrored: false, now: now)
        soundEngine.play("sleep", volume: 0.58)
        if activeReminder == nil && now >= nextRestYawnAt, let line = resolvedRestLines().randomElement() {
            nextRestYawnAt = now.addingTimeInterval(15 * 60)
            bubble.showSpeech(line, duration: 4.2, anchorSpriteRect: spriteScreenRect, visibleFrame: currentVisibleFrame())
        }
        log("context=rest sleepy=1 keyIdle=\(Int(lastKeyIdleSec))s mouseIdle=\(Int(lastMouseIdleSec))s")
    }

    private func wakeFromRestWithHop(now: Date, showWelcome: Bool) {
        let wasSleepy = sleepy || workContext == .rest
        sleepy = false
        if workContext == .rest { workContext = .normal }
        guard wasSleepy else { return }
        glowBoost = 0.68
        jumpBaseY = currentSpriteOrigin.y
        jumpStart = now
        spawnBurst(count: 9, spread: 0.55, kind: .gold)
        if showWelcome && activeReminder == nil && now >= nextWelcomeBackAt, let line = resolvedWelcomeBackLines().randomElement() {
            nextWelcomeBackAt = now.addingTimeInterval(8 * 60)
            bubble.showSpeech(line, duration: 3.5, anchorSpriteRect: spriteScreenRect, visibleFrame: currentVisibleFrame())
        }
        log("wake mini-hop")
    }

    private func ensurePoliteMarginAccompaniment(now: Date, allowBubble: Bool) {
        guard movementMode == .roam, !paused, !dragging, activeReminder == nil else { return }
        let vf = currentVisibleFrame()
        let marginBand: CGFloat = 68

        if politeMarginAnchor == nil {
            let preferLeft = cachedMouse.x > vf.midX
            let targetX = preferLeft ? (vf.minX + 22) : max(vf.minX + 22, vf.maxX - spriteSize.width - 22)
            let targetY = min(max(vf.minY + spriteSize.height * 0.65, spriteScreenRect.minY),
                              max(vf.minY + 24, vf.maxY - spriteSize.height - 48))
            politeMarginAnchor = NSPoint(x: targetX, y: targetY)
        }

        let cur = spriteScreenRect.origin
        let inLeftMargin = cur.x <= vf.minX + marginBand
        let inRightMargin = cur.x >= vf.maxX - spriteSize.width - marginBand
        if !(inLeftMargin || inRightMargin), let anchor = politeMarginAnchor, activeTrick == nil {
            targetPoint = anchor
            targetSpeed = 50
        }

        if allowBubble && now >= nextTypingCareAt && (effectiveBondTier >= 1 || overrideTestContext == .typing) {
            nextTypingCareAt = now.addingTimeInterval(Double.random(in: 12 * 60 ... 20 * 60))
            let pool = resolvedTypingPool(forTier: effectiveBondTier)
            if let line = pool.randomElement() {
                glowBoost = max(glowBoost, 0.45)
                spawnBurst(count: 6, spread: 0.4, kind: .cyan)
                bubble.showSpeech(line, duration: 4.4, anchorSpriteRect: spriteScreenRect, visibleFrame: currentVisibleFrame())
                log("typing-care bubble shown")
            }
        }
    }

    private func triggerLateNightCare(now: Date) {
        nextLateNightCareAt = now.addingTimeInterval(Double.random(in: 45 * 60 ... 60 * 60))
        addBondPoints(4.0, reason: "latenight_care")

        if movementMode == .roam && !paused {
            let vf = currentVisibleFrame()
            let ref = cachedMouse
            let offsetX: CGFloat = (ref.x > vf.midX) ? -135 : 135
            let dest = clampSpriteOrigin(NSPoint(
                x: ref.x + offsetX - spriteSize.width / 2,
                y: ref.y - spriteSize.height * 0.35
            ))
            activeTrick = nil
            targetPoint = dest
            targetSpeed = 58
        }

        soundEngine.play("reward", volume: 0.46)
        glowBoost = 0.78
        spawnBurst(count: 12, spread: 0.65, kind: effectiveBondTier >= 2 ? .warmHeart : .gold)

        let tier = effectiveBondTier
        let pool = resolvedLateNightPool(forTier: tier)
        if let line = pool.randomElement() {
            bubble.showSpeech(line, duration: 5.4, anchorSpriteRect: spriteScreenRect, visibleFrame: currentVisibleFrame())
        }
        log("latenight-care triggered bondTier=\(tier)")
    }

    // MARK: - Hidden Affinity Gating, Per-Skin Dialogue Resolution & Rich 14+ Behavior Engine

    func allowedBehaviors(forTier tier: Int) -> [BehaviorIntent] {
        BehaviorIntent.allCases.filter { $0.minimumBondTier <= tier }
    }

    private var activeDialogue: SkinDialogue? { activeSkin?.dialogue }

    private func resolvedLines(_ custom: [String]?, fallback: [String]) -> [String] {
        SkinDialogue.nonEmpty(custom) ?? fallback
    }

    private func resolvedText(_ custom: String?, fallback: String) -> String {
        SkinDialogue.nonEmpty(custom) ?? fallback
    }

    private func roamDialoguePool(forTier tier: Int) -> [String] {
        let customTier0 = SkinDialogue.nonEmpty(activeDialogue?.roamTier0) ?? SkinDialogue.nonEmpty(activeDialogue?.roam)
        var pool = customTier0 ?? roamLinesTier0
        if tier >= 1 { pool += resolvedLines(activeDialogue?.roamTier1, fallback: roamLinesTier1) }
        if tier >= 2 { pool += resolvedLines(activeDialogue?.roamTier2, fallback: roamLinesTier2) }
        if tier >= 3 { pool += resolvedLines(activeDialogue?.roamTier3, fallback: roamLinesTier3) }
        return pool
    }

    private func resolvedClickPool(forTier tier: Int) -> [String] {
        let base = resolvedLines(activeDialogue?.click, fallback: clickLinesBase)
        let warm = resolvedLines(activeDialogue?.clickWarm, fallback: clickLinesWarm)
        return tier >= 2 ? (base + warm) : base
    }

    private func resolvedTypingPool(forTier tier: Int) -> [String] {
        let base = resolvedLines(activeDialogue?.typing, fallback: typingCareLinesBase)
        let warm = resolvedLines(activeDialogue?.typingWarm, fallback: typingCareLinesWarm)
        return tier >= 2 ? (base + warm) : base
    }

    private func resolvedRestLines() -> [String] {
        resolvedLines(activeDialogue?.rest, fallback: restYawnLines)
    }

    private func resolvedWelcomeBackLines() -> [String] {
        resolvedLines(activeDialogue?.welcomeBack, fallback: welcomeBackLines)
    }

    private func resolvedLateNightPool(forTier tier: Int) -> [String] {
        let customT01 = SkinDialogue.nonEmpty(activeDialogue?.lateNightTier01) ?? SkinDialogue.nonEmpty(activeDialogue?.lateNight)
        let t01 = customT01 ?? lateNightLinesTier01
        let t2 = resolvedLines(activeDialogue?.lateNightTier2, fallback: lateNightLinesTier2)
        let t3 = resolvedLines(activeDialogue?.lateNightTier3, fallback: lateNightLinesTier3)
        if tier >= 3 {
            return t3 + t2
        } else if tier == 2 {
            return t2 + t01
        } else {
            return t01
        }
    }

    private func resolvedFollowOnLine() -> String {
        resolvedText(activeDialogue?.followOn, fallback: "跟随模式已开启，紧跟你的鼠标咯~")
    }

    private func resolvedReminderTitle(_ kind: ReminderKind) -> String {
        switch kind {
        case .water:
            return resolvedText(activeDialogue?.waterTitle, fallback: kind.title)
        case .standup:
            return resolvedText(activeDialogue?.standupTitle, fallback: kind.title)
        }
    }

    private func resolvedReminderBody(_ kind: ReminderKind) -> String {
        switch kind {
        case .water:
            return resolvedText(activeDialogue?.waterBody, fallback: kind.bodyText)
        case .standup:
            return resolvedText(activeDialogue?.standupBody, fallback: kind.bodyText)
        }
    }

    @discardableResult
    func triggerForcedIntent(_ rawName: String, now: Date = Date()) -> Bool {
        lastForcedIntentAt = now
        let norm = rawName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")

        switch norm {
        case "follow":
            movementMode = .follow
            paused = false
            sleepy = false
            activeTrick = nil
            log("intent forced=follow")
            return true
        case "sleep":
            enterRestState(now: now)
            log("intent forced=sleep")
            return true
        case "speech":
            if let line = roamDialoguePool(forTier: effectiveBondTier).randomElement() {
                bubble.showSpeech(line, duration: 4.0, anchorSpriteRect: spriteScreenRect, visibleFrame: currentVisibleFrame())
            }
            log("intent forced=speech")
            return true
        case "roam":
            movementMode = .roam
            paused = false
            sleepy = false
            activeTrick = nil
            scheduleRandomRoamDestination()
            log("intent forced=roam")
            return true
        default:
            break
        }

        if let match = BehaviorIntent.allCases.first(where: {
            $0.rawValue == norm || $0.rawValue.replacingOccurrences(of: "_", with: "") == norm.replacingOccurrences(of: "_", with: "")
        }) {
            sleepy = false
            startBehavior(match, now: now, forced: true)
            return true
        }
        log("intent unknown=\(rawName)")
        return false
    }

    private func scheduleRandomRoamDestination(wide: Bool = true) {
        let vf = currentVisibleFrame()
        let cur = currentSpriteOrigin
        let spanX: CGFloat = wide ? 340 : 210
        let spanY: CGFloat = wide ? 230 : 150
        let nx = min(max(cur.x + CGFloat.random(in: -spanX...spanX), vf.minX + 16), max(vf.minX + 16, vf.maxX - spriteSize.width - 16))
        let ny = min(max(cur.y + CGFloat.random(in: -spanY...spanY), vf.minY + 16), max(vf.minY + 16, vf.maxY - spriteSize.height - 24))
        targetPoint = NSPoint(x: nx, y: ny)
        targetSpeed = cruiseSpeed
    }

    private func startBehavior(_ kind: BehaviorIntent, now: Date, forced: Bool = false) {
        targetPoint = nil

        let vf = currentVisibleFrame()
        let cur = currentSpriteOrigin
        let preferRight = (cur.x - vf.minX) < (vf.maxX - spriteSize.width - cur.x)
        let dir: CGFloat = preferRight ? 1.0 : -1.0

        switch kind {
        case .roam:
            scheduleRandomRoamDestination(wide: true)
            return
        case .hover:
            setFacingImmediate(baseRow: 0, mirrored: false, now: now)
            nextIntent = now.addingTimeInterval(Double.random(in: 1.8...3.2))
            log("intent start=hover forced=\(forced ? 1 : 0)")
            return
        case .jump:
            jumpBaseY = cur.y
            jumpStart = now
            spawnBurst(count: 7, spread: 0.45, kind: .cyan)
            nextIntent = now.addingTimeInterval(Double.random(in: 1.8...3.4))
            log("intent start=jump forced=\(forced ? 1 : 0)")
            return
        case .spin:
            spinStart = now
            glowBoost = 0.75
            spawnBurst(count: 12, spread: 0.75, kind: .cyan)
            nextIntent = now.addingTimeInterval(Double.random(in: 2.0...3.6))
            log("intent start=spin forced=\(forced ? 1 : 0)")
            return
        case .scan:
            activeTrick = TrickRuntime(kind: .scan, startedAt: now, duration: 2.2, anchorOrigin: cur, secondaryOrigin: cur, dirSign: dir)
            spawnRing(maxRadius: spriteSize.width * 0.78)
        case .orbit:
            activeTrick = TrickRuntime(kind: .orbit, startedAt: now, duration: 2.8, anchorOrigin: clampSpriteOriginWithMargin(cur, marginX: 90, marginY: 54), secondaryOrigin: cur, dirSign: dir)
        case .figure8:
            activeTrick = TrickRuntime(kind: .figure8, startedAt: now, duration: 3.6, anchorOrigin: clampSpriteOriginWithMargin(cur, marginX: 96, marginY: 54), secondaryOrigin: cur, dirSign: dir)
        case .wallSlide:
            let nearLeft = (cur.x - vf.minX) <= (vf.maxX - spriteSize.width - cur.x)
            let edgeX = nearLeft ? (vf.minX + 18) : max(vf.minX + 18, vf.maxX - spriteSize.width - 18)
            let maxApproach: CGFloat = 220
            let rawDx = edgeX - cur.x
            let targetX = abs(rawDx) > maxApproach ? (cur.x + (rawDx > 0 ? maxApproach : -maxApproach)) : edgeX
            let edgeStart = clampSpriteOrigin(NSPoint(x: targetX, y: cur.y))
            let slideDelta: CGFloat = (cur.y < vf.midY) ? 185 : -185
            let edgeEnd = clampSpriteOrigin(NSPoint(x: targetX, y: cur.y + slideDelta))
            activeTrick = TrickRuntime(kind: .wallSlide, startedAt: now, duration: 3.6, anchorOrigin: edgeStart, secondaryOrigin: edgeEnd, slideStartOrigin: cur, dirSign: nearLeft ? -1 : 1)
        case .divePullup:
            let safeStart = clampSpriteOriginWithMargin(cur, marginX: 118, marginY: 88)
            let safeDir: CGFloat = (safeStart.x + 125 + spriteSize.width < vf.maxX - 12) ? 1.0 : -1.0
            activeTrick = TrickRuntime(kind: .divePullup, startedAt: now, duration: 2.3, anchorOrigin: safeStart, secondaryOrigin: cur, dirSign: safeDir)
        case .peekNod:
            activeTrick = TrickRuntime(kind: .peekNod, startedAt: now, duration: 2.0, anchorOrigin: cur, secondaryOrigin: cur, dirSign: dir)
        case .chargeAura:
            setFacingImmediate(baseRow: 0, mirrored: false, now: now)
            glowBoost = 0.85
            spawnRing(maxRadius: spriteSize.width * 0.72)
            activeTrick = TrickRuntime(kind: .chargeAura, startedAt: now, duration: 2.2, anchorOrigin: cur, secondaryOrigin: cur, dirSign: dir)
        case .curiousApproach:
            let m = cachedMouse
            let sideX: CGFloat = (m.x > vf.midX) ? -82 : 82
            let dest = clampSpriteOrigin(NSPoint(x: m.x + sideX - spriteSize.width / 2, y: m.y - spriteSize.height * 0.45))
            activeTrick = TrickRuntime(kind: .curiousApproach, startedAt: now, duration: 3.0, anchorOrigin: cur, secondaryOrigin: dest, dirSign: dir)
        case .doubleHopCheer:
            setFacingImmediate(baseRow: 0, mirrored: false, now: now)
            cheerUntil = now.addingTimeInterval(1.25)
            spawnBurst(count: 8, spread: 0.55, kind: .cyan)
            activeTrick = TrickRuntime(kind: .doubleHopCheer, startedAt: now, duration: 1.35, anchorOrigin: cur, secondaryOrigin: cur, dirSign: dir)
        case .spiralStar:
            let safeBase = clampSpriteOriginWithMargin(cur, marginX: 64, marginY: 92)
            glowBoost = 0.85
            activeTrick = TrickRuntime(kind: .spiralStar, startedAt: now, duration: 2.8, anchorOrigin: safeBase, secondaryOrigin: cur, dirSign: dir)
        case .heartSpark:
            setFacingImmediate(baseRow: 0, mirrored: false, now: now)
            glowBoost = 0.72
            spawnRing(maxRadius: spriteSize.width * 0.70, warm: true)
            activeTrick = TrickRuntime(kind: .heartSpark, startedAt: now, duration: 2.3, anchorOrigin: cur, secondaryOrigin: cur, dirSign: dir)
        }

        log("intent start=\(kind.rawValue) tier=\(effectiveBondTier) forced=\(forced ? 1 : 0)")
    }

    private func smoothBlendProgress(_ p: CGFloat, ramp: CGFloat = 5.0) -> CGFloat {
        let t = min(1.0, max(0.0, p * ramp))
        return 0.5 - 0.5 * cos(CGFloat.pi * t)
    }

    private func blendTilt(towards target: CGFloat, dt: TimeInterval, rate: Double = 14.0) {
        let alpha = CGFloat(1.0 - exp(-rate * dt))
        tiltAngle += (target - tiltAngle) * alpha
    }

    private func blendExtraOffsetY(towards target: CGFloat, dt: TimeInterval, rate: Double = 14.0) {
        let alpha = CGFloat(1.0 - exp(-rate * dt))
        extraOffsetY += (target - extraOffsetY) * alpha
    }

    private func stepActiveTrick(dt: TimeInterval, now: Date) {
        guard var trick = activeTrick else { return }
        let elapsed = now.timeIntervalSince(trick.startedAt)
        let p = min(max(elapsed / max(0.1, trick.duration), 0), 1.0)
        let prevOrigin = currentSpriteOrigin

        switch trick.kind {
        case .scan:
            decayVelocity(dt: dt)
            decayTransientPose(dt: dt)
            if p < 0.36 {
                setFacingImmediate(baseRow: 1, mirrored: true, now: now)
            } else if p < 0.62 {
                setFacingImmediate(baseRow: 0, mirrored: false, now: now)
            } else if p < 0.88 {
                setFacingImmediate(baseRow: 1, mirrored: false, now: now)
            } else {
                setFacingImmediate(baseRow: 0, mirrored: false, now: now)
            }
            if trick.stage == 0 && p >= 0.38 {
                trick.stage = 1
                spawnRing(maxRadius: spriteSize.width * 0.84)
                spawnBurst(count: 4, spread: 0.35, kind: .cyan)
            } else if trick.stage == 1 && p >= 0.74 {
                trick.stage = 2
                spawnRing(maxRadius: spriteSize.width * 0.84)
            }

        case .orbit:
            let rx: CGFloat = 66 * scale
            let ry: CGFloat = 42 * scale
            let theta = 2 * CGFloat.pi * CGFloat(p) * trick.dirSign
            let blend = smoothBlendProgress(CGFloat(p), ramp: 1.6)
            let base = NSPoint(
                x: trick.secondaryOrigin.x + (trick.anchorOrigin.x - trick.secondaryOrigin.x) * blend,
                y: trick.secondaryOrigin.y + (trick.anchorOrigin.y - trick.secondaryOrigin.y) * blend
            )
            let nx = base.x + rx * (cos(theta) - 1.0) * trick.dirSign
            let ny = base.y + ry * sin(theta)
            setSpriteScreenOrigin(NSPoint(x: nx, y: ny))
            updateVelocityFromDisplacement(from: prevOrigin, dt: dt)
            blendTilt(towards: -0.10 * max(-1, min(1, velocity.dx / 140)), dt: dt)
            blendExtraOffsetY(towards: 0, dt: dt)

        case .figure8:
            let ampX: CGFloat = 92 * max(0.7, min(1.05, scale * 1.2))
            let ampY: CGFloat = 44 * max(0.7, min(1.05, scale * 1.2))
            let theta = 2 * CGFloat.pi * CGFloat(p)
            let blend = smoothBlendProgress(CGFloat(p), ramp: 1.5)
            let center = NSPoint(
                x: trick.secondaryOrigin.x + (trick.anchorOrigin.x - trick.secondaryOrigin.x) * blend,
                y: trick.secondaryOrigin.y + (trick.anchorOrigin.y - trick.secondaryOrigin.y) * blend
            )
            let nx = center.x + ampX * sin(theta) * trick.dirSign
            let ny = center.y + ampY * sin(2 * theta)
            setSpriteScreenOrigin(NSPoint(x: nx, y: ny))
            updateVelocityFromDisplacement(from: prevOrigin, dt: dt)
            blendTilt(towards: -0.12 * max(-1, min(1, velocity.dx / 160)), dt: dt)
            blendExtraOffsetY(towards: 0, dt: dt)
            if elapsed - trick.lastTrailAt >= 0.13 {
                trick.lastTrailAt = elapsed
                spawnMote(kind: .cyan)
            }

        case .wallSlide:
            blendTilt(towards: 0, dt: dt)
            blendExtraOffsetY(towards: 0, dt: dt)
            if p < 0.34 {
                flyTowards(spriteTarget: trick.anchorOrigin, dt: dt, maxSpeed: 130) {}
                trick.slideStartOrigin = currentSpriteOrigin
            } else {
                if trick.stage == 0 {
                    trick.stage = 1
                    trick.slideStartOrigin = currentSpriteOrigin
                }
                let sp = CGFloat((p - 0.34) / 0.66)
                let eased = 0.5 - 0.5 * cos(CGFloat.pi * sp)
                let startPt = trick.slideStartOrigin
                let nx = startPt.x + (trick.anchorOrigin.x - startPt.x) * eased
                let ny = startPt.y + (trick.secondaryOrigin.y - startPt.y) * eased
                setSpriteScreenOrigin(NSPoint(x: nx, y: ny))
                updateVelocityFromDisplacement(from: prevOrigin, dt: dt)
                let inwardVx: CGFloat = (trick.dirSign < 0) ? 20 : -20
                let alpha = CGFloat(1.0 - exp(-12.0 * dt))
                velocity.dx += (inwardVx - velocity.dx) * alpha
            }

        case .divePullup:
            let blend = smoothBlendProgress(CGFloat(p), ramp: 1.5)
            let start = NSPoint(
                x: trick.secondaryOrigin.x + (trick.anchorOrigin.x - trick.secondaryOrigin.x) * blend,
                y: trick.secondaryOrigin.y + (trick.anchorOrigin.y - trick.secondaryOrigin.y) * blend
            )
            let easedX = 0.5 - 0.5 * cos(CGFloat.pi * CGFloat(p))
            let dx = 120 * trick.dirSign * easedX
            let dy: CGFloat
            let targetTilt: CGFloat
            if p < 0.52 {
                let t = CGFloat(p / 0.52)
                dy = -70 * sin(0.5 * CGFloat.pi * t)
                targetTilt = -0.18 * trick.dirSign * sin(CGFloat.pi * t)
            } else {
                let t = CGFloat((p - 0.52) / 0.48)
                dy = -70 * cos(0.5 * CGFloat.pi * t) + 32 * sin(CGFloat.pi * t)
                targetTilt = 0.15 * trick.dirSign * sin(CGFloat.pi * t)
                if trick.stage == 0 {
                    trick.stage = 1
                    glowBoost = 0.8
                    spawnBurst(count: 10, spread: 0.6, kind: .gold)
                }
            }
            setSpriteScreenOrigin(NSPoint(x: start.x + dx, y: start.y + dy))
            updateVelocityFromDisplacement(from: prevOrigin, dt: dt)
            blendTilt(towards: targetTilt, dt: dt, rate: 18.0)
            blendExtraOffsetY(towards: 0, dt: dt)

        case .peekNod:
            decayVelocity(dt: dt)
            if p < 0.34 {
                setFacingImmediate(baseRow: 1, mirrored: true, now: now)
                blendTilt(towards: 0.08 * sin(CGFloat.pi * CGFloat(p / 0.34)), dt: dt, rate: 18.0)
                blendExtraOffsetY(towards: 0, dt: dt, rate: 18.0)
            } else if p < 0.68 {
                setFacingImmediate(baseRow: 1, mirrored: false, now: now)
                blendTilt(towards: -0.08 * sin(CGFloat.pi * CGFloat((p - 0.34) / 0.34)), dt: dt, rate: 18.0)
                blendExtraOffsetY(towards: 0, dt: dt, rate: 18.0)
            } else {
                setFacingImmediate(baseRow: 0, mirrored: false, now: now)
                blendTilt(towards: 0, dt: dt, rate: 18.0)
                let np = CGFloat((p - 0.68) / 0.32)
                let nodTarget = -8.5 * scale * abs(sin(2 * CGFloat.pi * np))
                blendExtraOffsetY(towards: nodTarget, dt: dt, rate: 22.0)
                if trick.stage == 0 {
                    trick.stage = 1
                    glowBoost = 0.6
                    spawnBurst(count: 7, spread: 0.45, kind: .gold)
                }
            }

        case .chargeAura:
            decayVelocity(dt: dt)
            setFacingImmediate(baseRow: 0, mirrored: false, now: now)
            glowBoost = max(glowBoost, 0.55 + 0.45 * CGFloat(sin(Double.pi * p)))
            blendTilt(towards: 0, dt: dt)
            blendExtraOffsetY(towards: 5.0 * scale * CGFloat(sin(Double.pi * p)), dt: dt, rate: 18.0)
            if elapsed - trick.lastTrailAt >= 0.065 {
                trick.lastTrailAt = elapsed
                spawnRisingAuraParticles(count: 2)
            }
            if trick.stage == 0 && p >= 0.48 {
                trick.stage = 1
                spawnRing(maxRadius: spriteSize.width * 0.82)
            } else if trick.stage == 1 && p >= 0.90 {
                trick.stage = 2
                transformStart = now
                spawnBurst(count: 12, spread: 0.75, kind: .gold)
            }

        case .curiousApproach:
            blendExtraOffsetY(towards: 0, dt: dt)
            if p < 0.52 && trick.stage == 0 {
                blendTilt(towards: -0.08 * max(-1, min(1, velocity.dx / 150)), dt: dt)
                flyTowards(spriteTarget: trick.secondaryOrigin, dt: dt, maxSpeed: 155) {
                    trick.stage = 1
                }
            } else {
                if trick.stage == 0 { trick.stage = 1 }
                decayVelocity(dt: dt)
                let dx = cachedMouse.x - (currentSpriteOrigin.x + spriteSize.width / 2)
                setFacingImmediate(baseRow: 1, mirrored: dx < 0, now: now)
                let localP = CGFloat(max(0, (p - 0.52) / 0.48))
                let targetTilt = (facingMirrored ? 1 : -1) * 0.11 * sin(2 * CGFloat.pi * localP)
                blendTilt(towards: targetTilt, dt: dt, rate: 18.0)
                if trick.stage == 1 {
                    trick.stage = 2
                    spawnRing(maxRadius: spriteSize.width * 0.70)
                    spawnBurst(count: 5, spread: 0.4, kind: .cyan)
                }
            }

        case .doubleHopCheer:
            decayVelocity(dt: dt)
            setFacingImmediate(baseRow: 0, mirrored: false, now: now)
            blendExtraOffsetY(towards: 0, dt: dt)
            let hopY: CGFloat
            let targetTilt: CGFloat
            if p < 0.46 {
                let hp = CGFloat(p / 0.46)
                hopY = 26 * sin(CGFloat.pi * hp)
                targetTilt = 0.08 * sin(2 * CGFloat.pi * hp)
            } else {
                let hp = CGFloat((p - 0.46) / 0.54)
                hopY = 40 * sin(CGFloat.pi * hp)
                targetTilt = -0.10 * sin(2 * CGFloat.pi * hp)
                if trick.stage == 0 {
                    trick.stage = 1
                    glowBoost = 0.90
                    spawnBurst(count: 14, spread: 0.8, kind: .gold)
                }
            }
            setSpriteScreenOrigin(NSPoint(x: trick.anchorOrigin.x, y: trick.anchorOrigin.y + hopY))
            blendTilt(towards: targetTilt, dt: dt, rate: 20.0)

        case .spiralStar:
            let blend = smoothBlendProgress(CGFloat(p), ramp: 1.6)
            let base = NSPoint(
                x: trick.secondaryOrigin.x + (trick.anchorOrigin.x - trick.secondaryOrigin.x) * blend,
                y: trick.secondaryOrigin.y + (trick.anchorOrigin.y - trick.secondaryOrigin.y) * blend
            )
            let theta = 4 * CGFloat.pi * CGFloat(p) * trick.dirSign
            let rad = 48 * scale * sin(CGFloat.pi * CGFloat(p))
            let lift = 78 * sin(CGFloat.pi * CGFloat(p))
            setSpriteScreenOrigin(NSPoint(x: base.x + rad * cos(theta), y: base.y + lift))
            updateVelocityFromDisplacement(from: prevOrigin, dt: dt)
            blendTilt(towards: -0.12 * max(-1, min(1, velocity.dx / 150)), dt: dt)
            blendExtraOffsetY(towards: 0, dt: dt)
            glowBoost = max(glowBoost, 0.65)
            if elapsed - trick.lastTrailAt >= 0.06 {
                trick.lastTrailAt = elapsed
                spawnMote(kind: .gold)
            }

        case .heartSpark:
            decayVelocity(dt: dt)
            setFacingImmediate(baseRow: 0, mirrored: false, now: now)
            blendTilt(towards: 0.09 * CGFloat(sin(4 * Double.pi * p)), dt: dt, rate: 18.0)
            blendExtraOffsetY(towards: 7.0 * scale * CGFloat(sin(2 * Double.pi * p)), dt: dt, rate: 18.0)
            glowBoost = max(glowBoost, 0.58)
            if elapsed - trick.lastTrailAt >= 0.11 {
                trick.lastTrailAt = elapsed
                spawnHeartMote()
            }

        case .roam, .hover, .jump, .spin:
            break
        }

        if p >= 1.0 {
            activeTrick = nil
            nextIntent = now.addingTimeInterval(Double.random(in: 1.8...4.0))
        } else {
            activeTrick = trick
        }
    }

    private func updateVelocityFromDisplacement(from prev: NSPoint, dt: TimeInterval) {
        let cur = currentSpriteOrigin
        let inv = 1.0 / CGFloat(max(dt, 0.004))
        let instVx = (cur.x - prev.x) * inv
        let instVy = (cur.y - prev.y) * inv
        let alpha = CGFloat(1.0 - exp(-16.0 * dt))
        velocity = CGVector(
            dx: velocity.dx + (instVx - velocity.dx) * alpha,
            dy: velocity.dy + (instVy - velocity.dy) * alpha
        )
    }

    // MARK: - Roam, Cursor Follow & Fling Physics

    private func stepFling(dt: TimeInterval, now: Date) {
        var f = panel.frame
        f.origin.x += flingV.dx * CGFloat(dt)
        f.origin.y += flingV.dy * CGFloat(dt)
        let bx = clampPanelX(f.origin.x), by = clampPanelY(f.origin.y)
        if abs(bx - f.origin.x) > 0.5 { flingV.dx *= -0.55 }
        if abs(by - f.origin.y) > 0.5 { flingV.dy *= -0.55 }
        f.origin = NSPoint(x: bx.rounded(), y: by.rounded())
        panel.setFrameOrigin(f.origin)
        syncPreciseSpriteOriginFromPanel()
        velocity = flingV
        flingV.dx *= 0.93
        flingV.dy *= 0.93
        if hypot(flingV.dx, flingV.dy) < 32 {
            flingUntil = nil
            nextIntent = now.addingTimeInterval(Double.random(in: 1.0...2.4))
        }
    }

    private func stepRoam(dt: TimeInterval, now: Date) {
        if now >= nextSpeechAt {
            nextSpeechAt = now.addingTimeInterval(Double.random(in: 48...86))
            if workContext != .typing && activeReminder == nil && !isDiagnosticRun,
               let line = roamDialoguePool(forTier: effectiveBondTier).randomElement() {
                bubble.showSpeech(line, duration: 4.2, anchorSpriteRect: spriteScreenRect, visibleFrame: currentVisibleFrame())
            }
        }

        if let target = targetPoint {
            flyTowards(spriteTarget: target, dt: dt, maxSpeed: targetSpeed) {
                self.targetPoint = nil
                self.nextIntent = now.addingTimeInterval(Double.random(in: 1.6...4.0))
            }
            return
        } else {
            decayVelocity(dt: dt)
        }

        if let forced = forcedIntentEnv, !forced.isEmpty, now.timeIntervalSince(lastForcedIntentAt) > 4.2 {
            lastForcedIntentAt = now
            _ = triggerForcedIntent(forced, now: now)
            return
        }

        guard now >= nextIntent else { return }

        if workContext == .typing {
            let roll = Double.random(in: 0...1)
            if roll < 0.45 && effectiveBondTier >= 1 {
                startBehavior(.wallSlide, now: now)
            } else if roll < 0.72 && effectiveBondTier >= 2 {
                startBehavior(.peekNod, now: now)
            } else {
                startBehavior(.hover, now: now)
            }
            return
        }

        let tier = effectiveBondTier
        let roll = Double.random(in: 0...1)
        if roll < 0.48 {
            scheduleRandomRoamDestination(wide: roll < 0.24)
            return
        }
        if roll < 0.62 {
            startBehavior(.hover, now: now)
            return
        }

        let specials = allowedBehaviors(forTier: tier).filter { $0 != .roam && $0 != .hover }
        if let chosen = specials.randomElement() {
            startBehavior(chosen, now: now)
        } else {
            startBehavior(.jump, now: now)
        }
    }

    private func stepFollowCursor(dt: TimeInterval) {
        let vf = currentVisibleFrame()
        let mouse = cachedMouse
        let offsetX: CGFloat = (mouse.x + 74 + spriteSize.width / 2 > vf.maxX - 12) ? -74 : 74
        let offsetY: CGFloat = (mouse.y - 52 - spriteSize.height / 2 < vf.minY + 12) ? 52 : -52

        let desiredCenter = NSPoint(x: mouse.x + offsetX, y: mouse.y + offsetY)
        let desiredOrigin = clampSpriteOrigin(NSPoint(
            x: desiredCenter.x - spriteSize.width / 2,
            y: desiredCenter.y - spriteSize.height / 2
        ))

        let currentOrigin = currentSpriteOrigin
        let dx = desiredOrigin.x - currentOrigin.x
        let dy = desiredOrigin.y - currentOrigin.y
        let dist = hypot(dx, dy)

        if dist < 4.5 {
            decayVelocity(dt: dt, rate: 14.0)
            let nx = currentOrigin.x + velocity.dx * CGFloat(dt)
            let ny = currentOrigin.y + velocity.dy * CGFloat(dt)
            setSpriteScreenOrigin(NSPoint(x: nx, y: ny))
            return
        }

        let adaptiveSpeed = min(440, max(36, dist * 4.2))
        let desiredVx = dx / dist * adaptiveSpeed
        let desiredVy = dy / dist * adaptiveSpeed
        let alpha = CGFloat(1.0 - exp(-14.0 * dt))
        velocity.dx += (desiredVx - velocity.dx) * alpha
        velocity.dy += (desiredVy - velocity.dy) * alpha

        let stepX = velocity.dx * CGFloat(dt)
        let stepY = velocity.dy * CGFloat(dt)
        setSpriteScreenOrigin(NSPoint(x: currentOrigin.x + stepX, y: currentOrigin.y + stepY))
    }

    private func flyTowards(spriteTarget: NSPoint, dt: TimeInterval, maxSpeed: CGFloat, onArrive: () -> Void) {
        let current = currentSpriteOrigin
        let dx = spriteTarget.x - current.x
        let dy = spriteTarget.y - current.y
        let dist = hypot(dx, dy)
        if dist < 3.0 {
            onArrive()
            return
        }
        let ramp = min(1.0, max(0.18, dist / 28.0))
        let desiredSpeed = maxSpeed * ramp
        let desiredVx = dx / dist * desiredSpeed
        let desiredVy = dy / dist * desiredSpeed
        let alpha = CGFloat(1.0 - exp(-12.0 * dt))
        velocity.dx += (desiredVx - velocity.dx) * alpha
        velocity.dy += (desiredVy - velocity.dy) * alpha

        let sx = velocity.dx * CGFloat(dt)
        let sy = velocity.dy * CGFloat(dt)
        setSpriteScreenOrigin(NSPoint(x: current.x + sx, y: current.y + sy))
    }

    // MARK: - 1-Second Heartbeat: Work-Context Poll + Health Reminder Scheduler + Telemetry

    @objc private func onSecondTimer() {
        let now = Date()
        syncTodayCounters()
        pollWorkContext(now: now)
        checkScheduledReminders()
        logPosition()
    }

    private func checkScheduledReminders() {
        guard !remindersPaused, activeReminder == nil, !isDiagnosticRun else { return }
        let now = Date()
        let today = todayKey()

        if now >= nextWaterAt {
            if waterSkippedDay == today {
                nextWaterAt = now.addingTimeInterval(Double(waterIntervalMin) * 60)
            } else {
                triggerReminder(.water, manual: false)
                return
            }
        }
        if now >= nextStandupAt {
            if standupSkippedDay == today {
                nextStandupAt = now.addingTimeInterval(Double(standupIntervalMin) * 60)
            } else {
                triggerReminder(.standup, manual: false)
            }
        }
    }

    func triggerReminder(_ kind: ReminderKind, manual: Bool) {
        syncTodayCounters()
        let now = Date()
        activeReminder = kind
        sleepy = false
        activeTrick = nil
        targetPoint = nil
        setFacingImmediate(baseRow: 0, mirrored: false, now: now)
        glowBoost = 0.85
        spawnBurst(count: 10, spread: 0.65, kind: .cyan)
        soundEngine.play(kind.soundName, volume: 0.82)

        let count = (kind == .water) ? waterCountToday : standupCountToday
        bubble.showReminder(
            kind: kind,
            title: resolvedReminderTitle(kind),
            body: resolvedReminderBody(kind),
            todayCount: count,
            anchorSpriteRect: spriteScreenRect,
            visibleFrame: currentVisibleFrame()
        )
        log("reminder triggered type=\(kind.rawValue) manual=\(manual) todayCount=\(count)")
    }

    func completeActiveReminder() {
        guard let kind = activeReminder else { return }
        syncTodayCounters()
        activeReminder = nil
        let now = Date()

        let updatedCount: Int
        switch kind {
        case .water:
            waterCountToday += 1
            updatedCount = waterCountToday
            nextWaterAt = now.addingTimeInterval(Double(waterIntervalMin) * 60)
            if !isDiagnosticRun {
                UserDefaults.standard.set(checkinDay, forKey: "orbpet_checkinDay")
                UserDefaults.standard.set(waterCountToday, forKey: "orbpet_waterCountToday")
            }
        case .standup:
            standupCountToday += 1
            updatedCount = standupCountToday
            nextStandupAt = now.addingTimeInterval(Double(standupIntervalMin) * 60)
            if !isDiagnosticRun {
                UserDefaults.standard.set(checkinDay, forKey: "orbpet_checkinDay")
                UserDefaults.standard.set(standupCountToday, forKey: "orbpet_standupCountToday")
            }
        }

        addBondPoints(8.0, reason: "checkin_\(kind.rawValue)")

        soundEngine.playCheckinCheer()
        cheerUntil = now.addingTimeInterval(2.4)
        spinStart = now
        jumpBaseY = currentSpriteOrigin.y
        jumpStart = now
        glowBoost = 1.0
        transformStart = now
        spawnBurst(count: 20, spread: 1.0, kind: effectiveBondTier >= 3 ? .warmHeart : .gold)
        updateFrame()

        bubble.hide()
        let label = kind == .water ? "喝水" : "起身"
        bubble.showSpeech("太棒啦！今日\(label)打卡 \(updatedCount) 次 ✨ 活力满满！", duration: 3.4,
                          anchorSpriteRect: spriteScreenRect, visibleFrame: currentVisibleFrame())
        log("reminder completed type=\(kind.rawValue) count=\(updatedCount)")
    }

    func snoozeActiveReminder() {
        guard let kind = activeReminder else { return }
        activeReminder = nil
        let snoozeTarget = Date().addingTimeInterval(10 * 60)
        switch kind {
        case .water: nextWaterAt = snoozeTarget
        case .standup: nextStandupAt = snoozeTarget
        }
        bubble.hide()
        bubble.showSpeech("好的~ 10 分钟后再来提醒你哦！", duration: 2.4,
                          anchorSpriteRect: spriteScreenRect, visibleFrame: currentVisibleFrame())
        log("reminder snoozed type=\(kind.rawValue) minutes=10")
    }

    func skipActiveReminderToday() {
        guard let kind = activeReminder else { return }
        activeReminder = nil
        let today = todayKey()
        switch kind {
        case .water:
            waterSkippedDay = today
            nextWaterAt = Date().addingTimeInterval(Double(waterIntervalMin) * 60)
            if !isDiagnosticRun { UserDefaults.standard.set(today, forKey: "orbpet_waterSkippedDay") }
        case .standup:
            standupSkippedDay = today
            nextStandupAt = Date().addingTimeInterval(Double(standupIntervalMin) * 60)
            if !isDiagnosticRun { UserDefaults.standard.set(today, forKey: "orbpet_standupSkippedDay") }
        }
        bubble.hide()
        log("reminder skipped_today type=\(kind.rawValue) day=\(today)")
    }

    // MARK: - Geometry, Clamping & Particle Spawners

    private var currentSpriteOrigin: NSPoint {
        hasPreciseSpriteOrigin ? preciseSpriteOrigin : spriteScreenRect.origin
    }

    private func syncPreciseSpriteOriginFromPanel() {
        preciseSpriteOrigin = spriteScreenRect.origin
        hasPreciseSpriteOrigin = true
    }

    private func setSpriteScreenOrigin(_ origin: NSPoint) {
        let p = clampSpriteOrigin(origin)
        preciseSpriteOrigin = p
        hasPreciseSpriteOrigin = true
        let padX = (panel.frame.width - spriteSize.width) / 2
        let padY = (panel.frame.height - spriteSize.height) / 2
        let targetPanelOrigin = NSPoint(x: (p.x - padX).rounded(), y: (p.y - padY).rounded())
        if panel.frame.origin != targetPanelOrigin {
            panel.setFrameOrigin(targetPanelOrigin)
        }
    }

    private func clampSpriteOrigin(_ p: NSPoint) -> NSPoint {
        let vf = currentVisibleFrame()
        return NSPoint(
            x: min(max(p.x, vf.minX), max(vf.minX, vf.maxX - spriteSize.width)),
            y: min(max(p.y, vf.minY), max(vf.minY, vf.maxY - spriteSize.height))
        )
    }

    private func clampSpriteOriginWithMargin(_ p: NSPoint, marginX: CGFloat, marginY: CGFloat) -> NSPoint {
        let vf = currentVisibleFrame()
        let loX = vf.minX + marginX
        let hiX = max(loX, vf.maxX - spriteSize.width - marginX)
        let loY = vf.minY + marginY
        let hiY = max(loY, vf.maxY - spriteSize.height - marginY)
        return NSPoint(x: min(max(p.x, loX), hiX), y: min(max(p.y, loY), hiY))
    }

    private func clampPanelX(_ x: CGFloat) -> CGFloat {
        let vf = currentVisibleFrame()
        let padX = (panel.frame.width - spriteSize.width) / 2
        let lo = vf.minX - padX
        let hi = max(lo, vf.maxX - spriteSize.width - padX)
        return min(max(x, lo), hi)
    }

    private func clampPanelY(_ y: CGFloat) -> CGFloat {
        let vf = currentVisibleFrame()
        let padY = (panel.frame.height - spriteSize.height) / 2
        let lo = vf.minY - padY
        let hi = max(lo, vf.maxY - spriteSize.height - padY)
        return min(max(y, lo), hi)
    }

    func spriteHitTest(_ p: NSPoint) -> Bool {
        let r = NSRect(origin: spriteOriginInPanel, size: spriteSize).insetBy(dx: -6, dy: -6)
        return r.contains(p)
    }

    private var vfCache: (rect: NSRect, at: Date)?
    private func currentVisibleFrame() -> NSRect {
        let now = Date()
        if let c = vfCache, now.timeIntervalSince(c.at) < 2.0 { return c.rect }
        let center = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        let r = (NSScreen.screens.first { $0.frame.contains(center) } ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        vfCache = (r, now)
        return r
    }

    private func spawnBurst(count: Int, spread: CGFloat, kind: SparkKind = .cyan) {
        let cx = panelSize.width / 2, cy = panelSize.height / 2
        for i in 0..<count {
            let a = CGFloat.random(in: 0...(2 * .pi))
            let r0 = CGFloat.random(in: 4...18) * spread * scale
            let spd = CGFloat.random(in: 20...56) * spread * scale
            let itemKind: SparkKind = (kind == .gold && i % 2 == 1) ? .cyan : kind
            sparks.append(Spark(
                p: NSPoint(x: cx + cos(a) * r0, y: cy + sin(a) * r0),
                vx: cos(a) * spd,
                vy: sin(a) * spd + 10,
                life: CGFloat.random(in: 0.58...1.0),
                size: i % 3 == 0 ? CGFloat.random(in: 2.3...3.2) : CGFloat.random(in: 1.6...2.2),
                kind: itemKind
            ))
        }
        if sparks.count > 56 { sparks.removeFirst(sparks.count - 56) }
    }

    private func spawnMote(kind: SparkKind) {
        let cx = panelSize.width / 2, cy = panelSize.height / 2
        let ox = CGFloat.random(in: -18...18) * scale
        let oy = CGFloat.random(in: -18...18) * scale
        sparks.append(Spark(
            p: NSPoint(x: cx + ox, y: cy + oy),
            vx: -velocity.dx * 0.12 + CGFloat.random(in: -10...10),
            vy: -velocity.dy * 0.12 + CGFloat.random(in: 6...20),
            life: CGFloat.random(in: 0.65...0.95),
            size: CGFloat.random(in: 1.9...2.8),
            kind: kind
        ))
        if sparks.count > 56 { sparks.removeFirst(sparks.count - 56) }
    }

    private func spawnRisingAuraParticles(count: Int) {
        let cx = panelSize.width / 2, cy = panelSize.height / 2
        for i in 0..<count {
            let xOff = CGFloat.random(in: -44...44) * scale
            let yOff = CGFloat.random(in: -46...8) * scale
            sparks.append(Spark(
                p: NSPoint(x: cx + xOff, y: cy + yOff),
                vx: -xOff * 0.45,
                vy: CGFloat.random(in: 54...96) * scale,
                life: CGFloat.random(in: 0.65...1.0),
                size: CGFloat.random(in: 2.0...3.0),
                kind: i % 2 == 0 ? .gold : .cyan
            ))
        }
        if sparks.count > 56 { sparks.removeFirst(sparks.count - 56) }
    }

    private func spawnHeartMote() {
        let cx = panelSize.width / 2, cy = panelSize.height / 2
        let xOff = CGFloat.random(in: -34...34) * scale
        let yOff = CGFloat.random(in: -10...24) * scale
        sparks.append(Spark(
            p: NSPoint(x: cx + xOff, y: cy + yOff),
            vx: CGFloat.random(in: -14...14) * scale,
            vy: CGFloat.random(in: 30...54) * scale,
            life: CGFloat.random(in: 0.75...1.0),
            size: CGFloat.random(in: 2.4...3.3),
            kind: Bool.random() ? .warmHeart : .gold
        ))
        if sparks.count > 56 { sparks.removeFirst(sparks.count - 56) }
    }

    private func spawnRing(maxRadius: CGFloat, warm: Bool = false) {
        rings.append(EnergyRing(radius: spriteSize.width * 0.20, maxRadius: maxRadius, life: 1.0, warm: warm))
        if rings.count > 5 { rings.removeFirst(rings.count - 5) }
    }

    // MARK: - Mouse Interaction

    func mouseDown(_ event: NSEvent) {
        if event.type == .rightMouseDown || event.modifierFlags.contains(.control) {
            showContextMenu(event)
            return
        }
        dragging = true
        activeTrick = nil
        targetPoint = nil
        flingUntil = nil
        jumpStart = nil
        velocity = .zero
        setFacingImmediate(baseRow: 0, mirrored: false, now: Date())
        let m = mouseNow()
        grabOffset = NSPoint(x: m.x - panel.frame.minX, y: m.y - panel.frame.minY)
        dragStartScreen = m
        dragSamples = [(m, Date())]
        NSCursor.closedHand.push()
    }

    func mouseDragged(_ event: NSEvent) {
        guard dragging else { return }
        let m = mouseNow()
        panel.setFrameOrigin(NSPoint(x: (m.x - grabOffset.x).rounded(), y: (m.y - grabOffset.y).rounded()))
        syncPreciseSpriteOriginFromPanel()
        bubble.reposition(anchorSpriteRect: spriteScreenRect, visibleFrame: currentVisibleFrame())
        dragSamples.append((m, Date()))
        if dragSamples.count > 10 { dragSamples.removeFirst(dragSamples.count - 10) }
    }

    func mouseUp(_ event: NSEvent) {
        guard dragging else { return }
        dragging = false
        NSCursor.pop()
        syncPreciseSpriteOriginFromPanel()
        let m = mouseNow()
        let now = Date()
        lastInteraction = now
        sleepy = false

        if hypot(m.x - dragStartScreen.x, m.y - dragStartScreen.y) < 4 {
            soundEngine.play("greet", volume: 0.78)
            if now.timeIntervalSince(lastClickAt) < 0.35 {
                if now.timeIntervalSince(lastPetBondCreditAt) > 3.0 {
                    lastPetBondCreditAt = now
                    addBondPoints(2.5, reason: "double_click")
                }
                if effectiveBondTier >= 3 {
                    startBehavior(.doubleHopCheer, now: now)
                } else {
                    spinStart = now
                    glowBoost = 0.9
                    spawnBurst(count: 16, spread: 0.9, kind: .gold)
                }
                log("double-click")
            } else {
                if now.timeIntervalSince(lastPetBondCreditAt) > 4.5 {
                    lastPetBondCreditAt = now
                    addBondPoints(1.5, reason: "pet_click")
                }
                glowBoost = 0.65
                let sparkKind: SparkKind = effectiveBondTier >= 3 ? .warmHeart : .cyan
                spawnBurst(count: 9, spread: 0.6, kind: sparkKind)
                jumpBaseY = currentSpriteOrigin.y
                jumpStart = now
                let pool = resolvedClickPool(forTier: effectiveBondTier)
                if activeReminder == nil && !isDiagnosticRun, let line = pool.randomElement() {
                    bubble.showSpeech(line, duration: 2.8, anchorSpriteRect: spriteScreenRect, visibleFrame: currentVisibleFrame())
                }
            }
            lastClickAt = now
        } else {
            if now.timeIntervalSince(lastDragBondCreditAt) > 7.5 {
                lastDragBondCreditAt = now
                addBondPoints(1.2, reason: "drag_play")
            }
            politeMarginAnchor = nil
            let recent = dragSamples.suffix(6)
            if let first = recent.first, let last = recent.last {
                let span = max(0.016, last.1.timeIntervalSince(first.1))
                var vx = (last.0.x - first.0.x) / CGFloat(span)
                var vy = (last.0.y - first.0.y) / CGFloat(span)
                let mag = hypot(vx, vy)
                if mag > 65 {
                    let k = min(1, 880 / mag)
                    vx *= k; vy *= k
                    flingV = CGVector(dx: vx, dy: vy)
                    flingUntil = now.addingTimeInterval(1.25)
                    log("fling v=\(Int(vx)),\(Int(vy))")
                } else {
                    nextIntent = now.addingTimeInterval(Double.random(in: 1.0...2.4))
                }
            }
            dragSamples = []
        }
    }

    func rightMouseDown(_ event: NSEvent) { showContextMenu(event) }
    private func showContextMenu(_ e: NSEvent) { NSMenu.popUpContextMenu(buildMenu(), with: e, for: view) }

    // MARK: - Menu Actions & Hot-Reload

    @objc private func selectRoamMode() {
        movementMode = .roam
        paused = false
        activeTrick = nil
        targetPoint = nil
        nextIntent = Date().addingTimeInterval(0.6)
        if !isDiagnosticRun {
            UserDefaults.standard.set(MovementMode.roam.rawValue, forKey: "orbpet_movementMode")
            UserDefaults.standard.set(false, forKey: "orbpet_paused")
        }
        soundEngine.play("switch", volume: 0.7)
        log("mode=roam")
    }

    @objc private func selectFollowMode() {
        movementMode = .follow
        paused = false
        sleepy = false
        activeTrick = nil
        targetPoint = nil
        if !isDiagnosticRun {
            UserDefaults.standard.set(MovementMode.follow.rawValue, forKey: "orbpet_movementMode")
            UserDefaults.standard.set(false, forKey: "orbpet_paused")
        }
        soundEngine.play("switch", volume: 0.7)
        bubble.showSpeech(resolvedFollowOnLine(), duration: 2.6,
                          anchorSpriteRect: spriteScreenRect, visibleFrame: currentVisibleFrame())
        log("mode=follow")
    }

    @objc private func togglePause() {
        paused.toggle()
        if paused {
            activeTrick = nil
            targetPoint = nil
        }
        if !isDiagnosticRun { UserDefaults.standard.set(paused, forKey: "orbpet_paused") }
        log("paused=\(paused)")
    }

    @objc private func selectSkin(_ item: NSMenuItem) {
        guard let newId = item.representedObject as? String,
              let spec = skinMap[newId] else { return }
        if applySkin(spec, preserveCenter: true, playEffects: true) {
            bubble.showSpeech("已切换外观：\(spec.name) ✨", duration: 2.6,
                              anchorSpriteRect: spriteScreenRect, visibleFrame: currentVisibleFrame())
            log("skin=\(spec.id) builtIn=\(spec.isBuiltIn ? 1 : 0) cols=\(cols) rows=\(rows) scaleFactor=\(String(format: "%.3f", skinScaleFactor))")
        }
    }

    @objc private func openSkinsFolder() {
        ensureExternalSkinsDirectory()
        NSWorkspace.shared.open(externalSkinsDir)
        log("opened skinsDir=\(externalSkinsDir.path)")
    }

    @discardableResult
    private func reloadExternalSkins(showBubble: Bool) -> (externalCount: Int, fellBack: Bool) {
        ensureExternalSkinsDirectory()
        let prevId = skinId
        scanExternalSkins()

        var fellBack = false
        if let updated = skinMap[prevId] {
            _ = applySkin(updated, preserveCenter: true, playEffects: false)
        } else if let fallback = skinMap[defaultBuiltInSkinId] ?? builtInSkins.first {
            fellBack = true
            _ = applySkin(fallback, preserveCenter: true, playEffects: true)
        }

        if let menu = statusItem?.menu {
            menuNeedsUpdate(menu)
        }

        if showBubble {
            let msg: String
            if fellBack {
                msg = "原皮肤已移除，已切回 \(activeSkin?.name ?? defaultBuiltInSkinId) ✨"
            } else {
                msg = "已重新加载皮肤，共发现 \(externalSkins.count) 款自定义皮肤 ✨"
            }
            bubble.showSpeech(msg, duration: 3.0, anchorSpriteRect: spriteScreenRect, visibleFrame: currentVisibleFrame())
        }
        log("reload-skins external=\(externalSkins.count) active=\(skinId) fellBack=\(fellBack ? 1 : 0)")
        return (externalSkins.count, fellBack)
    }

    @objc private func reloadSkinsAction() {
        soundEngine.play("switch", volume: 0.72)
        _ = reloadExternalSkins(showBubble: true)
    }

    @objc private func selectColorChip(_ item: NSMenuItem) {
        guard let raw = item.representedObject as? String,
              let chip = ColorChip(rawValue: raw) else { return }
        colorChip = chip
        clearCellCaches()
        if !isDiagnosticRun { UserDefaults.standard.set(chip.rawValue, forKey: "orbpet_colorChip") }
        soundEngine.play("switch", volume: 0.80)
        transformStart = Date()
        glowBoost = 0.9
        spawnBurst(count: 14, spread: 0.85, kind: .cyan)
        updateFrame()
        bubble.showSpeech("主题配色：\(chip.title) 已切换 ✨", duration: 2.4,
                          anchorSpriteRect: spriteScreenRect, visibleFrame: currentVisibleFrame())
        log("colorChip=\(chip.rawValue)")
    }

    @objc private func selectScale(_ item: NSMenuItem) {
        guard let newScale = item.representedObject as? CGFloat else { return }
        let oldOrigin = spriteScreenRect.origin
        scale = newScale
        deviceCellCache.removeAll()
        auraCache.removeAll()
        if !isDiagnosticRun { UserDefaults.standard.set(Double(scale), forKey: "orbpet_scale") }
        panel.setContentSize(panelSize)
        view.frame = NSRect(origin: .zero, size: panelSize)
        setSpriteScreenOrigin(oldOrigin)
        bubble.reposition(anchorSpriteRect: spriteScreenRect, visibleFrame: currentVisibleFrame())
        updateFrame()
        log("scale=\(scale)")
    }

    @objc private func triggerWaterNow() {
        waterSkippedDay = ""
        if !isDiagnosticRun { UserDefaults.standard.removeObject(forKey: "orbpet_waterSkippedDay") }
        triggerReminder(.water, manual: true)
    }

    @objc private func triggerStandupNow() {
        standupSkippedDay = ""
        if !isDiagnosticRun { UserDefaults.standard.removeObject(forKey: "orbpet_standupSkippedDay") }
        triggerReminder(.standup, manual: true)
    }

    @objc private func selectWaterInterval(_ item: NSMenuItem) {
        let mins = item.tag
        guard mins > 0 else { return }
        waterIntervalMin = mins
        nextWaterAt = Date().addingTimeInterval(Double(mins) * 60)
        if !isDiagnosticRun { UserDefaults.standard.set(mins, forKey: "orbpet_waterIntervalMin") }
        log("waterIntervalMin=\(mins)")
    }

    @objc private func selectStandupInterval(_ item: NSMenuItem) {
        let mins = item.tag
        guard mins > 0 else { return }
        standupIntervalMin = mins
        nextStandupAt = Date().addingTimeInterval(Double(mins) * 60)
        if !isDiagnosticRun { UserDefaults.standard.set(mins, forKey: "orbpet_standupIntervalMin") }
        log("standupIntervalMin=\(mins)")
    }

    @objc private func toggleRemindersPaused() {
        remindersPaused.toggle()
        if !isDiagnosticRun { UserDefaults.standard.set(remindersPaused, forKey: "orbpet_remindersPaused") }
        log("remindersPaused=\(remindersPaused)")
    }

    @objc private func toggleMute() {
        soundEngine.muted.toggle()
        if !isDiagnosticRun { UserDefaults.standard.set(soundEngine.muted, forKey: "orbpet_muted") }
        if !soundEngine.muted { soundEngine.play("greet", volume: 0.7) }
        log("muted=\(soundEngine.muted)")
    }

    @objc private func quit() { NSApp.terminate(nil) }

    // MARK: - CLI Diagnostic Modes (--dump-frame & --selftest)

    private func renderAndSaveDumpFrame(to outURL: URL, row r: Int, frameIdx f: Int, mirror: Bool) {
        let canvasPt = panelSize
        let pxW = max(1, Int((canvasPt.width * 2).rounded()))
        let pxH = max(1, Int((canvasPt.height * 2).rounded()))
        frame = ((f % max(1, cols)) + max(1, cols)) % max(1, cols)

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pxW, pixelsHigh: pxH,
            bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bitmapFormat: [], bytesPerRow: 0, bitsPerPixel: 0
        ), let gctx = NSGraphicsContext(bitmapImageRep: rep) else { return }

        rep.size = canvasPt
        let cg = gctx.cgContext
        cg.clear(CGRect(x: 0, y: 0, width: pxW, height: pxH))
        cg.saveGState()
        cg.scaleBy(x: 2.0, y: 2.0)
        drawScene(in: cg, panelSize: canvasPt, overrideRow: r, overrideMirrored: mirror)
        cg.restoreGState()
        try? rep.representation(using: .png, properties: [:])?.write(to: outURL)
        log("dump-frame \(outURL.path) size=\(pxW)x\(pxH)")
        print("dump-frame \(outURL.path) size=\(pxW)x\(pxH)")
    }

    private func dumpFrames() {
        guard let dir = dumpFrameDirectory else { return }
        let oldScale = scale
        let oldBacking = backingScale
        let oldSpin = spin
        let oldTilt = tiltAngle
        let savedChip = colorChip
        let savedSkin = activeSkin

        colorChip = .original
        scale = 0.72
        backingScale = 2.0
        spin = 0
        tiltAngle = 0
        extraOffsetY = 0
        sparks = []
        rings = []
        transformStart = nil

        // 1. Built-in starlight_orb canonical directional frames
        if let orb = skinMap["starlight_orb"], applySkin(orb, preserveCenter: false, playEffects: false) {
            renderAndSaveDumpFrame(to: dir.appendingPathComponent("starlight_orb_down.png"), row: 0, frameIdx: 0, mirror: false)
            renderAndSaveDumpFrame(to: dir.appendingPathComponent("starlight_orb_rightdown.png"), row: 1, frameIdx: 6, mirror: false)
            renderAndSaveDumpFrame(to: dir.appendingPathComponent("starlight_orb_rightup.png"), row: 2, frameIdx: 12, mirror: false)
            renderAndSaveDumpFrame(to: dir.appendingPathComponent("starlight_orb_leftdown_walk.png"), row: 4, frameIdx: 18, mirror: true)
        }

        // 2. Built-in aurora_prism frames
        if let prism = skinMap["aurora_prism"], applySkin(prism, preserveCenter: false, playEffects: false) {
            renderAndSaveDumpFrame(to: dir.appendingPathComponent("aurora_prism_down.png"), row: 0, frameIdx: 0, mirror: false)
            renderAndSaveDumpFrame(to: dir.appendingPathComponent("aurora_prism_rightdown_walk.png"), row: 4, frameIdx: 6, mirror: false)
        }

        // 3. All external custom skins (frame 0 + mirrored frame)
        for ext in externalSkins {
            if applySkin(ext, preserveCenter: false, playEffects: false) {
                renderAndSaveDumpFrame(to: dir.appendingPathComponent("\(ext.id)_frame0.png"), row: 0, frameIdx: 0, mirror: false)
                let midIdx = max(0, cols / 2)
                renderAndSaveDumpFrame(to: dir.appendingPathComponent("\(ext.id)_mirrored.png"), row: 0, frameIdx: midIdx, mirror: true)
            }
        }

        colorChip = savedChip
        if let savedSkin { _ = applySkin(savedSkin, preserveCenter: false, playEffects: false) }
        scale = oldScale
        backingScale = oldBacking
        spin = oldSpin
        tiltAngle = oldTilt
        NSApp.terminate(nil)
    }

    private func collectMenuTitles(_ menu: NSMenu) -> [String] {
        var out: [String] = []
        for item in menu.items {
            if !item.title.isEmpty { out.append(item.title) }
            if let sub = item.submenu { out.append(contentsOf: collectMenuTitles(sub)) }
        }
        return out
    }

    private func verifyContinuityAndHysteresis() -> (pass: Bool, maxTrickStepPt: CGFloat, decayOk: Bool, hysteresisOk: Bool, phaseOk: Bool) {
        let savedStill = still
        let savedPaused = paused
        let savedSleepy = sleepy
        let savedMode = movementMode
        let savedOrigin = currentSpriteOrigin
        let savedScale = scale

        still = true
        paused = false
        sleepy = false
        activeReminder = nil
        activeTrick = nil
        jumpStart = nil
        flingUntil = nil
        movementMode = .roam

        let dt: TimeInterval = 1.0 / 60.0
        var maxStepPt: CGFloat = 0
        var simTime = Date()

        let tricksToTest: [BehaviorIntent] = [
            .orbit, .figure8, .wallSlide, .divePullup, .spiralStar,
            .doubleHopCheer, .peekNod, .curiousApproach, .chargeAura, .heartSpark, .scan, .jump
        ]

        for testScale in [CGFloat(0.55), CGFloat(0.72), CGFloat(1.25)] {
            scale = testScale
            panel.setContentSize(panelSize)
            view.frame = NSRect(origin: .zero, size: panelSize)
            let vf = currentVisibleFrame()
            let edgeTestPositions: [NSPoint] = [
                clampSpriteOrigin(NSPoint(x: vf.minX + 14, y: vf.minY + 18)),
                clampSpriteOrigin(NSPoint(x: vf.maxX - spriteSize.width - 14, y: vf.maxY - spriteSize.height - 18)),
                clampSpriteOrigin(NSPoint(x: vf.midX - spriteSize.width / 2, y: vf.midY - spriteSize.height / 2))
            ]

            for startPos in edgeTestPositions {
                for kind in tricksToTest {
                    setSpriteScreenOrigin(startPos)
                    velocity = CGVector(dx: 36, dy: -18)
                    tiltAngle = 0.06
                    extraOffsetY = 3.5

                    var prevPos = currentSpriteOrigin
                    startBehavior(kind, now: simTime, forced: true)
                    let startJumpDelta = hypot(currentSpriteOrigin.x - prevPos.x, currentSpriteOrigin.y - prevPos.y)
                    if startJumpDelta > maxStepPt { maxStepPt = startJumpDelta }

                    let runDuration: TimeInterval = (kind == .jump) ? 0.72 : ((activeTrick?.duration ?? 2.0) + 0.12)
                    let steps = Int((runDuration / dt).rounded()) + 2
                    for _ in 0..<steps {
                        simTime = simTime.addingTimeInterval(dt)
                        if let js = jumpStart {
                            decayTransientPose(dt: dt)
                            decayVelocity(dt: dt)
                            let p = min(simTime.timeIntervalSince(js) / 0.64, 1.0)
                            let baseX = currentSpriteOrigin.x
                            setSpriteScreenOrigin(NSPoint(x: baseX, y: jumpBaseY + CGFloat(34.0 * sin(Double.pi * p))))
                            if p >= 1.0 {
                                jumpStart = nil
                                setSpriteScreenOrigin(NSPoint(x: baseX, y: jumpBaseY))
                            }
                        } else if activeTrick != nil {
                            stepActiveTrick(dt: dt, now: simTime)
                        } else {
                            decayTransientPose(dt: dt)
                            decayVelocity(dt: dt)
                        }
                        let curPos = currentSpriteOrigin
                        let stepDelta = hypot(curPos.x - prevPos.x, curPos.y - prevPos.y)
                        if stepDelta > maxStepPt { maxStepPt = stepDelta }
                        prevPos = curPos
                    }
                }
            }
        }
        scale = savedScale
        panel.setContentSize(panelSize)
        view.frame = NSRect(origin: .zero, size: panelSize)

        activeTrick = nil
        jumpStart = nil
        tiltAngle = 0.16
        extraOffsetY = 8.0
        decayTransientPose(dt: dt)
        let afterTick1Tilt = tiltAngle
        let afterTick1Off = extraOffsetY
        var monotonicDecay = (afterTick1Tilt > 0.11 && afterTick1Tilt < 0.155) && (afterTick1Off > 5.5 && afterTick1Off < 7.8)
        var prevT = afterTick1Tilt
        var prevO = afterTick1Off
        for _ in 0..<45 {
            decayTransientPose(dt: dt)
            if tiltAngle > prevT || extraOffsetY > prevO { monotonicDecay = false }
            prevT = tiltAngle
            prevO = extraOffsetY
        }
        let settledNearZero = (abs(tiltAngle) < 0.002 && abs(extraOffsetY) < 0.05)
        let decayOk = monotonicDecay && settledNearZero

        activeTrick = nil
        isWalkAnimActive = false
        facingBaseRow = 1
        facingMirrored = false
        lastFacingChangeAt = simTime
        framePhase = 11.4
        frame = 11

        velocity = CGVector(dx: 14, dy: 0)
        updateDirectionAndRow(now: simTime.addingTimeInterval(0.05))
        let stayIdleAt14 = !isWalkAnimActive && (row == 1)

        velocity = CGVector(dx: 24, dy: 0)
        updateDirectionAndRow(now: simTime.addingTimeInterval(0.06))
        let enterWalkAt24 = isWalkAnimActive && (row == 4) && (frame == 11)

        velocity = CGVector(dx: 12, dy: 0)
        updateDirectionAndRow(now: simTime.addingTimeInterval(0.08))
        let stayWalkAt12 = isWalkAnimActive && (row == 4)

        velocity = CGVector(dx: -32, dy: 28)
        updateDirectionAndRow(now: simTime.addingTimeInterval(0.10))
        let blockedFlipDuringDwell = (facingMirrored == false) && (facingBaseRow == 1)

        updateDirectionAndRow(now: simTime.addingTimeInterval(0.26))
        let allowedFlipAfterDwell = (facingMirrored == true) && (facingBaseRow == 2) && (row == 5) && (frame == 11)

        velocity = CGVector(dx: -5, dy: 0)
        updateDirectionAndRow(now: simTime.addingTimeInterval(0.30))
        let exitWalkAt5 = !isWalkAnimActive && (row == 2) && (frame == 11)

        let hysteresisOk = stayIdleAt14 && enterWalkAt24 && stayWalkAt12 && blockedFlipDuringDwell && allowedFlipAfterDwell && exitWalkAt5
        let phaseOk = (frame == 11) && abs(framePhase - 11.4) < 0.001

        still = savedStill
        paused = savedPaused
        sleepy = savedSleepy
        movementMode = savedMode
        velocity = .zero
        tiltAngle = 0
        extraOffsetY = 0
        setSpriteScreenOrigin(savedOrigin)

        let pass = (maxStepPt <= 8.0) && decayOk && hysteresisOk && phaseOk
        return (pass, maxStepPt, decayOk, hysteresisOk, phaseOk)
    }

    private func verifyDialogueOverrideAndFallback() -> Bool {
        let savedSkin = activeSkin
        var ok = true

        // Part A: Deterministic synthetic pack+skin merge & fallback verification
        let basePackDlg = SkinDialogue(
            roamTier0: ["PACK_ROAM_BASE"],
            click: ["PACK_CLICK_BASE"],
            waterTitle: "PACK_WATER_TITLE",
            standupTitle: "PACK_STANDUP_TITLE"
        )
        let skinOverrideDlg = SkinDialogue(
            roam: ["SKIN_ROAM_CUSTOM"],
            click: ["SKIN_CLICK_CUSTOM"],
            followOn: "SKIN_FOLLOW_CUSTOM"
        )
        guard let merged = SkinDialogue.merge(base: basePackDlg, override: skinOverrideDlg) else {
            return false
        }

        if let baseSpec = skinMap[defaultBuiltInSkinId] ?? builtInSkins.first {
            let synthetic = SkinSpec(
                id: "__selftest_dialogue_skin",
                name: "SelfTestDialogue",
                isBuiltIn: false,
                packId: nil,
                packName: nil,
                groupId: nil,
                imageURL: baseSpec.imageURL,
                soundsDir: nil,
                cellSize: baseSpec.cellSize,
                cols: baseSpec.cols,
                rows: baseSpec.rows,
                rowNames: baseSpec.rowNames,
                scaleFactor: 1.0,
                fps: baseSpec.fps,
                stripGroundShadow: false,
                dialogue: merged
            )
            activeSkin = synthetic

            let r0 = roamDialoguePool(forTier: 0)
            let r1 = roamDialoguePool(forTier: 1)
            let c0 = resolvedClickPool(forTier: 0)
            let c2 = resolvedClickPool(forTier: 2)
            let followLine = resolvedFollowOnLine()
            let restPool = resolvedRestLines()
            let welcomePool = resolvedWelcomeBackLines()

            if r0 != ["SKIN_ROAM_CUSTOM"] { ok = false }
            if r1 != (["SKIN_ROAM_CUSTOM"] + roamLinesTier1) { ok = false }
            if c0 != ["SKIN_CLICK_CUSTOM"] { ok = false }
            if c2 != (["SKIN_CLICK_CUSTOM"] + clickLinesWarm) { ok = false }
            if followLine != "SKIN_FOLLOW_CUSTOM" { ok = false }
            if restPool != restYawnLines { ok = false }
            if welcomePool != welcomeBackLines { ok = false }

            triggerReminder(.water, manual: true)
            let waterTitleOk = (bubble.lastReminderTitle == "PACK_WATER_TITLE")
            let waterBodyFallbackOk = (bubble.lastReminderBody == ReminderKind.water.bodyText)
            bubble.hide()
            activeReminder = nil

            triggerReminder(.standup, manual: true)
            let standupTitleOk = (bubble.lastReminderTitle == "PACK_STANDUP_TITLE")
            let standupBodyFallbackOk = (bubble.lastReminderBody == ReminderKind.standup.bodyText)
            bubble.hide()
            activeReminder = nil

            if !(waterTitleOk && waterBodyFallbackOk && standupTitleOk && standupBodyFallbackOk) {
                ok = false
            }
        } else {
            ok = false
        }

        // Part B: Verify every loaded external skin with custom dialogue
        for spec in externalSkins where spec.dialogue != nil {
            guard applySkin(spec, preserveCenter: false, playEffects: false),
                  let dlg = spec.dialogue else {
                ok = false
                continue
            }

            let expectedRoam0 = SkinDialogue.nonEmpty(dlg.roamTier0) ?? SkinDialogue.nonEmpty(dlg.roam) ?? roamLinesTier0
            let expectedRoam1 = SkinDialogue.nonEmpty(dlg.roamTier1) ?? roamLinesTier1
            let expectedClick0 = SkinDialogue.nonEmpty(dlg.click) ?? clickLinesBase
            let expectedClickWarm = SkinDialogue.nonEmpty(dlg.clickWarm) ?? clickLinesWarm
            let expectedRest = SkinDialogue.nonEmpty(dlg.rest) ?? restYawnLines
            let expectedWelcome = SkinDialogue.nonEmpty(dlg.welcomeBack) ?? welcomeBackLines
            let expectedFollow = SkinDialogue.nonEmpty(dlg.followOn) ?? "跟随模式已开启，紧跟你的鼠标咯~"
            let expectedWaterTitle = SkinDialogue.nonEmpty(dlg.waterTitle) ?? ReminderKind.water.title
            let expectedWaterBody = SkinDialogue.nonEmpty(dlg.waterBody) ?? ReminderKind.water.bodyText
            let expectedStandTitle = SkinDialogue.nonEmpty(dlg.standupTitle) ?? ReminderKind.standup.title
            let expectedStandBody = SkinDialogue.nonEmpty(dlg.standupBody) ?? ReminderKind.standup.bodyText

            if roamDialoguePool(forTier: 0) != expectedRoam0 { ok = false }
            if roamDialoguePool(forTier: 1) != (expectedRoam0 + expectedRoam1) { ok = false }
            if resolvedClickPool(forTier: 0) != expectedClick0 { ok = false }
            if resolvedClickPool(forTier: 2) != (expectedClick0 + expectedClickWarm) { ok = false }
            if resolvedRestLines() != expectedRest { ok = false }
            if resolvedWelcomeBackLines() != expectedWelcome { ok = false }
            if resolvedFollowOnLine() != expectedFollow { ok = false }

            triggerReminder(.water, manual: true)
            if bubble.lastReminderTitle != expectedWaterTitle || bubble.lastReminderBody != expectedWaterBody {
                ok = false
            }
            bubble.hide()
            activeReminder = nil

            triggerReminder(.standup, manual: true)
            if bubble.lastReminderTitle != expectedStandTitle || bubble.lastReminderBody != expectedStandBody {
                ok = false
            }
            bubble.hide()
            activeReminder = nil
        }

        if let savedSkin {
            _ = applySkin(savedSkin, preserveCenter: false, playEffects: false)
        }
        return ok
    }

    private func verifyMultiSkinPackAndMenu() -> Bool {
        // Part A: Decode sanity check for SkinPackManifest
        let sampleJSON = """
        {
          "packName": "Sample Pack",
          "cellSize": 128,
          "cols": 2,
          "rows": 1,
          "groups": [
            { "id": "alpha", "title": "Group Alpha" },
            { "id": "beta", "title": "Group Beta" }
          ],
          "dialogue": { "waterTitle": "Custom Water" },
          "skins": [
            { "id": "s1", "name": "Skin 1", "group": "alpha" },
            { "id": "s2", "name": "Skin 2", "group": "beta" }
          ]
        }
        """
        guard let sampleData = sampleJSON.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(SkinPackManifest.self, from: sampleData),
              decoded.packName == "Sample Pack",
              decoded.groups?.count == 2,
              decoded.skins.count == 2,
              decoded.dialogue?.waterTitle == "Custom Water" else {
            return false
        }

        guard !externalPacks.isEmpty else {
            return true
        }

        let savedSkin = activeSkin
        var ok = true

        for pack in externalPacks {
            let packSkins = pack.skinIds.compactMap { skinMap[$0] }
            if packSkins.count != pack.skinIds.count || packSkins.isEmpty {
                ok = false
                continue
            }

            let targetSkin = packSkins.first(where: { $0.groupId != nil }) ?? packSkins[0]
            guard applySkin(targetSkin, preserveCenter: false, playEffects: false) else {
                ok = false
                continue
            }

            let rootMenu = buildMenu()
            guard let skinsRoot = rootMenu.items.first(where: { $0.title.hasPrefix("外观与皮肤") }),
                  let skinsSub = skinsRoot.submenu,
                  let externalItem = skinsSub.items.first(where: { $0.title.hasPrefix("自定义皮肤") }),
                  let externalSub = externalItem.submenu else {
                ok = false
                continue
            }

            if externalItem.state != .mixed { ok = false }

            let expectedPackTitle = "\(pack.name) (\(packSkins.count))"
            guard let packItem = externalSub.items.first(where: { $0.title == expectedPackTitle }),
                  let packSub = packItem.submenu else {
                ok = false
                continue
            }
            if packItem.state != .mixed { ok = false }

            // Compute expected non-empty groups in declared order
            var expectedGroups: [(id: String, title: String, skins: [SkinSpec])] = []
            var knownIds: Set<String> = []
            for g in pack.groups {
                knownIds.insert(g.id)
                let members = packSkins.filter { $0.groupId == g.id }
                if !members.isEmpty {
                    expectedGroups.append((id: g.id, title: g.title, skins: members))
                }
            }
            for spec in packSkins {
                if let gid = spec.groupId, !knownIds.contains(gid) {
                    knownIds.insert(gid)
                    let members = packSkins.filter { $0.groupId == gid }
                    if !members.isEmpty {
                        expectedGroups.append((id: gid, title: gid, skins: members))
                    }
                }
            }

            if expectedGroups.count > 1 {
                let submenuItems = packSub.items.filter { $0.submenu != nil }
                let expectedTitles = expectedGroups.map { "\($0.title) (\($0.skins.count))" }
                if submenuItems.map(\.title) != expectedTitles {
                    ok = false
                }
                if let activeGid = targetSkin.groupId,
                   let activeGroup = expectedGroups.first(where: { $0.id == activeGid }),
                   let gItem = packSub.items.first(where: { $0.title == "\(activeGroup.title) (\(activeGroup.skins.count))" }),
                   let gSub = gItem.submenu {
                    if gItem.state != .mixed { ok = false }
                    let skinItem = gSub.items.first { ($0.representedObject as? String) == targetSkin.id }
                    if skinItem?.state != .on { ok = false }
                } else {
                    ok = false
                }
            } else {
                let skinItem = packSub.items.first { ($0.representedObject as? String) == targetSkin.id }
                if skinItem?.state != .on { ok = false }
            }
        }

        if let savedSkin {
            _ = applySkin(savedSkin, preserveCenter: false, playEffects: false)
        }
        return ok
    }

    private func runSelfTest() {
        Task { @MainActor in
            await self.executeSelfTest()
        }
    }

    private func executeSelfTest() async {
        try? await Task.sleep(nanoseconds: 250_000_000)

        // 1. Measure 60Hz tick rate & verify all built-in skins
        let tickStart = tickCount
        let t0 = CACurrentMediaTime()
        try? await Task.sleep(nanoseconds: 600_000_000)
        let dtMeasured = CACurrentMediaTime() - t0
        let measuredHz = Double(tickCount - tickStart) / max(0.1, dtMeasured)

        let savedSkin = activeSkin
        var builtInVerified = 0
        for spec in builtInSkins {
            if applySkin(spec, preserveCenter: false, playEffects: false),
               let rep = NSImageRep(contentsOf: spec.imageURL),
               rep.pixelsWide == spec.cellSize * spec.cols,
               rep.pixelsHigh == spec.cellSize * spec.rows,
               baseCellImage(row: 0, frame: 0) != nil,
               baseCellImage(row: spec.rows - 1, frame: spec.cols - 1) != nil,
               deviceCellImage(row: 0, frame: min(23, spec.cols - 1), mirrored: true) != nil {
                builtInVerified += 1
            }
        }

        // 2. Verify external skins (including single-row rows == 1 safety + mirror flipping)
        var externalVerified = 0
        var singleRowMirrorOk = true
        for spec in externalSkins {
            guard applySkin(spec, preserveCenter: false, playEffects: false) else { continue }
            var allFramesOk = true
            for f in 0..<cols {
                if baseCellImage(row: 0, frame: f) == nil || deviceCellImage(row: 0, frame: f, mirrored: false) == nil {
                    allFramesOk = false
                    break
                }
            }
            let mirrorImgOk = deviceCellImage(row: 0, frame: 0, mirrored: true) != nil
            // Exercise out-of-range row request and left/right movement direction updates
            let clampedRowOk = baseCellImage(row: 5, frame: cols + 3) != nil
            if rows == 1 {
                let savedPaused = paused
                let savedSleepy = sleepy
                let savedTrick = activeTrick
                let savedRem = activeReminder
                paused = false
                sleepy = false
                activeTrick = nil
                activeReminder = nil
                let tSim = Date()
                lastFacingChangeAt = tSim.addingTimeInterval(-1.0)
                velocity = CGVector(dx: -40, dy: 25)
                updateDirectionAndRow(now: tSim)
                let leftOk = (row == 0) && (mirrored == true)
                velocity = CGVector(dx: 40, dy: -25)
                updateDirectionAndRow(now: tSim.addingTimeInterval(0.30))
                let rightOk = (row == 0) && (mirrored == false)
                if !(leftOk && rightOk) { singleRowMirrorOk = false }
                paused = savedPaused
                sleepy = savedSleepy
                activeTrick = savedTrick
                activeReminder = savedRem
                velocity = .zero
            }
            if allFramesOk && mirrorImgOk && clampedRowOk {
                externalVerified += 1
            }
        }

        // 3. Verify hot-reload rescan works cleanly
        let reloadRes = reloadExternalSkins(showBubble: false)
        let reloadOk = (reloadRes.externalCount == externalSkins.count)

        // Restore built-in default starlight_orb (6-row) for standard continuity tests
        if let orb = skinMap[defaultBuiltInSkinId] {
            _ = applySkin(orb, preserveCenter: false, playEffects: false)
        }

        let summary1 = String(
            format: "selftest builtIn=%d/%d external=%d/%d singleRowMirror=%d reloadOk=%d tickHz=%.1f sounds=%d",
            builtInVerified, builtInSkins.count,
            externalVerified, externalSkins.count,
            singleRowMirrorOk ? 1 : 0, reloadOk ? 1 : 0,
            measuredHz, soundEngine.loadedCount
        )
        log(summary1)
        print(summary1)

        // 4. Verify all 5 color chips render cleanly
        let savedChip = colorChip
        var chipOk = 0
        for chip in ColorChip.allCases {
            colorChip = chip
            clearCellCaches()
            if deviceCellImage(row: 0, frame: 12, mirrored: false) != nil { chipOk += 1 }
        }
        colorChip = savedChip
        clearCellCaches()
        log("selftest colorChips=\(chipOk)/\(ColorChip.allCases.count)")

        // 5. Verify Hidden Affinity Tier Gating (0..3) & ZERO Forbidden UI Text
        let savedDebugTier = debugTierOverride
        var tierCounts: [Int] = []
        for t in 0...3 {
            debugTierOverride = t
            tierCounts.append(allowedBehaviors(forTier: effectiveBondTier).count)
        }
        let tier0HasSpiral = allowedBehaviors(forTier: 0).contains(.spiralStar)
        let tier1HasFigure8 = allowedBehaviors(forTier: 1).contains(.figure8) && !allowedBehaviors(forTier: 1).contains(.divePullup)
        let tier2HasDive = allowedBehaviors(forTier: 2).contains(.divePullup) && !allowedBehaviors(forTier: 2).contains(.heartSpark)
        let tier3HasHeart = allowedBehaviors(forTier: 3).contains(.heartSpark) && allowedBehaviors(forTier: 3).contains(.spiralStar)
        let gatingOk = !tier0HasSpiral && tier1HasFigure8 && tier2HasDive && tier3HasHeart
        debugTierOverride = 3

        let forbidden = ["亲密度", "好感度", "等级", "经验", "解锁"]
        var allUiStrings = collectMenuTitles(buildMenu())
        allUiStrings.append(contentsOf: roamDialoguePool(forTier: 3))
        allUiStrings.append(contentsOf: clickLinesBase)
        allUiStrings.append(contentsOf: clickLinesWarm)
        allUiStrings.append(contentsOf: typingCareLinesBase)
        allUiStrings.append(contentsOf: typingCareLinesWarm)
        allUiStrings.append(contentsOf: restYawnLines)
        allUiStrings.append(contentsOf: welcomeBackLines)
        allUiStrings.append(contentsOf: lateNightLinesTier01)
        allUiStrings.append(contentsOf: lateNightLinesTier2)
        allUiStrings.append(contentsOf: lateNightLinesTier3)

        var leakCount = 0
        for s in allUiStrings {
            for word in forbidden where s.contains(word) {
                leakCount += 1
            }
        }
        log("selftest affinity_tiers counts=\(tierCounts) gatingOk=\(gatingOk) uiLeaks=\(leakCount)")

        // 6. Verify Work-Context Detection (typing / rest / latenight)
        let nowCtx = Date()
        movementMode = .roam
        paused = false

        overrideTestContext = .typing
        nextTypingCareAt = .distantPast
        pollWorkContext(now: nowCtx)
        let typingOk = (workContext == .typing) && (politeMarginAnchor != nil) && !bubble.lastSpeechText.isEmpty

        overrideTestContext = .rest
        nextRestYawnAt = .distantPast
        pollWorkContext(now: nowCtx)
        let restOk = (workContext == .rest) && sleepy

        overrideTestContext = .normal
        pollWorkContext(now: nowCtx)
        let wakeHopOk = !sleepy && (jumpStart != nil)
        jumpStart = nil

        overrideTestContext = .latenight
        nextLateNightCareAt = .distantPast
        pollWorkContext(now: nowCtx)
        let lateNightOk = (workContext == .latenight) && bubble.lastSpeechText.contains("🌙")
        overrideTestContext = nil
        workContext = .normal
        let contextAllOk = typingOk && restOk && wakeHopOk && lateNightOk
        log("selftest work_context typing=\(typingOk) rest=\(restOk) wakeHop=\(wakeHopOk) latenight=\(lateNightOk)")

        // 7. Verify all behaviors execute cleanly via triggerForcedIntent
        let behaviorNames = [
            "figure8", "wall_slide", "dive_pullup", "peek_nod", "charge_aura",
            "curious_approach", "double_hop_cheer", "spiral_star", "heart_spark",
            "scan", "orbit", "jump", "spin"
        ]
        var behaviorsPassed = 0
        for bName in behaviorNames {
            if triggerForcedIntent(bName, now: Date()) {
                try? await Task.sleep(nanoseconds: 55_000_000)
                if !panel.frame.minX.isNaN && !panel.frame.minY.isNaN {
                    behaviorsPassed += 1
                }
            }
        }
        activeTrick = nil
        debugTierOverride = savedDebugTier
        log("selftest behaviors=\(behaviorsPassed)/\(behaviorNames.count)")

        // 8. Exercise headless drag -> fling & follow mode
        let p0 = NSPoint(x: panel.frame.minX + 40, y: panel.frame.minY + 40)
        mouseNow = { p0 }
        mouseDown(NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        )!)
        let p1 = NSPoint(x: p0.x - 160, y: p0.y + 80)
        mouseNow = { p1 }
        dragSamples = [(p0, Date().addingTimeInterval(-0.08)), (p1, Date())]
        mouseDragged(NSEvent.mouseEvent(
            with: .leftMouseDragged, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        )!)
        mouseUp(NSEvent.mouseEvent(
            with: .leftMouseUp, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        )!)
        try? await Task.sleep(nanoseconds: 250_000_000)
        let flingOk = (flingUntil != nil)
        flingUntil = nil

        movementMode = .follow
        paused = false
        try? await Task.sleep(nanoseconds: 200_000_000)
        log("selftest drag_fling=\(flingOk) follow_row=\(row) state=\(state)")
        movementMode = .roam

        // 9. Exercise water & standup health reminder check-ins
        let beforeWater = waterCountToday
        triggerReminder(.water, manual: true)
        let visibleWater = bubble.isReminderVisible && bubble.panel.isVisible
        try? await Task.sleep(nanoseconds: 120_000_000)
        completeActiveReminder()
        let waterOk = visibleWater && (waterCountToday == beforeWater + 1)

        let beforeStand = standupCountToday
        triggerReminder(.standup, manual: true)
        let visibleStand = bubble.isReminderVisible && bubble.panel.isVisible
        try? await Task.sleep(nanoseconds: 120_000_000)
        completeActiveReminder()
        let standOk = visibleStand && (standupCountToday == beforeStand + 1)

        log("selftest reminders waterOk=\(waterOk) standupOk=\(standOk) spinActive=\(spinStart != nil)")

        // 10. Continuity & hysteresis verification
        let cont = verifyContinuityAndHysteresis()
        let contLine = String(
            format: "selftest continuity pass=%d maxStepPt=%.2f decayOk=%d hysteresisOk=%d phaseContinuous=%d",
            cont.pass ? 1 : 0, cont.maxTrickStepPt,
            cont.decayOk ? 1 : 0, cont.hysteresisOk ? 1 : 0, cont.phaseOk ? 1 : 0
        )
        log(contLine)
        print(contLine)

        // 11. Per-skin dialogue override/fallback & multi-skin pack grouped menu verification
        let dialogueOk = verifyDialogueOverrideAndFallback()
        let packOk = verifyMultiSkinPackAndMenu()
        let extCapLine = "selftest dialogueOk=\(dialogueOk ? 1 : 0) packOk=\(packOk ? 1 : 0) packs=\(externalPacks.count)"
        log(extCapLine)
        print(extCapLine)

        if let savedSkin { _ = applySkin(savedSkin, preserveCenter: false, playEffects: false) }

        let sheetsOk = (builtInVerified == builtInSkins.count)
            && (builtInSkins.count >= 2)
            && (externalVerified == externalSkins.count)
            && singleRowMirrorOk
            && reloadOk
            && (soundEngine.loadedCount == 7)
            && (measuredHz >= 45.0)
            && (chipOk == ColorChip.allCases.count)
        let featuresOk = (leakCount == 0) && gatingOk && contextAllOk && (behaviorsPassed == behaviorNames.count)
        let interactionsOk = flingOk && waterOk && standOk && cont.pass
        let extensionsOk = dialogueOk && packOk
        let allPass = sheetsOk && featuresOk && interactionsOk && extensionsOk

        let finalLine = "selftest \(allPass ? "PASS" : "FAIL") builtIn=\(builtInVerified)/\(builtInSkins.count) external=\(externalVerified)/\(externalSkins.count) packs=\(externalPacks.count) dialogueOk=\(dialogueOk ? 1 : 0) packOk=\(packOk ? 1 : 0) sounds=\(soundEngine.loadedCount)/7 window=\(Int(panel.frame.minX)),\(Int(panel.frame.minY))"
        log(finalLine)
        print(finalLine)

        if allPass {
            NSApp.terminate(nil)
        } else {
            exit(1)
        }
    }

    // MARK: - Logging

    private func setupLog() {
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        logHandle = try? FileHandle(forWritingTo: logURL)
        logHandle?.seekToEndOfFile()
    }

    private func log(_ s: String) {
        let line = "\(Date()) \(s)\n"
        if let d = line.data(using: .utf8) { logHandle?.write(d) }
    }

    private func logPosition() {
        if !dragging && jumpStart == nil && activeTrick == nil {
            let bx = clampPanelX(panel.frame.minX)
            let by = clampPanelY(panel.frame.minY)
            if abs(bx - panel.frame.minX) > 1 || abs(by - panel.frame.minY) > 1 {
                panel.setFrameOrigin(NSPoint(x: bx.rounded(), y: by.rounded()))
                syncPreciseSpriteOriginFromPanel()
            }
        }
        let fps = ticksSinceLog; ticksSinceLog = 0
        let avgTickMs = tickSamples > 0 ? (tickNanos / Double(tickSamples) * 1000) : 0
        let avgDrawMs = drawCount > 0 ? (drawNanos / Double(drawCount) * 1000) : 0
        log(String(
            format: "position x=%d y=%d skin=%@ chip=%@ mode=%@ ctx=%@ state=%@ row=%d mirror=%d frame=%d/%d tick/s=%d draws=%d tickms=%.3f drawms=%.3f sleepy=%d tier=%d bond=%.1f remind=%@",
            Int(panel.frame.minX), Int(panel.frame.minY),
            skinId, colorChip.rawValue, paused ? "paused" : movementMode.rawValue,
            workContext.rawValue, state, row, mirrored ? 1 : 0, frame, cols,
            fps, drawCount, avgTickMs, avgDrawMs,
            sleepy ? 1 : 0, effectiveBondTier, bondScore,
            activeReminder?.rawValue ?? "none"
        ))
        drawNanos = 0; drawCount = 0; tickNanos = 0; tickSamples = 0
    }
}

let app = NSApplication.shared
let delegate = PetController()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
