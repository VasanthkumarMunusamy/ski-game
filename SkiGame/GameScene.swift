import SpriteKit
import UIKit

// MARK: - Course objects

private enum ObjectKind {
    case tree
    case jump(power: CGFloat, style: Int)   // style: 0 kicker, 1 mogul, 2 cliff, 3 log ramp
    case coin(airHeight: CGFloat)           // 0 = ground coin, >0 = arc coin over a jump
    case gate
    case stripe
}

private final class CourseObject {
    let distance: CGFloat
    let x: CGFloat              // -1 ... 1 across the piste (trees may sit outside)
    let kind: ObjectKind
    var node: SKNode?
    var resolved = false        // collision/collection already handled

    init(distance: CGFloat, x: CGFloat, kind: ObjectKind) {
        self.distance = distance
        self.x = x
        self.kind = kind
    }
}

// MARK: - Scene

final class GameScene: SKScene {

    /// Set from SwiftUI before presenting. Nil = illustrated placeholder face.
    var faceImage: UIImage?

    // Course constants
    private let courseLength: CGFloat = 1500
    private let viewDistance: CGFloat = 120

    private enum State { case countdown, racing, paused, finished }
    private var state: State = .countdown
    private var countdownValue = 3
    private var countdownTimer: TimeInterval = 0

    // Player / race state
    private var playerDistance: CGFloat = 0
    private var playerX: CGFloat = 0
    private var targetX: CGFloat = 0
    private var speed: CGFloat = 0            // m/s
    private var boostSpeed: CGFloat = 0
    private var elapsed: TimeInterval = 0
    private var timeBonus: TimeInterval = 0
    private var coinsCollected = 0
    private var meter: CGFloat = 0            // 0 ... 100
    private var invulnerableUntil: TimeInterval = 0
    private var lastUpdate: TimeInterval = 0
    private var isMuted = false

    // Air state
    private var airHeight: CGFloat = 0        // metres above snow
    private var airVelocity: CGFloat = 0
    private var airTime: TimeInterval = 0
    private var isFlipping = false

    private var objects: [CourseObject] = []

    // Ghost rival: samples of the best run, replayed by race clock.
    private struct GhostSample: Codable {
        var t: Double
        var dist: Double
        var x: Double
        var air: Double
    }
    private var ghostSamples: [GhostSample] = []
    private var recording: [GhostSample] = []
    private var lastSampleTime: TimeInterval = -1
    private var ghostNode = SKNode()

    // Yeti chase
    private var yetiActive = false
    private var yetiDistance: CGFloat = 0   // course distance of the yeti
    private var yetiX: CGFloat = 0
    private var yetiCooldownUntil: TimeInterval = 0
    private var yetiNode = SKNode()
    private let ghostLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
    private let yetiLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")

    // Nodes
    private let worldNode = SKNode()
    private var skierNode = SKNode()
    private var skierBody = SKNode()
    private var shadowNode = SKShapeNode()
    private var sprayEmitter: SKEmitterNode?
    private var mountainFar = SKShapeNode()
    private var mountainNear = SKShapeNode()

    private let timeLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let speedLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let coinLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let distanceLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
    private let centerLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let subLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
    private var meterFill = SKShapeNode()
    private var meterBack = SKShapeNode()
    private var trickButton = SKNode()
    private var trickLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private var pauseLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private var muteLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")

    // Layout helpers (recomputed from size so it fits any iPhone)
    private var horizonY: CGFloat { size.height * 0.70 }
    private var playerBaseY: CGFloat { size.height * 0.20 }
    private var centerX: CGFloat { size.width / 2 }
    private var pisteHalfBottom: CGFloat { size.width * 0.62 }
    private var pisteHalfTop: CGFloat { size.width * 0.055 }

    // MARK: Lifecycle

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.55, green: 0.75, blue: 0.95, alpha: 1)
        addChild(worldNode)
        buildBackground()
        buildSkier()
        buildGhostAndYeti()
        buildHUD()
        generateCourse()
        SoundEngine.shared.start()
        resetRace()
    }

    func stopRace() {
        SoundEngine.shared.setSpeedFraction(0)
    }

    private func resetRace() {
        for object in objects { object.node?.removeFromParent(); object.node = nil }
        generateCourse()
        playerDistance = 0
        playerX = 0
        targetX = 0
        speed = 0
        boostSpeed = 0
        elapsed = 0
        timeBonus = 0
        coinsCollected = 0
        meter = 0
        airHeight = 0
        airVelocity = 0
        airTime = 0
        isFlipping = false
        skierBody.zRotation = 0
        recording = []
        lastSampleTime = -1
        loadGhost()
        yetiActive = false
        yetiDistance = 0
        yetiX = 0
        yetiCooldownUntil = 0
        yetiNode.isHidden = true
        ghostNode.isHidden = true
        yetiLabel.text = ""
        ghostLabel.text = ghostSamples.isEmpty ? "" : "👻 Racing your best run"
        state = .countdown
        countdownValue = 3
        countdownTimer = 0
        centerLabel.text = "3"
        subLabel.text = "Drag your thumb to steer"
        SoundEngine.shared.beep(frequency: 660)
        updateHUD()
    }

    // MARK: Course generation

    private func generateCourse() {
        objects.removeAll()

        // Snow stripes streaming past give the speed sensation.
        var d: CGFloat = 0
        while d < courseLength {
            objects.append(CourseObject(distance: d, x: 0, kind: .stripe))
            d += 12
        }

        // Trees: clusters get denser further down the course.
        d = 60
        while d < courseLength - 30 {
            let progress = d / courseLength
            let clusterSize = Int.random(in: 1...(2 + Int(progress * 4)))
            for _ in 0..<clusterSize {
                let x = CGFloat.random(in: -1.25...1.25)
                objects.append(CourseObject(distance: d + CGFloat.random(in: -4...4),
                                            x: x, kind: .tree))
            }
            // Decorative trees outside the piste.
            if Bool.random() {
                let side: CGFloat = Bool.random() ? -1 : 1
                objects.append(CourseObject(distance: d,
                                            x: side * CGFloat.random(in: 1.35...1.9),
                                            kind: .tree))
            }
            d += CGFloat.random(in: 16...30) - progress * 6
        }

        // Jumps: lots of them, including right before tree clusters so a
        // good launch clears the trees. Coin arcs reward taking the jump.
        d = 90
        while d < courseLength - 60 {
            let x = CGFloat.random(in: -0.75...0.75)
            let style = Int.random(in: 0...3)
            let power: CGFloat = style == 1 ? CGFloat.random(in: 4.5...6)
                                            : CGFloat.random(in: 6.5...9.5)
            objects.append(CourseObject(distance: d, x: x,
                                        kind: .jump(power: power, style: style)))
            // Coin arc over the jump.
            if Bool.random() {
                for i in 0..<5 {
                    let arc = sin(CGFloat(i) / 4 * .pi) * 1.6
                    objects.append(CourseObject(distance: d + 4 + CGFloat(i) * 5,
                                                x: x, kind: .coin(airHeight: 0.4 + arc)))
                }
            }
            d += CGFloat.random(in: 38...72)
        }

        // Coin lines on risky lines near the piste edges / trees.
        d = 70
        while d < courseLength - 40 {
            let x = CGFloat.random(in: -0.95...0.95)
            let count = Int.random(in: 4...7)
            for i in 0..<count {
                objects.append(CourseObject(distance: d + CGFloat(i) * 6,
                                            x: x, kind: .coin(airHeight: 0)))
            }
            d += CGFloat.random(in: 55...110)
        }

        // Slalom gates: thread them for a time bonus.
        d = 140
        while d < courseLength - 40 {
            objects.append(CourseObject(distance: d,
                                        x: CGFloat.random(in: -0.6...0.6), kind: .gate))
            d += CGFloat.random(in: 90...150)
        }

        objects.sort { $0.distance < $1.distance }
    }

    // MARK: Background

    private func buildBackground() {
        // Sky gradient
        let sky = SKSpriteNode(texture: Self.gradientTexture(
            top: UIColor(red: 0.30, green: 0.58, blue: 0.92, alpha: 1),
            bottom: UIColor(red: 0.82, green: 0.91, blue: 1.0, alpha: 1),
            size: CGSize(width: 64, height: 512)))
        sky.size = CGSize(width: size.width * 1.4, height: size.height * 0.45)
        sky.position = CGPoint(x: centerX, y: size.height * 0.82)
        sky.zPosition = -100
        worldNode.addChild(sky)

        // Sun
        let sun = SKShapeNode(circleOfRadius: 34)
        sun.fillColor = UIColor(red: 1, green: 0.95, blue: 0.75, alpha: 1)
        sun.strokeColor = .clear
        sun.position = CGPoint(x: size.width * 0.80, y: size.height * 0.90)
        sun.zPosition = -99
        worldNode.addChild(sun)

        mountainFar = Self.ridgeNode(width: size.width * 1.6, height: size.height * 0.20,
                                     color: UIColor(red: 0.62, green: 0.74, blue: 0.90, alpha: 1),
                                     seed: 7)
        mountainFar.position = CGPoint(x: centerX, y: horizonY - 6)
        mountainFar.zPosition = -95
        worldNode.addChild(mountainFar)

        mountainNear = Self.ridgeNode(width: size.width * 1.6, height: size.height * 0.13,
                                      color: UIColor(red: 0.45, green: 0.62, blue: 0.84, alpha: 1),
                                      seed: 13)
        mountainNear.position = CGPoint(x: centerX, y: horizonY - 10)
        mountainNear.zPosition = -94
        worldNode.addChild(mountainNear)

        // Off-piste snow (whole lower screen), then the groomed piste trapezoid.
        let snowField = SKShapeNode(rect: CGRect(x: -size.width * 0.3, y: 0,
                                                 width: size.width * 1.6, height: horizonY + 4))
        snowField.fillColor = UIColor(red: 0.86, green: 0.91, blue: 0.99, alpha: 1)
        snowField.strokeColor = .clear
        snowField.zPosition = -90
        worldNode.addChild(snowField)

        let piste = SKShapeNode()
        let path = CGMutablePath()
        path.move(to: CGPoint(x: centerX - pisteHalfTop, y: horizonY))
        path.addLine(to: CGPoint(x: centerX + pisteHalfTop, y: horizonY))
        path.addLine(to: CGPoint(x: centerX + pisteHalfBottom, y: -20))
        path.addLine(to: CGPoint(x: centerX - pisteHalfBottom, y: -20))
        path.closeSubpath()
        piste.path = path
        piste.fillColor = UIColor(red: 0.97, green: 0.985, blue: 1.0, alpha: 1)
        piste.strokeColor = UIColor(red: 0.75, green: 0.85, blue: 0.98, alpha: 1)
        piste.lineWidth = 3
        piste.zPosition = -89
        worldNode.addChild(piste)

        // Falling snow
        let snow = SKEmitterNode()
        snow.particleTexture = Self.dotTexture(radius: 3, color: .white)
        snow.particleBirthRate = 60
        snow.particleLifetime = 4
        snow.particleSpeed = 55
        snow.emissionAngle = -.pi / 2
        snow.emissionAngleRange = 0.5
        snow.particleAlpha = 0.85
        snow.particleAlphaRange = 0.3
        snow.particleScale = 0.7
        snow.particleScaleRange = 0.6
        snow.particlePositionRange = CGVector(dx: size.width, dy: 10)
        snow.position = CGPoint(x: centerX, y: size.height + 10)
        snow.zPosition = 500
        addChild(snow)
    }

    private static func ridgeNode(width: CGFloat, height: CGFloat,
                                  color: UIColor, seed: Int) -> SKShapeNode {
        var rng = SeededRNG(seed: UInt64(seed))
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -width / 2, y: 0))
        let peaks = 9
        for i in 0...peaks {
            let x = -width / 2 + width * CGFloat(i) / CGFloat(peaks)
            let peak = i % 2 == 0
            let y = peak ? height * CGFloat(rng.next(in: 0.55...1.0))
                         : height * CGFloat(rng.next(in: 0.15...0.4))
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: width / 2, y: 0))
        path.closeSubpath()
        let node = SKShapeNode(path: path)
        node.fillColor = color
        node.strokeColor = .clear
        return node
    }

    // MARK: Skier

    private func buildSkier() {
        shadowNode = SKShapeNode(ellipseOf: CGSize(width: 92, height: 20))
        shadowNode.fillColor = UIColor.black.withAlphaComponent(0.22)
        shadowNode.strokeColor = .clear
        shadowNode.zPosition = 90
        worldNode.addChild(shadowNode)

        skierNode.zPosition = 200
        worldNode.addChild(skierNode)
        skierNode.addChild(skierBody)

        // Skis
        for offset: CGFloat in [-15, 15] {
            let ski = SKShapeNode(rectOf: CGSize(width: 9, height: 86), cornerRadius: 4)
            ski.fillColor = UIColor(red: 0.92, green: 0.25, blue: 0.20, alpha: 1)
            ski.strokeColor = UIColor(red: 0.6, green: 0.1, blue: 0.08, alpha: 1)
            ski.position = CGPoint(x: offset, y: 6)
            skierBody.addChild(ski)
        }
        // Boots + legs (bent, athletic stance)
        for offset: CGFloat in [-15, 15] {
            let leg = SKShapeNode()
            let p = CGMutablePath()
            p.move(to: CGPoint(x: offset, y: 34))
            p.addLine(to: CGPoint(x: offset * 1.25, y: 62))
            p.addLine(to: CGPoint(x: offset * 0.8, y: 88))
            leg.path = p
            leg.strokeColor = UIColor(red: 0.13, green: 0.16, blue: 0.28, alpha: 1)
            leg.lineWidth = 15
            leg.lineCap = .round
            skierBody.addChild(leg)
        }
        // Jacket torso
        let torso = SKShapeNode(rectOf: CGSize(width: 58, height: 66), cornerRadius: 18)
        torso.fillColor = UIColor(red: 0.95, green: 0.45, blue: 0.10, alpha: 1)
        torso.strokeColor = UIColor(red: 0.75, green: 0.30, blue: 0.05, alpha: 1)
        torso.lineWidth = 2
        torso.position = CGPoint(x: 0, y: 112)
        skierBody.addChild(torso)
        // Jacket zipper stripe
        let zip = SKShapeNode(rectOf: CGSize(width: 6, height: 60), cornerRadius: 3)
        zip.fillColor = UIColor.white.withAlphaComponent(0.85)
        zip.strokeColor = .clear
        zip.position = CGPoint(x: 0, y: 112)
        skierBody.addChild(zip)

        // Arms + poles
        for side: CGFloat in [-1, 1] {
            let arm = SKShapeNode()
            let p = CGMutablePath()
            p.move(to: CGPoint(x: side * 26, y: 134))
            p.addLine(to: CGPoint(x: side * 46, y: 104))
            arm.path = p
            arm.strokeColor = UIColor(red: 0.95, green: 0.45, blue: 0.10, alpha: 1)
            arm.lineWidth = 13
            arm.lineCap = .round
            skierBody.addChild(arm)

            let pole = SKShapeNode()
            let pp = CGMutablePath()
            pp.move(to: CGPoint(x: side * 46, y: 104))
            pp.addLine(to: CGPoint(x: side * 58, y: 40))
            pole.path = pp
            pole.strokeColor = UIColor.darkGray
            pole.lineWidth = 3
            skierBody.addChild(pole)
        }

        // Head: the player's face, circular-cropped, with helmet rim.
        let faceSprite = SKSpriteNode(texture: Self.faceTexture(from: faceImage))
        faceSprite.size = CGSize(width: 62, height: 62)
        faceSprite.position = CGPoint(x: 0, y: 168)
        faceSprite.name = "face"
        skierBody.addChild(faceSprite)

        let helmet = SKShapeNode()
        let hp = CGMutablePath()
        hp.addArc(center: CGPoint(x: 0, y: 172), radius: 33,
                  startAngle: .pi * 0.08, endAngle: .pi * 0.92, clockwise: false)
        helmet.path = hp
        helmet.strokeColor = UIColor(red: 0.10, green: 0.35, blue: 0.75, alpha: 1)
        helmet.lineWidth = 11
        helmet.lineCap = .round
        skierBody.addChild(helmet)

        // Snow spray behind the skis
        let spray = SKEmitterNode()
        spray.particleTexture = Self.dotTexture(radius: 4, color: .white)
        spray.particleBirthRate = 0
        spray.particleLifetime = 0.55
        spray.particleSpeed = 130
        spray.particleSpeedRange = 70
        spray.emissionAngle = -.pi / 2
        spray.emissionAngleRange = 0.9
        spray.particleAlpha = 0.9
        spray.particleAlphaSpeed = -1.6
        spray.particleScale = 0.8
        spray.particleScaleSpeed = 1.4
        spray.position = CGPoint(x: 0, y: -6)
        spray.zPosition = -1
        skierNode.addChild(spray)
        sprayEmitter = spray
    }

    /// Circular face texture from the player's photo, or an illustrated
    /// placeholder until they pick one in the app.
    private static func faceTexture(from image: UIImage?) -> SKTexture {
        let side: CGFloat = 256
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        let rendered = renderer.image { ctx in
            let rect = CGRect(x: 0, y: 0, width: side, height: side)
            ctx.cgContext.addEllipse(in: rect)
            ctx.cgContext.clip()
            if let image {
                // Aspect-fill the square crop into the circle.
                image.draw(in: rect)
            } else {
                // Illustrated placeholder skier face.
                UIColor(red: 1.0, green: 0.85, blue: 0.70, alpha: 1).setFill()
                ctx.cgContext.fill(rect)
                // Goggles
                UIColor(red: 0.10, green: 0.35, blue: 0.75, alpha: 1).setFill()
                UIBezierPath(roundedRect: CGRect(x: 28, y: 92, width: 200, height: 58),
                             cornerRadius: 26).fill()
                UIColor.white.withAlphaComponent(0.55).setFill()
                UIBezierPath(roundedRect: CGRect(x: 48, y: 102, width: 70, height: 20),
                             cornerRadius: 10).fill()
                // Smile
                UIColor(red: 0.45, green: 0.25, blue: 0.15, alpha: 1).setStroke()
                let smile = UIBezierPath(arcCenter: CGPoint(x: 128, y: 168), radius: 42,
                                         startAngle: 0.25 * .pi, endAngle: 0.75 * .pi,
                                         clockwise: true)
                smile.lineWidth = 9
                smile.lineCapStyle = .round
                smile.stroke()
                // Rosy cheeks
                UIColor(red: 1, green: 0.55, blue: 0.5, alpha: 0.55).setFill()
                UIBezierPath(ovalIn: CGRect(x: 34, y: 160, width: 40, height: 26)).fill()
                UIBezierPath(ovalIn: CGRect(x: 182, y: 160, width: 40, height: 26)).fill()
            }
            // White rim
            ctx.cgContext.resetClip()
            UIColor.white.setStroke()
            let rim = UIBezierPath(ovalIn: rect.insetBy(dx: 5, dy: 5))
            rim.lineWidth = 10
            rim.stroke()
        }
        return SKTexture(image: rendered)
    }

    // MARK: HUD

    private func buildHUD() {
        func style(_ label: SKLabelNode, size: CGFloat) {
            label.fontSize = size
            label.fontColor = .white
            label.zPosition = 1000
        }
        style(timeLabel, size: 34)
        timeLabel.horizontalAlignmentMode = .center
        timeLabel.position = CGPoint(x: centerX, y: size.height - 64)
        addChild(timeLabel)

        style(speedLabel, size: 22)
        speedLabel.horizontalAlignmentMode = .left
        speedLabel.position = CGPoint(x: 18, y: size.height - 108)
        addChild(speedLabel)

        style(coinLabel, size: 22)
        coinLabel.horizontalAlignmentMode = .left
        coinLabel.position = CGPoint(x: 18, y: size.height - 140)
        addChild(coinLabel)

        style(distanceLabel, size: 18)
        distanceLabel.horizontalAlignmentMode = .right
        distanceLabel.position = CGPoint(x: size.width - 18, y: size.height - 108)
        addChild(distanceLabel)

        style(centerLabel, size: 64)
        centerLabel.position = CGPoint(x: centerX, y: size.height * 0.58)
        addChild(centerLabel)

        style(subLabel, size: 20)
        subLabel.position = CGPoint(x: centerX, y: size.height * 0.58 - 52)
        addChild(subLabel)

        // Boost / trick meter (bottom-left)
        let meterWidth: CGFloat = 170
        meterBack = SKShapeNode(rectOf: CGSize(width: meterWidth, height: 20), cornerRadius: 10)
        meterBack.fillColor = UIColor.black.withAlphaComponent(0.35)
        meterBack.strokeColor = UIColor.white.withAlphaComponent(0.8)
        meterBack.lineWidth = 2
        meterBack.position = CGPoint(x: 18 + meterWidth / 2, y: 52)
        meterBack.zPosition = 1000
        addChild(meterBack)

        meterFill = SKShapeNode(rectOf: CGSize(width: meterWidth - 6, height: 14), cornerRadius: 7)
        meterFill.fillColor = UIColor(red: 1, green: 0.78, blue: 0.15, alpha: 1)
        meterFill.strokeColor = .clear
        meterFill.position = meterBack.position
        meterFill.zPosition = 1001
        addChild(meterFill)

        let meterTitle = SKLabelNode(fontNamed: "AvenirNext-Bold")
        meterTitle.text = "BOOST"
        meterTitle.fontSize = 13
        meterTitle.fontColor = .white
        meterTitle.horizontalAlignmentMode = .left
        meterTitle.position = CGPoint(x: 20, y: 72)
        meterTitle.zPosition = 1000
        addChild(meterTitle)

        // Big thumb-friendly TRICK button (bottom-right)
        let buttonBack = SKShapeNode(circleOfRadius: 46)
        buttonBack.fillColor = UIColor.black.withAlphaComponent(0.35)
        buttonBack.strokeColor = UIColor.white.withAlphaComponent(0.8)
        buttonBack.lineWidth = 3
        buttonBack.name = "trick"
        trickButton.addChild(buttonBack)
        trickLabel.text = "TRICK"
        trickLabel.fontSize = 19
        trickLabel.fontColor = UIColor.white.withAlphaComponent(0.55)
        trickLabel.verticalAlignmentMode = .center
        trickLabel.name = "trick"
        trickButton.addChild(trickLabel)
        trickButton.position = CGPoint(x: size.width - 68, y: 78)
        trickButton.zPosition = 1000
        addChild(trickButton)

        style(ghostLabel, size: 17)
        ghostLabel.fontColor = UIColor(red: 0.75, green: 0.9, blue: 1, alpha: 1)
        ghostLabel.position = CGPoint(x: centerX, y: size.height - 92)
        addChild(ghostLabel)

        style(yetiLabel, size: 19)
        yetiLabel.fontColor = UIColor(red: 1, green: 0.45, blue: 0.4, alpha: 1)
        yetiLabel.position = CGPoint(x: centerX, y: size.height - 118)
        addChild(yetiLabel)

        // Pause + mute (top-right, below the SwiftUI Menu button row)
        style(pauseLabel, size: 26)
        pauseLabel.text = "⏸"
        pauseLabel.name = "pause"
        pauseLabel.position = CGPoint(x: size.width - 34, y: size.height - 150)
        addChild(pauseLabel)

        style(muteLabel, size: 24)
        muteLabel.text = "🔊"
        muteLabel.name = "mute"
        muteLabel.position = CGPoint(x: size.width - 34, y: size.height - 190)
        addChild(muteLabel)
    }

    private func updateHUD() {
        let raceTime = max(elapsed - timeBonus, 0)
        timeLabel.text = Self.formatTime(raceTime)
        speedLabel.text = "\(Int((speed + boostSpeed) * 3.6)) km/h"
        coinLabel.text = "🪙 \(coinsCollected)"
        let remaining = max(courseLength - playerDistance, 0)
        distanceLabel.text = "\(Int(remaining)) m"

        let fraction = min(meter / 100, 1)
        meterFill.xScale = max(fraction, 0.001)
        meterFill.position.x = meterBack.position.x - (164 / 2) + (164 * fraction) / 2
        let full = meter >= 100
        meterFill.fillColor = full ? UIColor(red: 1, green: 0.55, blue: 0.1, alpha: 1)
                                   : UIColor(red: 1, green: 0.78, blue: 0.15, alpha: 1)
        trickLabel.fontColor = full ? .white : UIColor.white.withAlphaComponent(0.55)
        if full && trickButton.action(forKey: "pulse") == nil {
            let pulse = SKAction.sequence([
                SKAction.scale(to: 1.12, duration: 0.35),
                SKAction.scale(to: 1.0, duration: 0.35)
            ])
            trickButton.run(SKAction.repeatForever(pulse), withKey: "pulse")
        } else if !full {
            trickButton.removeAction(forKey: "pulse")
            trickButton.setScale(1)
        }
    }

    private static func formatTime(_ t: TimeInterval) -> String {
        let minutes = Int(t) / 60
        let seconds = t - Double(minutes * 60)
        return String(format: "%d:%05.2f", minutes, seconds)
    }

    // MARK: Update loop

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 1.0 / 30.0)
        lastUpdate = currentTime
        guard dt > 0 else { return }

        switch state {
        case .countdown:
            countdownTimer += dt
            if countdownTimer >= 0.85 {
                countdownTimer = 0
                countdownValue -= 1
                if countdownValue > 0 {
                    centerLabel.text = "\(countdownValue)"
                    SoundEngine.shared.beep(frequency: 660)
                } else {
                    centerLabel.text = "GO!"
                    subLabel.text = ""
                    SoundEngine.shared.beep(frequency: 1180, duration: 0.25)
                    state = .racing
                    centerLabel.run(SKAction.sequence([
                        SKAction.wait(forDuration: 0.7),
                        SKAction.run { [weak self] in self?.centerLabel.text = "" }
                    ]))
                }
            }
            layoutWorld()
            return
        case .paused, .finished:
            return
        case .racing:
            break
        }

        elapsed += dt
        let progress = playerDistance / courseLength

        // Speed: accelerates toward a max that grows down the course.
        let maxSpeed: CGFloat = 25 + progress * 16
        if speed < maxSpeed {
            speed = min(speed + 7 * CGFloat(dt), maxSpeed)
        }
        boostSpeed = max(boostSpeed - 6 * CGFloat(dt), 0)
        let effectiveSpeed = speed + boostSpeed

        playerDistance += effectiveSpeed * CGFloat(dt)

        // Steering: ease toward the thumb target; less authority in the air.
        let steerRate: CGFloat = airHeight > 0 ? 2.2 : 5.5
        let previousX = playerX
        playerX += (targetX - playerX) * min(1, steerRate * CGFloat(dt))
        playerX = min(max(playerX, -1.2), 1.2)
        let steerVelocity = dt > 0 ? (playerX - previousX) / CGFloat(dt) : 0

        // Air physics
        if airHeight > 0 || airVelocity > 0 {
            airTime += dt
            airHeight += airVelocity * CGFloat(dt)
            airVelocity -= 22 * CGFloat(dt)
            if airHeight <= 0 {
                land()
            }
        }

        // Record this run for the ghost (10 samples/sec is plenty).
        if elapsed - lastSampleTime >= 0.1 {
            lastSampleTime = elapsed
            recording.append(GhostSample(t: elapsed,
                                         dist: Double(playerDistance),
                                         x: Double(playerX),
                                         air: Double(airHeight)))
        }
        updateGhost()
        updateYeti(dt: dt, effectiveSpeed: effectiveSpeed)

        resolveObjects()
        layoutWorld(steerVelocity: steerVelocity)
        updateHUD()
        SoundEngine.shared.setSpeedFraction(Double(effectiveSpeed) / 45)

        if playerDistance >= courseLength {
            finishRace()
        }
    }

    private func land() {
        let wasAirTime = airTime
        airHeight = 0
        airVelocity = 0
        airTime = 0
        SoundEngine.shared.land()
        burstSpray(intensity: 26)
        if wasAirTime > 0.55 {
            let bonus = wasAirTime * 0.6
            timeBonus += bonus
            meter = min(meter + 10, 100)
            popup(String(format: "AIR %.1fs  -%.1fs", wasAirTime, bonus),
                  color: UIColor(red: 0.4, green: 0.85, blue: 1, alpha: 1))
            boostSpeed = min(boostSpeed + 3, 9)
        }
        if isFlipping {
            isFlipping = false
            skierBody.zRotation = 0
        }
    }

    private func finishRace() {
        state = .finished
        SoundEngine.shared.setSpeedFraction(0)
        SoundEngine.shared.beep(frequency: 1180, duration: 0.3)
        let finalTime = max(elapsed - timeBonus, 0)
        let best = UserDefaults.standard.double(forKey: "bestTime")
        var message = "FINISH  \(Self.formatTime(finalTime))"
        if best == 0 || finalTime < best {
            UserDefaults.standard.set(finalTime, forKey: "bestTime")
            if let data = try? JSONEncoder().encode(recording) {
                UserDefaults.standard.set(data, forKey: "ghostRun")
            }
            message += "\nNEW BEST! 🏆"
        } else {
            message += "\nBest \(Self.formatTime(best))"
        }
        message += "\n🪙 \(coinsCollected)"
        centerLabel.fontSize = 40
        centerLabel.numberOfLines = 0
        centerLabel.text = message
        subLabel.text = "Tap to race again"
    }

    // MARK: Object resolution (collisions, pickups, jumps)

    private func resolveObjects() {
        for object in objects where !object.resolved {
            let z = object.distance - playerDistance
            if z > 2 { break }              // sorted by distance; rest are ahead
            if z < -6 { object.resolved = true; continue }
            guard abs(z) < 1.6 else { continue }
            let dx = abs(object.x - playerX)

            switch object.kind {
            case .tree:
                if dx < 0.14 && airHeight < 1.15 {
                    object.resolved = true
                    crash()
                } else if dx < 0.27 && airHeight < 1.15 && z < 0 {
                    object.resolved = true
                    meter = min(meter + 6, 100)
                    timeBonus += 0.2
                    SoundEngine.shared.whoosh()
                    popup("NEAR MISS! -0.2s +BOOST", color: .yellow)
                } else if z < -1.6 {
                    object.resolved = true
                }
            case .jump(let power, _):
                if dx < 0.34 && airHeight == 0 {
                    object.resolved = true
                    airVelocity = power * (0.75 + speed / 60)
                    airHeight = 0.01
                    airTime = 0
                    popup("JUMP!", color: .white)
                    SoundEngine.shared.beep(frequency: 520, duration: 0.08)
                } else if z < -1.6 {
                    object.resolved = true
                }
            case .coin(let coinHeight):
                let heightOK = coinHeight == 0 ? airHeight < 1.6
                                               : abs(airHeight - coinHeight) < 1.3
                if dx < 0.18 && heightOK {
                    object.resolved = true
                    coinsCollected += 1
                    meter = min(meter + 8, 100)
                    SoundEngine.shared.beep(frequency: 1560, duration: 0.07)
                    if let node = object.node {
                        sparkle(at: node.position)
                        node.removeFromParent()
                        object.node = nil
                    }
                } else if z < -1.6 {
                    object.resolved = true
                }
            case .gate:
                if dx < 0.34 && airHeight < 1.6 {
                    object.resolved = true
                    timeBonus += 0.5
                    meter = min(meter + 5, 100)
                    popup("GATE -0.5s", color: UIColor(red: 0.5, green: 1, blue: 0.6, alpha: 1))
                } else if z < -1.6 {
                    object.resolved = true
                }
            case .stripe:
                object.resolved = true
            }
        }
    }

    private func crash() {
        guard elapsed > invulnerableUntil else { return }
        invulnerableUntil = elapsed + 1.6
        speed = 6
        boostSpeed = 0
        airHeight = 0
        airVelocity = 0
        isFlipping = false
        skierBody.zRotation = 0
        SoundEngine.shared.crash()
        burstSpray(intensity: 60)
        popup("CRASH!", color: UIColor(red: 1, green: 0.4, blue: 0.35, alpha: 1))
        // Screen shake
        let shake = SKAction.sequence([
            SKAction.moveBy(x: 10, y: -6, duration: 0.04),
            SKAction.moveBy(x: -18, y: 8, duration: 0.05),
            SKAction.moveBy(x: 12, y: -4, duration: 0.05),
            SKAction.moveBy(x: -4, y: 2, duration: 0.04)
        ])
        worldNode.run(shake)
        // Brief blink while invulnerable
        skierNode.run(SKAction.repeat(
            SKAction.sequence([SKAction.fadeAlpha(to: 0.35, duration: 0.12),
                               SKAction.fadeAlpha(to: 1, duration: 0.12)]), count: 5))
    }

    // MARK: Trick

    private func triggerTrick() {
        guard state == .racing, meter >= 100 else { return }
        meter = 0
        if airHeight > 0.3 {
            // Backflip
            isFlipping = true
            timeBonus += 2
            popup("BACKFLIP! -2.0s", color: UIColor(red: 1, green: 0.8, blue: 0.2, alpha: 1))
            SoundEngine.shared.beep(frequency: 990, duration: 0.2)
            skierBody.run(SKAction.rotate(byAngle: .pi * 2, duration: 0.75))
        } else {
            // Ground taunt + speed boost
            timeBonus += 1
            boostSpeed = min(boostSpeed + 9, 12)
            popup("TAUNT BOOST! -1.0s", color: UIColor(red: 1, green: 0.8, blue: 0.2, alpha: 1))
            SoundEngine.shared.beep(frequency: 990, duration: 0.2)
            let wiggle = SKAction.sequence([
                SKAction.rotate(byAngle: 0.35, duration: 0.12),
                SKAction.rotate(byAngle: -0.7, duration: 0.18),
                SKAction.rotate(byAngle: 0.35, duration: 0.12)
            ])
            skierBody.run(wiggle)
            burstSpray(intensity: 40)
        }
        updateHUD()
    }

    // MARK: World layout (pseudo-3D projection)

    private func project(distanceAhead z: CGFloat, x: CGFloat) -> (point: CGPoint, scale: CGFloat) {
        let scale = 18 / (max(z, 0) + 18)              // 1 at player, -> 0 at horizon
        let t = 1 - scale
        let y = playerBaseY + (horizonY - playerBaseY) * t
        let half = pisteHalfBottom + (pisteHalfTop - pisteHalfBottom) * t
        return (CGPoint(x: centerX + x * half, y: y), scale)
    }

    private func layoutWorld(steerVelocity: CGFloat = 0) {
        // Parallax mountains drift opposite the skier.
        mountainFar.position.x = centerX - playerX * 14
        mountainNear.position.x = centerX - playerX * 30

        // Course objects
        for object in objects {
            let z = object.distance - playerDistance
            if z < -8 || z > viewDistance {
                if object.node != nil {
                    object.node?.removeFromParent()
                    object.node = nil
                }
                continue
            }
            if object.node == nil {
                object.node = makeNode(for: object)
                if let node = object.node { worldNode.addChild(node) }
            }
            guard let node = object.node else { continue }
            let (point, scale) = project(distanceAhead: z, x: object.x)
            node.position = point
            node.zPosition = 100 - z
            switch object.kind {
            case .stripe:
                let t = 1 - scale
                let half = pisteHalfBottom + (pisteHalfTop - pisteHalfBottom) * t
                node.xScale = (half * 2) / (pisteHalfBottom * 2)
                node.yScale = 0.25 + scale * 0.75
                node.zPosition = -80 + scale
            case .coin(let coinHeight):
                node.setScale(0.25 + scale * 0.95)
                node.position.y += coinHeight * 34 * scale
                // Spin
                node.xScale = (0.25 + scale * 0.95) * abs(cos(CGFloat(elapsed) * 5 + object.distance))
            default:
                node.setScale(0.18 + scale * 1.05)
            }
        }

        // Skier
        let skierScreenX = centerX + playerX * pisteHalfBottom
        let airLift = airHeight * 30
        skierNode.position = CGPoint(x: skierScreenX, y: playerBaseY + airLift)
        let airScale = 1 + airHeight * 0.07
        skierNode.setScale(airScale)
        if !isFlipping {
            let lean = min(max(-steerVelocity * 0.16, -0.45), 0.45)
            skierBody.zRotation += (lean - skierBody.zRotation) * 0.25
        }

        shadowNode.position = CGPoint(x: skierScreenX, y: playerBaseY + 4)
        let shadowScale = max(1 - airHeight * 0.16, 0.35)
        shadowNode.setScale(shadowScale)
        shadowNode.alpha = shadowScale

        if let spray = sprayEmitter {
            let carving = abs(steerVelocity) > 0.4
            spray.particleBirthRate = (state == .racing && airHeight == 0)
                ? (carving ? 160 : 45) * (speed / 30)
                : 0
        }
    }

    private func makeNode(for object: CourseObject) -> SKNode {
        switch object.kind {
        case .tree:
            let sprite = SKSpriteNode(texture: Self.treeTexture())
            sprite.size = CGSize(width: 150, height: 250)
            sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
            return sprite
        case .jump(_, let style):
            let sprite = SKSpriteNode(texture: Self.rampTexture(style: style))
            sprite.size = CGSize(width: 190, height: style == 1 ? 70 : 105)
            sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
            return sprite
        case .coin:
            let sprite = SKSpriteNode(texture: Self.coinTexture())
            sprite.size = CGSize(width: 46, height: 46)
            return sprite
        case .gate:
            let node = SKNode()
            for side: CGFloat in [-1, 1] {
                let pole = SKShapeNode(rectOf: CGSize(width: 8, height: 92), cornerRadius: 3)
                pole.fillColor = side < 0 ? UIColor(red: 0.15, green: 0.4, blue: 0.95, alpha: 1)
                                          : UIColor(red: 0.92, green: 0.25, blue: 0.2, alpha: 1)
                pole.strokeColor = .clear
                pole.position = CGPoint(x: side * 82, y: 46)
                node.addChild(pole)
                let flag = SKShapeNode(rectOf: CGSize(width: 34, height: 24), cornerRadius: 3)
                flag.fillColor = pole.fillColor
                flag.strokeColor = .clear
                flag.position = CGPoint(x: side * 82 - side * 17, y: 78)
                node.addChild(flag)
            }
            return node
        case .stripe:
            let stripe = SKShapeNode(rectOf: CGSize(width: pisteHalfBottom * 2, height: 7))
            stripe.fillColor = UIColor(red: 0.82, green: 0.90, blue: 1.0, alpha: 0.9)
            stripe.strokeColor = .clear
            return stripe
        }
    }

    // MARK: Ghost rival + yeti

    private func loadGhost() {
        if let data = UserDefaults.standard.data(forKey: "ghostRun"),
           let samples = try? JSONDecoder().decode([GhostSample].self, from: data) {
            ghostSamples = samples
        } else {
            ghostSamples = []
        }
    }

    private func buildGhostAndYeti() {
        // Translucent ghost skier (simple silhouette).
        ghostNode.alpha = 0.38
        ghostNode.zPosition = 190
        ghostNode.isHidden = true
        let gBody = SKShapeNode(rectOf: CGSize(width: 54, height: 110), cornerRadius: 24)
        gBody.fillColor = UIColor(red: 0.65, green: 0.85, blue: 1, alpha: 1)
        gBody.strokeColor = .white
        gBody.lineWidth = 2
        gBody.position = CGPoint(x: 0, y: 95)
        ghostNode.addChild(gBody)
        let gHead = SKShapeNode(circleOfRadius: 27)
        gHead.fillColor = UIColor(red: 0.8, green: 0.92, blue: 1, alpha: 1)
        gHead.strokeColor = .white
        gHead.position = CGPoint(x: 0, y: 172)
        ghostNode.addChild(gHead)
        for offset: CGFloat in [-14, 14] {
            let ski = SKShapeNode(rectOf: CGSize(width: 8, height: 80), cornerRadius: 4)
            ski.fillColor = UIColor(red: 0.65, green: 0.85, blue: 1, alpha: 1)
            ski.strokeColor = .clear
            ski.position = CGPoint(x: offset, y: 4)
            ghostNode.addChild(ski)
        }
        let gLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        gLabel.text = "GHOST"
        gLabel.fontSize = 15
        gLabel.fontColor = .white
        gLabel.position = CGPoint(x: 0, y: 212)
        ghostNode.addChild(gLabel)
        worldNode.addChild(ghostNode)

        // Yeti (drawn sprite, big and furry).
        let yetiSprite = SKSpriteNode(texture: Self.yetiTexture())
        yetiSprite.size = CGSize(width: 190, height: 230)
        yetiSprite.anchorPoint = CGPoint(x: 0.5, y: 0)
        yetiNode.addChild(yetiSprite)
        yetiNode.zPosition = 210
        yetiNode.isHidden = true
        worldNode.addChild(yetiNode)
    }

    private func updateGhost() {
        guard !ghostSamples.isEmpty else {
            ghostNode.isHidden = true
            return
        }
        // Find the ghost's position at the current race clock.
        var sample = ghostSamples[ghostSamples.count - 1]
        for candidate in ghostSamples where candidate.t >= elapsed {
            sample = candidate
            break
        }
        let ghostDist = CGFloat(sample.dist)
        let z = ghostDist - playerDistance
        let gap = Int(abs(z))
        ghostLabel.text = z >= 0 ? "👻 Ghost \(gap) m ahead" : "👻 You are \(gap) m ahead"

        guard z > -25 && z < 70 else {
            ghostNode.isHidden = true
            return
        }
        ghostNode.isHidden = false
        if z >= 0 {
            let (point, scale) = project(distanceAhead: z, x: CGFloat(sample.x))
            ghostNode.position = CGPoint(x: point.x, y: point.y + CGFloat(sample.air) * 30 * scale)
            ghostNode.setScale(0.18 + scale * 1.05)
            ghostNode.zPosition = 100 - z
        } else {
            // Behind the player = closer to camera, lower and bigger.
            let behind = min(-z, 25)
            ghostNode.position = CGPoint(
                x: centerX + CGFloat(sample.x) * pisteHalfBottom,
                y: playerBaseY - behind * 4 + CGFloat(sample.air) * 30)
            ghostNode.setScale(1 + behind * 0.02)
            ghostNode.zPosition = 205
        }
    }

    private func updateYeti(dt: TimeInterval, effectiveSpeed: CGFloat) {
        // Spawns late in the run, or sooner if the player is dawdling.
        if !yetiActive {
            let dawdling = elapsed > 30 && playerDistance < 650
            if (playerDistance > 950 || dawdling) && elapsed > yetiCooldownUntil {
                yetiActive = true
                yetiDistance = playerDistance - 48
                yetiX = playerX
                yetiNode.isHidden = false
                popup("🦍 YETI!", color: UIColor(red: 1, green: 0.45, blue: 0.4, alpha: 1))
                SoundEngine.shared.roar()
            } else {
                yetiLabel.text = ""
                return
            }
        }

        // Yeti speed: relentless. Fast skiing pulls away, crashes/slow
        // skiing let it gain. It also homes in on the player's line.
        let progress = playerDistance / courseLength
        let yetiSpeed: CGFloat = 29 + progress * 9
        yetiDistance += yetiSpeed * CGFloat(dt)
        yetiX += min(max(playerX - yetiX, -0.55 * CGFloat(dt)), 0.55 * CGFloat(dt))

        let gap = playerDistance - yetiDistance
        yetiLabel.text = gap > 0 ? "🦍 YETI \(Int(gap)) m behind you!" : ""

        // Render behind the player (closer to camera = lower + bigger).
        let behind = min(max(gap, 0), 60)
        yetiNode.position = CGPoint(
            x: centerX + yetiX * pisteHalfBottom,
            y: playerBaseY - 26 - behind * 3.2)
        yetiNode.setScale(max(1.55 - behind * 0.016, 0.55))
        // Lumbering waddle
        yetiNode.zRotation = sin(CGFloat(elapsed) * 7) * 0.06

        if gap > 85 {
            // Outrun: it gives up for a while.
            yetiActive = false
            yetiNode.isHidden = true
            yetiLabel.text = ""
            yetiCooldownUntil = elapsed + 18
            popup("You outran the yeti! 🎉", color: .white)
            timeBonus += 1
            return
        }

        // Tackle!
        if gap < 2.5 && abs(yetiX - playerX) < 0.32 && airHeight < 1.0 {
            elapsed += 8
            speed = 5
            boostSpeed = 0
            yetiActive = false
            yetiNode.isHidden = true
            yetiLabel.text = ""
            yetiCooldownUntil = elapsed + 20
            SoundEngine.shared.roar()
            SoundEngine.shared.crash()
            burstSpray(intensity: 80)
            popup("YETI TACKLE! +8s 😱", color: UIColor(red: 1, green: 0.4, blue: 0.35, alpha: 1))
            worldNode.run(SKAction.sequence([
                SKAction.moveBy(x: 14, y: -8, duration: 0.05),
                SKAction.moveBy(x: -24, y: 10, duration: 0.06),
                SKAction.moveBy(x: 10, y: -2, duration: 0.05)
            ]))
            skierBody.run(SKAction.rotate(byAngle: .pi * 2, duration: 0.8))
        }
    }

    private static func yetiTexture() -> SKTexture {
        let size = CGSize(width: 380, height: 460)
        let image = UIGraphicsImageRenderer(size: size).image { ctx in
            let c = ctx.cgContext
            let fur = UIColor(red: 0.96, green: 0.97, blue: 1, alpha: 1)
            let shade = UIColor(red: 0.78, green: 0.85, blue: 0.96, alpha: 1)
            // Legs
            shade.setFill()
            c.fillEllipse(in: CGRect(x: 95, y: 360, width: 80, height: 95))
            c.fillEllipse(in: CGRect(x: 205, y: 360, width: 80, height: 95))
            // Body
            fur.setFill()
            c.fillEllipse(in: CGRect(x: 70, y: 120, width: 240, height: 290))
            shade.setFill()
            c.fillEllipse(in: CGRect(x: 120, y: 230, width: 140, height: 150))
            // Arms reaching forward
            fur.setFill()
            c.fillEllipse(in: CGRect(x: 8, y: 170, width: 95, height: 190))
            c.fillEllipse(in: CGRect(x: 277, y: 170, width: 95, height: 190))
            // Claws
            UIColor(red: 0.25, green: 0.28, blue: 0.35, alpha: 1).setFill()
            for x: CGFloat in [22, 52, 82, 292, 322, 352] {
                let claw = CGMutablePath()
                claw.move(to: CGPoint(x: x, y: 348))
                claw.addLine(to: CGPoint(x: x + 10, y: 392))
                claw.addLine(to: CGPoint(x: x + 20, y: 348))
                claw.closeSubpath()
                c.addPath(claw); c.fillPath()
            }
            // Head + face
            fur.setFill()
            c.fillEllipse(in: CGRect(x: 115, y: 18, width: 150, height: 140))
            UIColor(red: 0.55, green: 0.68, blue: 0.88, alpha: 1).setFill()
            c.fillEllipse(in: CGRect(x: 145, y: 52, width: 90, height: 88))
            // Eyes (angry)
            UIColor.black.setFill()
            c.fillEllipse(in: CGRect(x: 162, y: 78, width: 16, height: 16))
            c.fillEllipse(in: CGRect(x: 202, y: 78, width: 16, height: 16))
            UIColor(red: 0.2, green: 0.25, blue: 0.4, alpha: 1).setStroke()
            c.setLineWidth(8)
            c.move(to: CGPoint(x: 154, y: 68)); c.addLine(to: CGPoint(x: 184, y: 80)); c.strokePath()
            c.move(to: CGPoint(x: 226, y: 68)); c.addLine(to: CGPoint(x: 196, y: 80)); c.strokePath()
            // Roaring mouth with fangs
            UIColor(red: 0.45, green: 0.12, blue: 0.18, alpha: 1).setFill()
            c.fillEllipse(in: CGRect(x: 162, y: 104, width: 56, height: 34))
            UIColor.white.setFill()
            for x: CGFloat in [170, 196] {
                let fang = CGMutablePath()
                fang.move(to: CGPoint(x: x, y: 106))
                fang.addLine(to: CGPoint(x: x + 7, y: 124))
                fang.addLine(to: CGPoint(x: x + 14, y: 106))
                fang.closeSubpath()
                c.addPath(fang); c.fillPath()
            }
        }
        return SKTexture(image: image)
    }

    // MARK: Effects

    private func popup(_ text: String, color: UIColor) {
        let label = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        label.text = text
        label.fontSize = 26
        label.fontColor = color
        label.position = CGPoint(x: centerX, y: size.height * 0.46)
        label.zPosition = 1100
        addChild(label)
        label.run(SKAction.sequence([
            SKAction.group([
                SKAction.moveBy(x: 0, y: 56, duration: 0.9),
                SKAction.fadeOut(withDuration: 0.9)
            ]),
            SKAction.removeFromParent()
        ]))
    }

    private func sparkle(at point: CGPoint) {
        let ring = SKShapeNode(circleOfRadius: 8)
        ring.strokeColor = UIColor(red: 1, green: 0.85, blue: 0.25, alpha: 1)
        ring.fillColor = .clear
        ring.lineWidth = 3
        ring.position = point
        ring.zPosition = 600
        worldNode.addChild(ring)
        ring.run(SKAction.sequence([
            SKAction.group([SKAction.scale(to: 3.2, duration: 0.35),
                            SKAction.fadeOut(withDuration: 0.35)]),
            SKAction.removeFromParent()
        ]))
    }

    private func burstSpray(intensity: CGFloat) {
        guard let spray = sprayEmitter else { return }
        let burst = SKEmitterNode()
        burst.particleTexture = spray.particleTexture
        burst.numParticlesToEmit = Int(intensity)
        burst.particleBirthRate = 900
        burst.particleLifetime = 0.7
        burst.particleSpeed = 220
        burst.particleSpeedRange = 140
        burst.emissionAngle = .pi / 2
        burst.emissionAngleRange = 1.6
        burst.particleAlpha = 0.95
        burst.particleAlphaSpeed = -1.4
        burst.particleScale = 0.9
        burst.position = skierNode.position
        burst.zPosition = 300
        worldNode.addChild(burst)
        burst.run(SKAction.sequence([SKAction.wait(forDuration: 1),
                                     SKAction.removeFromParent()]))
    }

    // MARK: Touch

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let point = touch.location(in: self)
        let tapped = nodes(at: point).compactMap { $0.name }

        if tapped.contains("trick") {
            triggerTrick()
            return
        }
        if tapped.contains("pause") {
            togglePause()
            return
        }
        if tapped.contains("mute") {
            isMuted.toggle()
            SoundEngine.shared.isMuted = isMuted
            muteLabel.text = isMuted ? "🔇" : "🔊"
            return
        }
        if state == .finished {
            centerLabel.fontSize = 64
            centerLabel.numberOfLines = 1
            resetRace()
            return
        }
        updateSteering(to: point)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, state == .racing else { return }
        updateSteering(to: touch.location(in: self))
    }

    private func updateSteering(to point: CGPoint) {
        targetX = min(max((point.x - centerX) / pisteHalfBottom, -1.2), 1.2)
    }

    private func togglePause() {
        if state == .racing {
            state = .paused
            centerLabel.text = "PAUSED"
            subLabel.text = "Tap ⏸ to resume"
            SoundEngine.shared.setSpeedFraction(0)
        } else if state == .paused {
            state = .racing
            centerLabel.text = ""
            subLabel.text = ""
        }
    }

    // MARK: Generated textures

    private static var cachedTree: SKTexture?
    private static var cachedCoin: SKTexture?
    private static var cachedRamps: [Int: SKTexture] = [:]

    private static func treeTexture() -> SKTexture {
        if let cachedTree { return cachedTree }
        let size = CGSize(width: 300, height: 500)
        let image = UIGraphicsImageRenderer(size: size).image { ctx in
            let c = ctx.cgContext
            // Trunk
            UIColor(red: 0.36, green: 0.24, blue: 0.15, alpha: 1).setFill()
            c.fill(CGRect(x: 138, y: 420, width: 24, height: 80))
            // Layered pine branches, dark at the back, lighter toward tips
            let layers = 7
            for i in 0..<layers {
                let t = CGFloat(i) / CGFloat(layers - 1)          // 0 top, 1 bottom
                let width = 60 + t * 230
                let topY = 18 + t * 330
                let height: CGFloat = 105
                let shade = 0.16 + t * 0.10
                UIColor(red: 0.05, green: shade + 0.22, blue: 0.14, alpha: 1).setFill()
                let path = CGMutablePath()
                path.move(to: CGPoint(x: 150, y: topY))
                path.addLine(to: CGPoint(x: 150 + width / 2, y: topY + height))
                path.addQuadCurve(to: CGPoint(x: 150 - width / 2, y: topY + height),
                                  control: CGPoint(x: 150, y: topY + height - 26))
                path.closeSubpath()
                c.addPath(path)
                c.fillPath()
                // Snow dusting on branch edges
                UIColor.white.withAlphaComponent(0.75).setStroke()
                c.setLineWidth(5)
                c.move(to: CGPoint(x: 150 - width / 2 + 8, y: topY + height - 4))
                c.addQuadCurve(to: CGPoint(x: 150 + width / 2 - 8, y: topY + height - 4),
                               control: CGPoint(x: 150, y: topY + height - 30))
                c.strokePath()
            }
            // Snow cap
            UIColor.white.setFill()
            c.fillEllipse(in: CGRect(x: 128, y: 6, width: 44, height: 24))
        }
        let texture = SKTexture(image: image)
        cachedTree = texture
        return texture
    }

    private static func rampTexture(style: Int) -> SKTexture {
        if let cached = cachedRamps[style] { return cached }
        let size = CGSize(width: 380, height: 220)
        let image = UIGraphicsImageRenderer(size: size).image { ctx in
            let c = ctx.cgContext
            switch style {
            case 1: // Mogul bump
                UIColor(red: 0.93, green: 0.96, blue: 1, alpha: 1).setFill()
                c.fillEllipse(in: CGRect(x: 30, y: 90, width: 320, height: 150))
                UIColor(red: 0.78, green: 0.87, blue: 0.99, alpha: 1).setFill()
                c.fillEllipse(in: CGRect(x: 60, y: 130, width: 260, height: 90))
                UIColor.white.setFill()
                c.fillEllipse(in: CGRect(x: 110, y: 92, width: 160, height: 46))
            case 2: // Cliff / ledge drop
                UIColor(red: 0.42, green: 0.44, blue: 0.50, alpha: 1).setFill()
                let rock = CGMutablePath()
                rock.move(to: CGPoint(x: 40, y: 220))
                rock.addLine(to: CGPoint(x: 70, y: 80))
                rock.addLine(to: CGPoint(x: 310, y: 80))
                rock.addLine(to: CGPoint(x: 345, y: 220))
                rock.closeSubpath()
                c.addPath(rock); c.fillPath()
                UIColor(red: 0.30, green: 0.32, blue: 0.38, alpha: 1).setFill()
                c.fill(CGRect(x: 150, y: 110, width: 26, height: 110))
                c.fill(CGRect(x: 245, y: 100, width: 18, height: 120))
                UIColor.white.setFill()
                c.fillEllipse(in: CGRect(x: 45, y: 52, width: 290, height: 52))
            case 3: // Fallen-log ramp
                UIColor(red: 0.45, green: 0.32, blue: 0.20, alpha: 1).setFill()
                let log = UIBezierPath(roundedRect: CGRect(x: 30, y: 140, width: 320, height: 58),
                                       cornerRadius: 28)
                log.fill()
                UIColor(red: 0.60, green: 0.44, blue: 0.28, alpha: 1).setFill()
                c.fillEllipse(in: CGRect(x: 30, y: 140, width: 58, height: 58))
                UIColor.white.setFill()
                c.fillEllipse(in: CGRect(x: 55, y: 112, width: 270, height: 44))
            default: // Snow kicker
                let ramp = CGMutablePath()
                ramp.move(to: CGPoint(x: 15, y: 220))
                ramp.addQuadCurve(to: CGPoint(x: 330, y: 62),
                                  control: CGPoint(x: 210, y: 215))
                ramp.addLine(to: CGPoint(x: 360, y: 92))
                ramp.addLine(to: CGPoint(x: 360, y: 220))
                ramp.closeSubpath()
                UIColor(red: 0.94, green: 0.97, blue: 1, alpha: 1).setFill()
                c.addPath(ramp); c.fillPath()
                // Shaded face
                UIColor(red: 0.76, green: 0.86, blue: 0.99, alpha: 1).setFill()
                let shade = CGMutablePath()
                shade.move(to: CGPoint(x: 330, y: 62))
                shade.addLine(to: CGPoint(x: 360, y: 92))
                shade.addLine(to: CGPoint(x: 360, y: 220))
                shade.addLine(to: CGPoint(x: 300, y: 220))
                shade.closeSubpath()
                c.addPath(shade); c.fillPath()
                // Lip highlight
                UIColor.white.setStroke()
                c.setLineWidth(9)
                c.move(to: CGPoint(x: 300, y: 78))
                c.addLine(to: CGPoint(x: 348, y: 92))
                c.strokePath()
            }
            // Red marker flags on both sides so jumps read at speed
            for x: CGFloat in [26, 340] {
                UIColor.darkGray.setStroke()
                c.setLineWidth(5)
                c.move(to: CGPoint(x: x, y: 220))
                c.addLine(to: CGPoint(x: x, y: 120))
                c.strokePath()
                UIColor(red: 0.92, green: 0.25, blue: 0.2, alpha: 1).setFill()
                let flag = CGMutablePath()
                flag.move(to: CGPoint(x: x, y: 120))
                flag.addLine(to: CGPoint(x: x + 34, y: 132))
                flag.addLine(to: CGPoint(x: x, y: 146))
                flag.closeSubpath()
                c.addPath(flag); c.fillPath()
            }
        }
        let texture = SKTexture(image: image)
        cachedRamps[style] = texture
        return texture
    }

    private static func coinTexture() -> SKTexture {
        if let cachedCoin { return cachedCoin }
        let size = CGSize(width: 128, height: 128)
        let image = UIGraphicsImageRenderer(size: size).image { ctx in
            let c = ctx.cgContext
            UIColor(red: 0.85, green: 0.62, blue: 0.08, alpha: 1).setFill()
            c.fillEllipse(in: CGRect(x: 6, y: 6, width: 116, height: 116))
            UIColor(red: 1, green: 0.82, blue: 0.22, alpha: 1).setFill()
            c.fillEllipse(in: CGRect(x: 16, y: 16, width: 96, height: 96))
            UIColor(red: 0.85, green: 0.62, blue: 0.08, alpha: 1).setStroke()
            c.setLineWidth(5)
            c.strokeEllipse(in: CGRect(x: 28, y: 28, width: 72, height: 72))
            // Star
            UIColor(red: 0.92, green: 0.68, blue: 0.10, alpha: 1).setFill()
            let star = CGMutablePath()
            for i in 0..<10 {
                let angle = CGFloat(i) * .pi / 5 - .pi / 2
                let radius: CGFloat = i % 2 == 0 ? 30 : 13
                let point = CGPoint(x: 64 + cos(angle) * radius, y: 64 + sin(angle) * radius)
                if i == 0 { star.move(to: point) } else { star.addLine(to: point) }
            }
            star.closeSubpath()
            c.addPath(star); c.fillPath()
            // Shine
            UIColor.white.withAlphaComponent(0.65).setFill()
            c.fillEllipse(in: CGRect(x: 30, y: 24, width: 30, height: 16))
        }
        let texture = SKTexture(image: image)
        cachedCoin = texture
        return texture
    }

    private static func gradientTexture(top: UIColor, bottom: UIColor, size: CGSize) -> SKTexture {
        let image = UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [top.cgColor, bottom.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: colors, locations: [0, 1]) {
                ctx.cgContext.drawLinearGradient(gradient,
                                                 start: .zero,
                                                 end: CGPoint(x: 0, y: size.height),
                                                 options: [])
            }
        }
        return SKTexture(image: image)
    }

    private static func dotTexture(radius: CGFloat, color: UIColor) -> SKTexture {
        let size = CGSize(width: radius * 2, height: radius * 2)
        let image = UIGraphicsImageRenderer(size: size).image { ctx in
            color.setFill()
            ctx.cgContext.fillEllipse(in: CGRect(origin: .zero, size: size))
        }
        return SKTexture(image: image)
    }
}

/// Tiny deterministic RNG for mountain ridges.
private struct SeededRNG {
    private var state: UInt64
    init(seed: UInt64) { state = seed &* 2_654_435_761 + 1 }
    mutating func next(in range: ClosedRange<Double>) -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        let unit = Double((state >> 33) % 10_000) / 10_000
        return range.lowerBound + unit * (range.upperBound - range.lowerBound)
    }
}
