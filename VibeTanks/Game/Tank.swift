import SpriteKit

/// Tank entity - player or enemy
class Tank: SKSpriteNode {

    // Static rainbow texture cache - pre-rendered for performance
    // Key: "size_frameIndex" -> array of 2 textures (for track animation)
    private static var rainbowTextureCache: [String: [[SKTexture]]] = [:]
    private static let rainbowFrameCount = 30  // 30 hue steps for smooth animation

    /// Secret Gorodets bonus stage: enemy tanks are drawn as painted birds
    static var isBirdStage = false
    /// Rat's stage reached by 5 Gzhel levels in a row: the players are birds too (in their own colors)
    static var arePlayersBirds = false

    // Static explosion texture cache - pre-rendered circles for explosion effects
    private static var explosionTextureCache: [String: SKTexture] = [:]

    /// Get or create cached explosion circle texture
    private static func getExplosionTexture(color: SKColor, radius: CGFloat, key: String) -> SKTexture {
        if let cached = explosionTextureCache[key] {
            return cached
        }

        let size = radius * 2
        let renderer = UIGraphicsImageRenderer.highRes(size: CGSize(width: size, height: size))
        let image = renderer.image { context in
            let ctx = context.cgContext
            ctx.setFillColor(color.cgColor)
            ctx.fillEllipse(in: CGRect(x: 0, y: 0, width: size, height: size))
        }
        let texture = SKTexture(image: image)
        explosionTextureCache[key] = texture
        return texture
    }

    /// Get or create cached rainbow textures for a given tank size
    private static func getRainbowTextures(size: CGFloat) -> [[SKTexture]] {
        let key = "\(Int(size))\(isBirdStage ? "_bird" : "")"
        if let cached = rainbowTextureCache[key] {
            return cached
        }

        // Pre-render all rainbow frames (each frame has 2 track animation variants)
        var frames: [[SKTexture]] = []
        let scale = size / GameConstants.tankSize

        for i in 0..<rainbowFrameCount {
            let hue = CGFloat(i) / CGFloat(rainbowFrameCount)
            let mainColor = SKColor(hue: hue, saturation: 1.0, brightness: 1.0, alpha: 1.0)
            let darkColor = SKColor(hue: hue, saturation: 1.0, brightness: 0.6, alpha: 1.0)

            var trackFrames: [SKTexture] = []
            for t in 0..<2 {
                let offset = CGFloat(t) * 2.5 * scale
                let texture = renderTankTexture(
                    size: size,
                    mainColor: mainColor,
                    darkColor: darkColor,
                    isPlayer: false,
                    enemyType: .power,
                    trackOffset: offset
                )
                trackFrames.append(texture)
            }
            frames.append(trackFrames)
        }

        rainbowTextureCache[key] = frames
        return frames
    }

    // Static alien texture cache (2 walking frames)
    private static var alienTextureCache: [Int: [SKTexture]] = [:]

    /// Small green alien with a ray gun, facing up (sprite is rotated by direction)
    private static func getAlienTextures(size: CGFloat) -> [SKTexture] {
        let key = Int(size)
        if let cached = alienTextureCache[key] {
            return cached
        }

        let k = size / 22  // Drawing is designed on a 22pt grid
        let green = UIColor(red: 0.4, green: 0.9, blue: 0.4, alpha: 1)
        let darkGreen = UIColor(red: 0.2, green: 0.6, blue: 0.2, alpha: 1)

        var frames: [SKTexture] = []
        for frame in 0..<2 {
            let step: CGFloat = frame == 0 ? 1 : -1  // Legs/arms swing
            let renderer = UIGraphicsImageRenderer.highRes(size: CGSize(width: size, height: size))
            let image = renderer.image { context in
                let ctx = context.cgContext
                // Flip so y goes up, like SpriteKit
                ctx.translateBy(x: 0, y: size)
                ctx.scaleBy(x: 1, y: -1)
                ctx.scaleBy(x: k, y: k)
                ctx.setLineCap(.round)

                // Legs
                ctx.setStrokeColor(darkGreen.cgColor)
                ctx.setLineWidth(2)
                ctx.move(to: CGPoint(x: 9, y: 4)); ctx.addLine(to: CGPoint(x: 8 - step, y: 1))
                ctx.move(to: CGPoint(x: 13, y: 4)); ctx.addLine(to: CGPoint(x: 14 - step, y: 1))
                ctx.strokePath()

                // Arms (right arm holds the ray gun)
                ctx.setStrokeColor(green.cgColor)
                ctx.move(to: CGPoint(x: 8, y: 8)); ctx.addLine(to: CGPoint(x: 4, y: 9 + step))
                ctx.move(to: CGPoint(x: 14, y: 8)); ctx.addLine(to: CGPoint(x: 16, y: 10))
                ctx.strokePath()

                // Ray gun pointing forward (up)
                ctx.setFillColor(UIColor.gray.cgColor)
                ctx.fill(CGRect(x: 15.5, y: 9, width: 2, height: 7))
                ctx.setFillColor(UIColor.cyan.cgColor)
                ctx.fill(CGRect(x: 15.5, y: 15.5, width: 2, height: 1.5))

                // Body
                ctx.setFillColor(green.cgColor)
                ctx.fillEllipse(in: CGRect(x: 7.5, y: 3, width: 7, height: 8))
                ctx.setStrokeColor(darkGreen.cgColor)
                ctx.setLineWidth(0.8)
                ctx.strokeEllipse(in: CGRect(x: 7.5, y: 3, width: 7, height: 8))

                // Antennae with yellow tips
                ctx.setStrokeColor(green.cgColor)
                ctx.setLineWidth(1.2)
                ctx.move(to: CGPoint(x: 9, y: 18)); ctx.addLine(to: CGPoint(x: 7, y: 20.5))
                ctx.move(to: CGPoint(x: 13, y: 18)); ctx.addLine(to: CGPoint(x: 15, y: 20.5))
                ctx.strokePath()
                ctx.setFillColor(UIColor.yellow.cgColor)
                ctx.fillEllipse(in: CGRect(x: 5.8, y: 19.8, width: 2.4, height: 2.2))
                ctx.fillEllipse(in: CGRect(x: 13.8, y: 19.8, width: 2.4, height: 2.2))

                // Big head
                ctx.setFillColor(green.cgColor)
                ctx.fillEllipse(in: CGRect(x: 4.5, y: 10, width: 13, height: 9))
                ctx.setStrokeColor(darkGreen.cgColor)
                ctx.setLineWidth(0.8)
                ctx.strokeEllipse(in: CGRect(x: 4.5, y: 10, width: 13, height: 9))

                // Big black eyes with shine
                ctx.setFillColor(UIColor.black.cgColor)
                ctx.fillEllipse(in: CGRect(x: 6.5, y: 12.5, width: 3.5, height: 4.5))
                ctx.fillEllipse(in: CGRect(x: 12, y: 12.5, width: 3.5, height: 4.5))
                ctx.setFillColor(UIColor.white.cgColor)
                ctx.fillEllipse(in: CGRect(x: 7.3, y: 15, width: 1.2, height: 1.2))
                ctx.fillEllipse(in: CGRect(x: 12.8, y: 15, width: 1.2, height: 1.2))
            }
            frames.append(SKTexture(image: image))
        }

        alienTextureCache[key] = frames
        return frames
    }

    enum EnemyType: Int, CaseIterable {
        case regular = 0
        case fast = 1
        case armored = 2
        case power = 3
        case heavy = 4
        case boss = 5
        case alien = 6  // Small alien (alien mode only): swims, drops the laser power-up
        case gzhel = 7  // "Friend" (Gzhel mode ally): hunts enemies, harmless to player, survives 3 enemy hits
    }

    // Properties
    var isPlayer: Bool
    var playerNumber: Int
    var enemyType: EnemyType
    /// Type used for scoring. Unlike `enemyType`, it does not change when a
    /// damaged heavy/armored tank visually downgrades.
    private(set) var scoreType: EnemyType
    var direction: Direction = .up

    // Stats
    var health: Int = 1
    var maxHealth: Int = 1
    var lives: Int = 3
    var moveSpeed: CGFloat

    // Combat
    var bulletPower: Int = 1 {
        didSet {
            // The player's GUN makes the tank fat: redraw when it is gained or lost
            if isPlayer && (oldValue >= 2) != (bulletPower >= 2) { drawTank() }
        }
    }
    /// Player with the GUN power-up: drawn fat, and the gun works as an extra life
    var isFat: Bool { isPlayer && bulletPower >= 2 }
    /// How much wider a fat (GUN) player tank is drawn
    private static let fatWidthScale: CGFloat = 1.2
    /// Shots still on the field. A machinegun burst (several bullets fired together)
    /// counts as one shot, so it doesn't use up the bullet limit by itself.
    var activeBullets: Int = 0
    var maxBullets: Int = GameConstants.maxBulletsPerTank
    var shootCooldown: Int = 0

    // Power-ups
    var hasShield: Bool = false
    var shieldTimer: Int = 0
    /// Last 1.5 seconds of a shield: 3 flashes warn that it is about to end
    private static let shieldWarningFrames = 90
    var speedMultiplier: CGFloat = 1.0
    /// Cheat screen multipliers (1 = normal): movement speed and shooting speed
    var cheatSpeed: CGFloat = 1.0
    var cheatFireRate: CGFloat = 1.0
    /// Start speed from soccer balls: kept through deaths and levels until a new game
    var baseSpeedMultiplier: CGFloat = 1.0
    var starCount: Int = 0           // Faster shooting (stackable)
    /// Bosses killed this game: each one gives faster shooting, every 3rd one also
    /// one more bullet per shot, for good (kept through deaths and levels)
    var bossFireBoost: Int = 0
    var bossExtraBullets: Int { bossFireBoost / GameConstants.bossesPerExtraBullet }
    /// MAGIC power-up: safe from the enemies' bomb and freeze until the player dies or the
    /// round ends (lost on death; every level makes new tanks and doesn't carry it over)
    var hasMagic: Bool = false
    /// Player deaths on this level that cost the soccer ball (a new tank is made every level).
    /// Deaths from an enemy's bomb are taken back off by the scene.
    var deathsThisLevel = 0
    var canSwim: Bool = false         // SHIP power-up
    var canDestroyTrees: Bool = false // SAW power-up
    var machinegunCount: Int = 0      // Extra bullets (stackable)
    /// LASER power-up: number of rounds it still lasts, counting the current one (0 = no laser)
    var laserRounds: Int = 0
    var hasLaser: Bool { laserRounds > 0 }

    /// Can drive on water: SHIP power-up, or innate for the alien and the boss.
    /// Unlike SHIP, innate swimming gives no extra protection.
    var canMoveOnWater: Bool { canSwim || (!isPlayer && (enemyType == .alien || enemyType == .boss)) }

    /// Boss tank: a new random color every time one appears
    private var bossColor: SKColor?

    private static func randomBossColor() -> SKColor {
        SKColor(hue: CGFloat.random(in: 0...1), saturation: CGFloat.random(in: 0.75...1),
                brightness: CGFloat.random(in: 0.75...1), alpha: 1)
    }

    /// The alien always shoots laser light (through walls, but it can't hurt the base)
    var firesAlienLaser: Bool { !isPlayer && enemyType == .alien }

    /// The alien and the boss ignore the FREEZE power-up and keep moving and shooting
    var isFreezeImmune: Bool { !isPlayer && (enemyType == .alien || enemyType == .boss) }

    // Respawn
    var respawnTimer: Int = 0
    var pendingRespawnPosition: CGPoint?

    // Track animation
    private var trackFrame: Int = 0
    private var cachedTextures: [SKTexture] = []

    // Rainbow animation (for POWER tanks)
    private var rainbowFrameIndex: Int = 0
    private var rainbowTextures: [[SKTexture]]?

    // Ice sliding
    private var isOnIce: Bool = false
    private var slideDirection: Direction?
    private var slideDistance: CGFloat = 0
    private let iceSlideDistance: CGFloat = 32  // One tile
    private let iceSpeedBoost: CGFloat = 1.3    // 30% faster on ice

    // AI (for enemies)
    var ai: TankAI?

    init(position: CGPoint, direction: Direction, isPlayer: Bool, playerNumber: Int, enemyType: EnemyType = .regular) {
        self.isPlayer = isPlayer
        self.playerNumber = playerNumber
        self.enemyType = enemyType
        self.scoreType = enemyType

        // Set speed based on type
        if isPlayer {
            self.moveSpeed = GameConstants.tankSpeed
        } else {
            switch enemyType {
            case .fast:
                self.moveSpeed = GameConstants.enemyTankSpeed * 1.5
            case .boss:
                self.moveSpeed = GameConstants.enemyTankSpeed * 1.5  // As fast as the FAST tank
            case .alien:
                self.moveSpeed = GameConstants.enemyTankSpeed * 1.2
            case .gzhel:
                self.moveSpeed = GameConstants.enemyTankSpeed * 1.3
            default:
                self.moveSpeed = GameConstants.enemyTankSpeed
            }
        }

        // Set health based on type
        switch enemyType {
        case .armored:
            self.health = 2
            self.maxHealth = 2
        case .power:
            self.health = 2
            self.maxHealth = 2
            // POWER tanks don't have bulletPower 2 - only player gets that from GUN power-up
        case .heavy:
            self.health = 3
            self.maxHealth = 3
            self.bulletPower = 2
        case .boss:
            self.health = GameConstants.bossBaseHealth
            self.maxHealth = GameConstants.bossBaseHealth
            self.bulletPower = 2  // Breaks steel
        case .gzhel:
            self.health = GameConstants.friendHits
            self.maxHealth = GameConstants.friendHits
        default:
            self.health = 1
            self.maxHealth = 1
        }

        // Create tank texture
        let size: CGFloat
        switch enemyType {
        case .boss: size = GameConstants.bossTankSize
        case .alien: size = GameConstants.alienSize
        default: size = GameConstants.tankSize
        }
        let color = isPlayer ? SKColor.yellow : SKColor.gray

        super.init(texture: nil, color: color, size: CGSize(width: size, height: size))

        self.position = position
        self.direction = direction
        self.zRotation = direction.rotation
        self.zPosition = 10

        if !isPlayer && enemyType == .boss {
            bossColor = Tank.randomBossColor()
        }

        // No physics body: all collisions are resolved manually against the tile map.

        // Initialize AI for enemy tanks
        if !isPlayer {
            ai = TankAI(tank: self)
        }

        drawTank()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Drawing

    func drawTank() {
        // Remove old children
        removeAllChildren()
        cachedTextures.removeAll()

        let tankSize = self.size.width

        // Get colors based on type
        let (mainColor, darkColor) = getTankColors()

        // Alien: its own sprite (2 walking frames), no tank body
        if !isPlayer && enemyType == .alien {
            cachedTextures = Tank.getAlienTextures(size: tankSize)
            let alienSprite = SKSpriteNode(texture: cachedTextures[0])
            alienSprite.size = CGSize(width: tankSize, height: tankSize)
            alienSprite.name = "tankBody"
            addChild(alienSprite)
            if canSwim {
                addShipIndicator(tankSize: tankSize)
            }
            return
        }

        // Pre-render 2 frames for track animation (alternating)
        let scale = tankSize / GameConstants.tankSize
        for i in 0..<2 {
            let offset = CGFloat(i) * 2.5 * scale
            let texture = Tank.renderTankTexture(
                size: tankSize,
                mainColor: mainColor,
                darkColor: darkColor,
                isPlayer: isPlayer,
                enemyType: enemyType,
                trackOffset: offset,
                fat: isFat
            )
            cachedTextures.append(texture)
        }

        // Use single sprite with first frame
        let tankSprite = SKSpriteNode(texture: cachedTextures[0])
        // Fat (GUN) tank: wider across, same length; the hitbox doesn't change
        tankSprite.size = CGSize(width: tankSize * (isFat ? Tank.fatWidthScale : 1), height: tankSize)
        tankSprite.name = "tankBody"
        addChild(tankSprite)

        // === Shield indicator ===
        if hasShield {
            addShieldEffect(tankSize: tankSize)
        }

        // === MAGIC indicator: violet sparkles circling the tank ===
        if hasMagic {
            addMagicEffect(tankSize: tankSize)
        }

        // === SHIP indicator (can swim) ===
        if canSwim {
            addShipIndicator(tankSize: tankSize)
        }

        // === Start rainbow animation for POWER tanks ===
        if !isPlayer && enemyType == .power {
            startRainbowAnimation()
        }
    }

    /// Render tank to texture for better performance (no SKShapeNodes at runtime)
    private static func renderTankTexture(size: CGFloat, mainColor: SKColor, darkColor: SKColor, isPlayer: Bool, enemyType: EnemyType, trackOffset: CGFloat = 0, fat: Bool = false) -> SKTexture {
        if (isPlayer && arePlayersBirds) || (!isPlayer && isBirdStage && enemyType != .gzhel && enemyType != .alien) {
            return renderBirdTexture(size: size, mainColor: mainColor, darkColor: darkColor,
                                     enemyType: enemyType, wingsUp: trackOffset > 0)
        }
        let scale = size / GameConstants.tankSize

        let renderer = UIGraphicsImageRenderer.highRes(size: CGSize(width: size, height: size))
        let image = renderer.image { context in
            let ctx = context.cgContext
            let center = size / 2

            // Flip coordinate system to match SpriteKit (origin at bottom-left)
            ctx.translateBy(x: 0, y: size)
            ctx.scaleBy(x: 1, y: -1)

            // === TRACKS (simple blocky style) ===
            let trackWidth: CGFloat = 6 * scale

            // Track background
            ctx.setFillColor(darkColor.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: trackWidth, height: size))
            ctx.fill(CGRect(x: size - trackWidth, y: 0, width: trackWidth, height: size))

            // Track treads (animated)
            let treadColor = UIColor(red: 0.2, green: 0.2, blue: 0.2, alpha: 1.0)
            ctx.setFillColor(treadColor.cgColor)
            let treadSpacing: CGFloat = 4 * scale
            let treadHeight: CGFloat = 2 * scale
            let numTreads = Int(size / treadSpacing) + 2

            for i in 0..<numTreads {
                let baseY = CGFloat(i) * treadSpacing + trackOffset
                let y = baseY.truncatingRemainder(dividingBy: size + treadSpacing) - treadSpacing
                if y >= 0 && y <= size {
                    ctx.fill(CGRect(x: 1 * scale, y: y, width: trackWidth - 2 * scale, height: treadHeight))
                    ctx.fill(CGRect(x: size - trackWidth + 1 * scale, y: y, width: trackWidth - 2 * scale, height: treadHeight))
                }
            }

            // === HULL (main body - simple rectangle) ===
            let hullLeft = trackWidth
            let hullRight = size - trackWidth
            let hullWidth = hullRight - hullLeft
            let hullBottom: CGFloat = 2 * scale
            let hullTop = size - 2 * scale

            // Hull body
            ctx.setFillColor(mainColor.cgColor)
            ctx.fill(CGRect(x: hullLeft, y: hullBottom, width: hullWidth, height: hullTop - hullBottom))

            // Hull outline
            ctx.setStrokeColor(darkColor.cgColor)
            ctx.setLineWidth(1 * scale)
            ctx.stroke(CGRect(x: hullLeft, y: hullBottom, width: hullWidth, height: hullTop - hullBottom))

            // === TURRET (simple circle) ===
            let turretRadius: CGFloat = (fat ? 7.5 : 6) * scale
            let turretCenterY = center - 1 * scale

            ctx.setFillColor(mainColor.cgColor)
            ctx.fillEllipse(in: CGRect(
                x: center - turretRadius,
                y: turretCenterY - turretRadius,
                width: turretRadius * 2,
                height: turretRadius * 2
            ))

            // Turret outline
            ctx.setStrokeColor(darkColor.cgColor)
            ctx.setLineWidth(1.5 * scale)
            ctx.strokeEllipse(in: CGRect(
                x: center - turretRadius,
                y: turretCenterY - turretRadius,
                width: turretRadius * 2,
                height: turretRadius * 2
            ))

            // === GUN BARREL ===
            let barrelWidth: CGFloat = (fat ? 5 : 4) * scale
            let barrelLength: CGFloat = size / 2 + 2 * scale
            let barrelStartY = turretCenterY + turretRadius - 2 * scale

            // Barrel
            ctx.setFillColor(darkColor.cgColor)
            ctx.fill(CGRect(
                x: center - barrelWidth / 2,
                y: barrelStartY,
                width: barrelWidth,
                height: barrelLength
            ))

            // Barrel highlight
            ctx.setFillColor(mainColor.darker(by: 0.1).cgColor)
            ctx.fill(CGRect(
                x: center - barrelWidth / 2 + 1 * scale,
                y: barrelStartY,
                width: barrelWidth - 2 * scale,
                height: barrelLength - 2 * scale
            ))

            // === ENEMY TYPE MARKINGS ===
            if !isPlayer {
                switch enemyType {
                case .fast:
                    // White stripe
                    ctx.setFillColor(UIColor.white.withAlphaComponent(0.5).cgColor)
                    ctx.fill(CGRect(x: center - 1 * scale, y: hullBottom + 3 * scale, width: 2 * scale, height: 6 * scale))
                case .armored:
                    // Side plates
                    ctx.setFillColor(UIColor.gray.cgColor)
                    ctx.fill(CGRect(x: hullLeft + 1 * scale, y: center - 3 * scale, width: 2 * scale, height: 6 * scale))
                    ctx.fill(CGRect(x: hullRight - 3 * scale, y: center - 3 * scale, width: 2 * scale, height: 6 * scale))
                case .heavy:
                    // Cross mark
                    ctx.setFillColor(UIColor.white.withAlphaComponent(0.4).cgColor)
                    ctx.fill(CGRect(x: center - 4 * scale, y: turretCenterY - 0.5 * scale, width: 8 * scale, height: 1 * scale))
                    ctx.fill(CGRect(x: center - 0.5 * scale, y: turretCenterY - 4 * scale, width: 1 * scale, height: 8 * scale))
                case .boss:
                    // Skull over the turret (top of the skull faces the barrel)
                    let bone = UIColor(white: 0.96, alpha: 1)
                    let hole = UIColor(white: 0.05, alpha: 1)
                    let cy = turretCenterY - 0.5 * scale
                    ctx.setFillColor(bone.cgColor)
                    // Cranium
                    ctx.fillEllipse(in: CGRect(x: center - 5.5 * scale, y: cy - 2.5 * scale, width: 11 * scale, height: 10 * scale))
                    // Jaw
                    ctx.fill(CGRect(x: center - 3.5 * scale, y: cy - 5 * scale, width: 7 * scale, height: 4 * scale))
                    // Eye sockets
                    ctx.setFillColor(hole.cgColor)
                    ctx.fillEllipse(in: CGRect(x: center - 4.2 * scale, y: cy + 0.3 * scale, width: 3.4 * scale, height: 3.6 * scale))
                    ctx.fillEllipse(in: CGRect(x: center + 0.8 * scale, y: cy + 0.3 * scale, width: 3.4 * scale, height: 3.6 * scale))
                    // Nose
                    ctx.move(to: CGPoint(x: center, y: cy + 0.2 * scale))
                    ctx.addLine(to: CGPoint(x: center - 1 * scale, y: cy - 1.6 * scale))
                    ctx.addLine(to: CGPoint(x: center + 1 * scale, y: cy - 1.6 * scale))
                    ctx.closePath()
                    ctx.fillPath()
                    // Teeth gaps
                    ctx.setLineWidth(0.6 * scale)
                    ctx.setStrokeColor(hole.cgColor)
                    for dx in [-1.75, 0.0, 1.75] {
                        ctx.move(to: CGPoint(x: center + CGFloat(dx) * scale, y: cy - 5 * scale))
                        ctx.addLine(to: CGPoint(x: center + CGFloat(dx) * scale, y: cy - 2.6 * scale))
                    }
                    ctx.strokePath()
                case .gzhel:
                    // Cobalt-blue Gzhel ornament on white porcelain
                    let cobalt = UIColor(red: 0.0, green: 0.28, blue: 0.67, alpha: 1.0)
                    let lightBlue = UIColor(red: 0.4, green: 0.6, blue: 0.9, alpha: 1.0)
                    // Five-petal flower on the turret
                    ctx.setFillColor(cobalt.cgColor)
                    for i in 0..<5 {
                        let angle = CGFloat(i) * 2 * .pi / 5
                        let px = center + cos(angle) * 3 * scale
                        let py = turretCenterY + sin(angle) * 3 * scale
                        ctx.fillEllipse(in: CGRect(x: px - 1.4 * scale, y: py - 1.4 * scale, width: 2.8 * scale, height: 2.8 * scale))
                    }
                    ctx.setFillColor(lightBlue.cgColor)
                    ctx.fillEllipse(in: CGRect(x: center - 1 * scale, y: turretCenterY - 1 * scale, width: 2 * scale, height: 2 * scale))
                    // Dots in the hull corners
                    ctx.setFillColor(cobalt.cgColor)
                    for (dx, dy) in [(hullLeft + 2.5 * scale, hullBottom + 2.5 * scale), (hullRight - 2.5 * scale, hullBottom + 2.5 * scale),
                                     (hullLeft + 2.5 * scale, hullTop - 2.5 * scale), (hullRight - 2.5 * scale, hullTop - 2.5 * scale)] {
                        ctx.fillEllipse(in: CGRect(x: dx - 1.2 * scale, y: dy - 1.2 * scale, width: 2.4 * scale, height: 2.4 * scale))
                    }
                    // Curl at the back of the hull
                    ctx.setStrokeColor(lightBlue.cgColor)
                    ctx.setLineWidth(1 * scale)
                    ctx.move(to: CGPoint(x: center - 4 * scale, y: hullBottom + 3 * scale))
                    ctx.addQuadCurve(to: CGPoint(x: center + 4 * scale, y: hullBottom + 3 * scale),
                                     control: CGPoint(x: center, y: hullBottom + 7 * scale))
                    ctx.strokePath()
                default:
                    break
                }
            } else {
                // Player star
                ctx.setFillColor(UIColor.white.withAlphaComponent(0.5).cgColor)
                ctx.fillEllipse(in: CGRect(
                    x: center - 2 * scale,
                    y: hullBottom + 3 * scale,
                    width: 4 * scale,
                    height: 4 * scale
                ))
            }
        }

        return SKTexture(image: image)
    }

    /// Gorodets painted bird seen from above, beak pointing up (the sprite is rotated by direction).
    /// Two frames: wings spread and wings raised, swapped while moving like the tank tracks.
    private static func renderBirdTexture(size: CGFloat, mainColor: SKColor, darkColor: SKColor,
                                          enemyType: EnemyType, wingsUp: Bool) -> SKTexture {
        let k = size / GameConstants.tankSize
        let image = UIGraphicsImageRenderer.highRes(size: CGSize(width: size, height: size)).image { context in
            let ctx = context.cgContext
            ctx.translateBy(x: 0, y: size)
            ctx.scaleBy(x: 1, y: -1)
            ctx.scaleBy(x: k, y: k)
            ctx.setLineCap(.round)
            let c: CGFloat = 14
            let main = mainColor.cgColor, dark = darkColor.cgColor
            let white = UIColor(white: 1, alpha: 0.9).cgColor
            let gold = UIColor(red: 1.0, green: 0.78, blue: 0.2, alpha: 1).cgColor
            let green = UIColor(red: 0.15, green: 0.55, blue: 0.25, alpha: 1).cgColor

            // Tail: a fan of feathers behind the body, colors alternating
            for i in 0..<5 {
                let angle = -CGFloat.pi / 2 + CGFloat(i - 2) * 0.32
                ctx.saveGState()
                ctx.translateBy(x: c, y: 9)
                ctx.rotate(by: angle)
                let feather = CGRect(x: 0, y: -2, width: 9.5, height: 4)
                ctx.setFillColor(i % 2 == 0 ? dark : green)
                ctx.fillEllipse(in: feather)
                ctx.setStrokeColor(white)
                ctx.setLineWidth(0.6)
                ctx.move(to: CGPoint(x: 3, y: 0)); ctx.addLine(to: CGPoint(x: 8.5, y: 0))
                ctx.strokePath()
                ctx.restoreGState()
            }

            // Wings: spread out to the sides, or raised forward for the flap
            for side: CGFloat in [-1, 1] {
                ctx.saveGState()
                ctx.translateBy(x: c + side * 4, y: 14)
                ctx.rotate(by: side * (wingsUp ? 0.9 : 0.25))
                let wing = CGRect(x: side < 0 ? -11 : 0, y: -3.5, width: 11, height: 7)
                ctx.setFillColor(dark)
                ctx.fillEllipse(in: wing)
                // White "ozhivka" strokes along the feathers
                ctx.setStrokeColor(white)
                ctx.setLineWidth(0.7)
                for j in 0..<3 {
                    let x = side * (3 + CGFloat(j) * 2.6)
                    ctx.move(to: CGPoint(x: x, y: -2)); ctx.addQuadCurve(to: CGPoint(x: x + side * 1.4, y: 2), control: CGPoint(x: x + side * 1.6, y: 0))
                }
                ctx.strokePath()
                ctx.restoreGState()
            }

            // Body
            let body = CGRect(x: c - 6, y: 6, width: 12, height: 15)
            ctx.setFillColor(main)
            ctx.fillEllipse(in: body)
            ctx.setStrokeColor(dark)
            ctx.setLineWidth(1)
            ctx.strokeEllipse(in: body)
            // Breast ornament: white scallops
            ctx.setStrokeColor(white)
            ctx.setLineWidth(0.7)
            for j in 0..<3 {
                let y = 9 + CGFloat(j) * 3
                ctx.move(to: CGPoint(x: c - 3, y: y)); ctx.addQuadCurve(to: CGPoint(x: c + 3, y: y), control: CGPoint(x: c, y: y - 2.2))
            }
            ctx.strokePath()

            // Head with comb, eyes and a golden beak
            let head = CGRect(x: c - 4.5, y: 18.5, width: 9, height: 8)
            ctx.setFillColor(main)
            ctx.fillEllipse(in: head)
            ctx.setStrokeColor(dark)
            ctx.strokeEllipse(in: head)
            ctx.setFillColor(gold)
            ctx.move(to: CGPoint(x: c - 2.2, y: 25.6))
            ctx.addLine(to: CGPoint(x: c, y: 28))
            ctx.addLine(to: CGPoint(x: c + 2.2, y: 25.6))
            ctx.closePath()
            ctx.fillPath()
            for side: CGFloat in [-1, 1] {
                ctx.setFillColor(white)
                ctx.fillEllipse(in: CGRect(x: c + side * 2.2 - 1.3, y: 22.2, width: 2.6, height: 2.6))
                ctx.setFillColor(UIColor.black.cgColor)
                ctx.fillEllipse(in: CGRect(x: c + side * 2.2 - 0.7, y: 22.8, width: 1.4, height: 1.4))
            }

            if enemyType == .boss {
                // The boss bird wears a golden crown and a skull on its back
                ctx.setFillColor(gold)
                ctx.move(to: CGPoint(x: c - 4, y: 18.5))
                ctx.addLine(to: CGPoint(x: c - 4.5, y: 15.5))
                ctx.addLine(to: CGPoint(x: c - 2, y: 17))
                ctx.addLine(to: CGPoint(x: c, y: 14.8))
                ctx.addLine(to: CGPoint(x: c + 2, y: 17))
                ctx.addLine(to: CGPoint(x: c + 4.5, y: 15.5))
                ctx.addLine(to: CGPoint(x: c + 4, y: 18.5))
                ctx.closePath()
                ctx.fillPath()
                let bone = UIColor(white: 0.96, alpha: 1).cgColor
                ctx.setFillColor(bone)
                ctx.fillEllipse(in: CGRect(x: c - 3, y: 9.5, width: 6, height: 5.5))
                ctx.fill(CGRect(x: c - 1.8, y: 8.2, width: 3.6, height: 2))
                ctx.setFillColor(UIColor.black.cgColor)
                ctx.fillEllipse(in: CGRect(x: c - 2.3, y: 11.4, width: 1.8, height: 2))
                ctx.fillEllipse(in: CGRect(x: c + 0.5, y: 11.4, width: 1.8, height: 2))
            } else {
                // Red comb on top of the head
                ctx.setFillColor(UIColor(red: 0.9, green: 0.1, blue: 0.1, alpha: 1).cgColor)
                for j in 0..<3 {
                    ctx.fillEllipse(in: CGRect(x: c - 2.6 + CGFloat(j) * 1.8, y: 17.6, width: 1.8, height: 2.2))
                }
            }
        }
        return SKTexture(image: image)
    }

    private func getTankColors() -> (main: SKColor, dark: SKColor) {
        // Bonus stage birds wear Gorodets colors
        if !isPlayer && Tank.isBirdStage {
            switch enemyType {
            case .regular: return (SKColor(red: 0.88, green: 0.16, blue: 0.1, alpha: 1), SKColor(red: 0.5, green: 0.04, blue: 0.04, alpha: 1))
            case .fast: return (SKColor(red: 1.0, green: 0.68, blue: 0.1, alpha: 1), SKColor(red: 0.72, green: 0.36, blue: 0.0, alpha: 1))
            case .armored: return (SKColor(red: 0.16, green: 0.36, blue: 0.82, alpha: 1), SKColor(red: 0.05, green: 0.14, blue: 0.45, alpha: 1))
            case .heavy: return (SKColor(white: 0.16, alpha: 1), SKColor(white: 0.03, alpha: 1))
            default: break
            }
        }
        if isPlayer {
            let main = playerColor
            return (main, main.darker())
        } else {
            switch enemyType {
            case .regular:
                return (.red, SKColor(red: 0.55, green: 0, blue: 0, alpha: 1))
            case .armored:
                return (SKColor(red: 0.55, green: 0, blue: 0, alpha: 1), SKColor(red: 0.31, green: 0, blue: 0, alpha: 1))
            case .fast:
                return (SKColor(red: 1.0, green: 0.4, blue: 0.4, alpha: 1), SKColor(red: 0.78, green: 0.24, blue: 0.24, alpha: 1))
            case .power:
                // Start with red, rainbow animation will be added separately
                return (.red, SKColor(red: 0.55, green: 0, blue: 0, alpha: 1))
            case .boss:
                let main = bossColor ?? SKColor(hex: "#FF4500")
                return (main, main.darker())
            case .heavy:
                return (.darkGray, .black)
            case .alien:
                return (SKColor(red: 0.4, green: 0.9, blue: 0.4, alpha: 1), SKColor(red: 0.2, green: 0.6, blue: 0.2, alpha: 1))
            case .gzhel:
                // White porcelain with cobalt-blue tracks and outlines
                return (SKColor(red: 0.97, green: 0.97, blue: 1.0, alpha: 1), SKColor(red: 0.0, green: 0.28, blue: 0.67, alpha: 1))
            }
        }
    }

    private func startRainbowAnimation() {
        // Get pre-rendered rainbow textures (much faster than rendering every frame)
        rainbowTextures = Tank.getRainbowTextures(size: self.size.width)

        // Update interval: 4 seconds / 30 frames = ~133ms per frame
        let updateInterval: TimeInterval = 4.0 / Double(Tank.rainbowFrameCount)

        let updateColor = SKAction.run { [weak self] in
            guard let self = self,
                  let textures = self.rainbowTextures,
                  !textures.isEmpty else { return }

            // Advance to next rainbow frame
            self.rainbowFrameIndex = (self.rainbowFrameIndex + 1) % textures.count

            // Update cached textures for track animation
            self.cachedTextures = textures[self.rainbowFrameIndex]

            // Update current display
            if let tankSprite = self.childNode(withName: "tankBody") as? SKSpriteNode {
                let trackIndex = (self.trackFrame / 4) % 2
                tankSprite.texture = self.cachedTextures[trackIndex]
            }
        }

        let wait = SKAction.wait(forDuration: updateInterval)
        let sequence = SKAction.sequence([updateColor, wait])
        let repeatForever = SKAction.repeatForever(sequence)
        run(repeatForever, withKey: "rainbowAnimation")
    }



    private func addMagicEffect(tankSize: CGFloat) {
        let ring = SKNode()
        ring.name = "magic"
        ring.zPosition = 2
        let radius = tankSize * 0.62
        for i in 0..<3 {
            let angle = CGFloat(i) * 2 * .pi / 3
            let sparkle = SKLabelNode(text: "✦")
            sparkle.fontSize = 9
            sparkle.fontColor = SKColor(red: 0.8, green: 0.55, blue: 1.0, alpha: 1)
            sparkle.verticalAlignmentMode = .center
            sparkle.position = CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
            ring.addChild(sparkle)
        }
        ring.run(SKAction.repeatForever(SKAction.rotate(byAngle: .pi * 2, duration: 2.5)))
        addChild(ring)
    }

    private func addShieldEffect(tankSize: CGFloat) {
        let shieldContainer = SKNode()
        shieldContainer.name = "shield"

        // Create waving shield effect with multiple circles
        let radius = tankSize * 0.65

        // Main shield circle
        let shield1 = SKShapeNode(circleOfRadius: radius)
        shield1.strokeColor = .cyan
        shield1.lineWidth = 2
        shield1.fillColor = .clear
        shieldContainer.addChild(shield1)

        // Second circle slightly offset for wave effect
        let shield2 = SKShapeNode(circleOfRadius: radius)
        shield2.strokeColor = SKColor.cyan.withAlphaComponent(0.6)
        shield2.lineWidth = 2
        shield2.fillColor = .clear
        shieldContainer.addChild(shield2)

        // Third circle
        let shield3 = SKShapeNode(circleOfRadius: radius)
        shield3.strokeColor = SKColor.white.withAlphaComponent(0.4)
        shield3.lineWidth = 1
        shield3.fillColor = .clear
        shieldContainer.addChild(shield3)

        // Waving animation - circles pulse at different phases
        let wave1 = SKAction.sequence([
            SKAction.scale(to: 1.1, duration: 0.15),
            SKAction.scale(to: 0.95, duration: 0.15)
        ])
        shield1.run(SKAction.repeatForever(wave1))

        let wave2 = SKAction.sequence([
            SKAction.scale(to: 0.95, duration: 0.15),
            SKAction.scale(to: 1.1, duration: 0.15)
        ])
        shield2.run(SKAction.repeatForever(wave2))

        let wave3 = SKAction.sequence([
            SKAction.scale(to: 1.05, duration: 0.1),
            SKAction.scale(to: 1.0, duration: 0.1)
        ])
        shield3.run(SKAction.repeatForever(wave3))

        // Rotate the whole shield
        let rotate = SKAction.rotate(byAngle: .pi * 2, duration: 1.0)
        shieldContainer.run(SKAction.repeatForever(rotate))

        addChild(shieldContainer)
    }

    private func addShipIndicator(tankSize: CGFloat) {
        let shipContainer = SKNode()
        shipContainer.name = "shipIndicator"

        // Create triangle around tank
        let triangleSize = tankSize * 0.8
        let triangle = SKShapeNode()
        let path = CGMutablePath()

        // Triangle pointing up, surrounding the tank
        path.move(to: CGPoint(x: 0, y: triangleSize))           // Top
        path.addLine(to: CGPoint(x: -triangleSize * 0.7, y: -triangleSize * 0.5))  // Bottom left
        path.addLine(to: CGPoint(x: triangleSize * 0.7, y: -triangleSize * 0.5))   // Bottom right
        path.closeSubpath()

        triangle.path = path
        triangle.fillColor = SKColor.blue.withAlphaComponent(0.2)
        triangle.strokeColor = .cyan
        triangle.lineWidth = 2
        triangle.glowWidth = 1
        shipContainer.addChild(triangle)

        // Subtle bobbing animation
        let bob = SKAction.sequence([
            SKAction.moveBy(x: 0, y: 2, duration: 0.3),
            SKAction.moveBy(x: 0, y: -2, duration: 0.3)
        ])
        shipContainer.run(SKAction.repeatForever(bob))

        addChild(shipContainer)
    }

    /// Tank color of a human player (1 or 2), as chosen in Options
    static func colorForPlayer(_ number: Int) -> SKColor {
        return number == 2 ? GameSettings.shared.player2TankColor.color : GameSettings.shared.playerTankColor.color
    }

    private var playerColor: SKColor {
        // Player 1 uses the color from settings
        if playerNumber == 1 {
            return GameSettings.shared.playerTankColor.color
        }
        // Other players use fixed colors (player 2 never matches player 1)
        switch playerNumber {
        case 2: return GameSettings.shared.player2TankColor.color
        case 3: return SKColor(hex: "#FF6600") // Orange
        case 4: return SKColor(hex: "#FF00FF") // Magenta
        default: return .yellow
        }
    }

    private var enemyColor: SKColor {
        switch enemyType {
        case .regular: return SKColor(hex: "#FF0000") // Red
        case .fast: return SKColor(hex: "#FF6666") // Light red
        case .armored: return SKColor(hex: "#8B0000") // Dark red
        case .power: return SKColor(hex: "#FF0000") // Red (will be rainbow animated)
        case .heavy: return SKColor(hex: "#505050") // Dark gray
        case .boss: return SKColor(hex: "#FF4500") // Orange-red
        case .alien: return SKColor(hex: "#66E666") // Alien green
        case .gzhel: return SKColor(hex: "#F7F7FF") // Porcelain white
        }
    }

    // MARK: - Movement

    /// Turn the tank to face a direction without moving (for frozen state in easy mode)
    func turn(to direction: Direction) {
        self.direction = direction
        self.zRotation = direction.rotation
    }

    func move(direction: Direction, map: GameMap, allTanks: [Tank]) {
        // Check if on ice
        let wasOnIce = isOnIce
        isOnIce = map.isIceTile(at: position)

        // If we were sliding and now changing direction or on ice with new input
        if isOnIce && slideDirection != nil && slideDirection != direction {
            // Player is trying to change direction while sliding - start new slide
            slideDirection = direction
            slideDistance = 0
        }

        // First, update direction and rotation
        self.direction = direction
        self.zRotation = direction.rotation

        let velocity = direction.velocity
        // Speed boost on ice
        let iceMultiplier: CGFloat = isOnIce ? iceSpeedBoost : 1.0
        let actualMoveSpeed = moveSpeed * speedMultiplier * cheatSpeed * iceMultiplier
        let newX = position.x + velocity.dx * actualMoveSpeed
        let newY = position.y + velocity.dy * actualMoveSpeed

        let newPosition = CGPoint(x: newX, y: newY)

        var didMove = false
        var finalPosition = newPosition

        // Check collision with map
        if !map.checkTankCollision(position: newPosition, size: self.size.width, canSwim: canMoveOnWater) {
            // Check collision with other tanks
            var canMove = true
            for tank in allTanks {
                if tank !== self && tank.isAlive {
                    if checkCollision(with: tank, at: newPosition) {
                        canMove = false
                        break
                    }
                }
            }

            if canMove {
                finalPosition = newPosition
                didMove = true
            }
        }

        // If blocked, try sliding to align with tile grid (like original Battle City)
        if !didMove {
            if let slidePos = trySlideMove(direction: direction, map: map, allTanks: allTanks) {
                finalPosition = slidePos
                didMove = true
            }
        }

        if didMove {
            position = finalPosition
            animateTracks()

            // Track ice sliding
            if isOnIce {
                slideDirection = direction
                slideDistance = 0  // Reset since we're actively moving
            }
        }

        // If just stepped onto ice, start tracking slide
        if isOnIce && !wasOnIce {
            slideDirection = direction
            slideDistance = 0
        }
    }

    /// Continue sliding on ice when player stops input (slides one extra tile then stops)
    func continueIceSlide(map: GameMap, allTanks: [Tank]) -> Bool {
        // Only slide if we have a direction and haven't slid one full tile yet
        guard let dir = slideDirection, slideDistance < iceSlideDistance else {
            slideDirection = nil
            slideDistance = 0
            isOnIce = false
            return false
        }

        let velocity = dir.velocity
        let slideSpeed = moveSpeed * speedMultiplier * cheatSpeed * iceSpeedBoost
        let newX = position.x + velocity.dx * slideSpeed
        let newY = position.y + velocity.dy * slideSpeed

        let newPosition = CGPoint(x: newX, y: newY)

        // Check collision
        if !map.checkTankCollision(position: newPosition, size: self.size.width, canSwim: canMoveOnWater) {
            var canMove = true
            for tank in allTanks {
                if tank !== self && tank.isAlive {
                    if checkCollision(with: tank, at: newPosition) {
                        canMove = false
                        break
                    }
                }
            }

            if canMove {
                position = newPosition
                slideDistance += slideSpeed
                animateTracks()

                // Update ice status
                isOnIce = map.isIceTile(at: position)

                // Stop sliding after one tile
                if slideDistance >= iceSlideDistance {
                    slideDirection = nil
                    slideDistance = 0
                    return false
                }
                return true
            }
        }

        // Hit something, stop sliding
        slideDirection = nil
        slideDistance = 0
        return false
    }

    /// Check if tank is currently sliding on ice
    var isSliding: Bool {
        return slideDirection != nil && slideDistance < iceSlideDistance
    }

    private func animateTracks() {
        guard cachedTextures.count >= 2 else { return }
        // Alternate between 2 frames every 4 movement updates
        trackFrame = (trackFrame + 1) % 8
        let textureIndex = (trackFrame / 4) % 2
        if let tankSprite = childNode(withName: "tankBody") as? SKSpriteNode {
            tankSprite.texture = cachedTextures[textureIndex]
        }
    }

    /// Try to slide perpendicular to movement direction to align with a gap (like original Battle City)
    private func trySlideMove(direction: Direction, map: GameMap, allTanks: [Tank]) -> CGPoint? {
        let tileSize = GameConstants.tileSize

        // Very subtle slide amount - same as original game (max 0.5 pixels per frame)
        let slideAmount = min(moveSpeed * speedMultiplier * cheatSpeed, 0.5)

        // Calculate offset from tile CENTER (not edge)
        // Tank position is its center, gaps are at tile centers
        let tileCenterX = (floor(position.x / tileSize) + 0.5) * tileSize
        let tileCenterY = (floor(position.y / tileSize) + 0.5) * tileSize
        let offsetFromCenterX = position.x - tileCenterX  // Negative = left of center, Positive = right of center
        let offsetFromCenterY = position.y - tileCenterY  // Negative = below center, Positive = above center

        switch direction {
        case .left, .right:
            // Moving horizontally - try to slide vertically to align with tile center
            if abs(offsetFromCenterY) > 1 {
                // Slide toward tile center
                let slideDir: CGFloat = offsetFromCenterY > 0 ? -1 : 1  // If above center, slide down; if below, slide up
                let slideY = position.y + slideDir * min(slideAmount, abs(offsetFromCenterY))
                let testPos = CGPoint(x: position.x, y: slideY)

                if !map.checkTankCollision(position: testPos, size: self.size.width, canSwim: canMoveOnWater) &&
                   !checkCollisionWithTanks(at: testPos, allTanks: allTanks) {
                    return testPos
                }
            }

        case .up, .down:
            // Moving vertically - try to slide horizontally to align with tile center
            if abs(offsetFromCenterX) > 1 {
                // Slide toward tile center
                let slideDir: CGFloat = offsetFromCenterX > 0 ? -1 : 1  // If right of center, slide left; if left, slide right
                let slideX = position.x + slideDir * min(slideAmount, abs(offsetFromCenterX))
                let testPos = CGPoint(x: slideX, y: position.y)

                if !map.checkTankCollision(position: testPos, size: self.size.width, canSwim: canMoveOnWater) &&
                   !checkCollisionWithTanks(at: testPos, allTanks: allTanks) {
                    return testPos
                }
            }
        }

        return nil
    }

    private func checkCollisionWithTanks(at testPosition: CGPoint, allTanks: [Tank]) -> Bool {
        for tank in allTanks {
            if tank !== self && tank.isAlive {
                if checkCollision(with: tank, at: testPosition) {
                    return true
                }
            }
        }
        return false
    }


    private func checkCollision(with other: Tank, at newPosition: CGPoint) -> Bool {
        let mySize = self.size.width / 2
        let otherSize = other.size.width / 2
        let minDist = mySize + otherSize

        let dx = abs(newPosition.x - other.position.x)
        let dy = abs(newPosition.y - other.position.y)

        return dx < minDist && dy < minDist
    }

    // MARK: - Combat

    var canShoot: Bool {
        return activeBullets < maxBullets && shootCooldown <= 0 && isAlive
    }

    func shoot() -> [Bullet] {
        guard canShoot else { return [] }

        var bullets: [Bullet] = []

        // Number of bullets: 1 + machinegun power-ups + every 3rd defeated boss (max 4)
        let bulletCount = min(1 + machinegunCount + bossExtraBullets, 4)

        // Base cooldown reduced by star power-ups and defeated bosses (min 5 frames)
        let baseCooldown = max(5, 30 - (starCount + bossFireBoost) * GameConstants.fireBoostStep)
        shootCooldown = cheatFireRate == 1 ? baseCooldown : max(2, Int((CGFloat(baseCooldown) / cheatFireRate).rounded()))

        let bulletOffset: CGFloat = size.width / 2 + GameConstants.bulletSize / 2
        let bulletSpacing: CGFloat = GameConstants.bulletSize * 2

        let burst = Bullet.Burst(count: bulletCount)
        activeBullets += 1  // The whole burst is one shot

        for i in 0..<bulletCount {
            let spacing = CGFloat(i) * bulletSpacing
            let bulletPosition = CGPoint(
                x: position.x + direction.velocity.dx * (bulletOffset + spacing),
                y: position.y + direction.velocity.dy * (bulletOffset + spacing)
            )

            let bullet = Bullet(
                position: bulletPosition,
                direction: direction,
                owner: self,
                power: bulletPower,
                isLaser: hasLaser || firesAlienLaser,
                burst: burst
            )
            bullets.append(bullet)
        }

        return bullets
    }

    func bulletDestroyed(_ bullet: Bullet, hitObstacle: Bool = false) {
        // A burst's shot is over once its last bullet is gone
        if let burst = bullet.burst {
            burst.remaining -= 1
            guard burst.remaining <= 0 else { return }
        }
        activeBullets = max(0, activeBullets - 1)
        // Reset cooldown so tank can shoot immediately when bullet is destroyed
        // This matches original Battle City behavior
        // In easy mode, enemies don't get cooldown reset when bullet hits obstacle
        if activeBullets == 0 {
            let shouldResetCooldown = isPlayer || !hitObstacle || !GameScene.isEasyMode
            if shouldResetCooldown {
                shootCooldown = 0
            }
        }
    }

    func damage(bypassShip: Bool = false, bypassShield: Bool = false) {
        guard isAlive else { return }  // Already dead (e.g. player waiting to respawn)
        if hasShield && !bypassShield { return }

        // The player's GUN is an extra life: a hit takes the gun (the tank slims down)
        // instead of the tank (not against a bomb, which also goes through ship and shield)
        if isFat && !bypassShip {
            bulletPower = 1  // Redraws the tank normal size
            let flash = SKAction.sequence([
                SKAction.colorize(with: .orange, colorBlendFactor: 1.0, duration: 0.1),
                SKAction.colorize(withColorBlendFactor: 0, duration: 0.1)
            ])
            run(flash)
            return
        }

        // Ship acts as extra protection - first shot removes ship (unless bypassed by bomb)
        if canSwim && !bypassShip {
            canSwim = false
            // Losing the ship out on the water: the tank sinks (alien/boss swim on their own)
            if isOnWater && !canMoveOnWater {
                health = 0
                die()
                return
            }
            drawTank()  // Remove ship indicator
            // Flash to indicate ship was lost
            let flash = SKAction.sequence([
                SKAction.colorize(with: .cyan, colorBlendFactor: 1.0, duration: 0.1),
                SKAction.colorize(withColorBlendFactor: 0, duration: 0.1)
            ])
            run(flash)
            return
        }

        health -= 1
        if health <= 0 {
            die()
        } else {
            // Enemy tank type transformation when damaged
            if !isPlayer {
                if enemyType == .heavy {
                    // HEAVY → ARMORED (bulletPower becomes 1)
                    enemyType = .armored
                    bulletPower = 1
                    drawTank()
                } else if enemyType == .armored {
                    // ARMORED → REGULAR
                    enemyType = .regular
                    drawTank()
                }
            }

            // Flash red
            let flash = SKAction.sequence([
                SKAction.colorize(with: .red, colorBlendFactor: 1.0, duration: 0.1),
                SKAction.colorize(withColorBlendFactor: 0, duration: 0.1)
            ])
            run(flash)
        }
    }

    /// Instant kill ignoring ship, shield and armor (LASER hits)
    func destroyInstantly() {
        guard isAlive else { return }
        health = 1
        damage(bypassShip: true, bypassShield: true)
    }

    /// Tank's center is on a water tile
    private var isOnWater: Bool {
        (scene as? GameScene)?.gameMap?.getTile(at: position) == .water
    }

    private func die() {
        // The friend leaves with its own colorful animation (played by the scene)
        if isOnWater {
            createWhirlpool()  // Sinks instead of exploding
        } else if isPlayer || enemyType != .gzhel {
            createExplosion()
        }
        if isPlayer {
            lives -= 1
            deathsThisLevel += 1
            // Power-ups are lost right away (not only on respawn), so the sidebar shows it
            // and a player who is out of lives doesn't carry them into the next level
            resetPowerUps()
            isHidden = true
            health = 0  // Ensure health is 0
        } else {
            // Enemy death handled by game scene
            health = 0
        }
    }

    /// Drowning: the tank spins down into a whirlpool and disappears
    private func createWhirlpool() {
        guard let parent = self.parent else { return }
        let duration: TimeInterval = 1.2
        let radius = tankSize * 0.9

        let pool = SKNode()
        pool.position = position
        pool.zPosition = zPosition

        // Dark eye of the whirlpool
        let eye = SKShapeNode(circleOfRadius: radius * 0.45)
        eye.fillColor = SKColor(red: 0.0, green: 0.12, blue: 0.35, alpha: 0.85)
        eye.strokeColor = .clear
        eye.setScale(0.2)
        pool.addChild(eye)
        eye.run(SKAction.sequence([
            SKAction.scale(to: 1.0, duration: duration * 0.4),
            SKAction.wait(forDuration: duration * 0.3),
            SKAction.group([SKAction.scale(to: 0.1, duration: duration * 0.3),
                            SKAction.fadeOut(withDuration: duration * 0.3)])
        ]))

        // Spiral arms of foam
        let spiral = CGMutablePath()
        let arms = 3
        for arm in 0..<arms {
            let start = CGFloat(arm) * 2 * .pi / CGFloat(arms)
            let steps = 24
            for i in 0...steps {
                let t = CGFloat(i) / CGFloat(steps)
                let angle = start + t * 2.4 * .pi
                let r = radius * (0.12 + 0.88 * t)
                let point = CGPoint(x: cos(angle) * r, y: sin(angle) * r)
                if i == 0 { spiral.move(to: point) } else { spiral.addLine(to: point) }
            }
        }
        let swirl = SKShapeNode(path: spiral)
        swirl.strokeColor = SKColor(red: 0.75, green: 0.92, blue: 1.0, alpha: 0.9)
        swirl.lineWidth = max(1.5, tankSize * 0.07)
        swirl.lineCap = .round
        swirl.alpha = 0
        swirl.setScale(0.5)
        pool.addChild(swirl)
        swirl.run(SKAction.group([
            SKAction.rotate(byAngle: -5 * .pi, duration: duration),
            SKAction.sequence([
                SKAction.group([SKAction.fadeIn(withDuration: duration * 0.2),
                                SKAction.scale(to: 1.0, duration: duration * 0.4)]),
                SKAction.wait(forDuration: duration * 0.3),
                SKAction.group([SKAction.scale(to: 0.2, duration: duration * 0.3),
                                SKAction.fadeOut(withDuration: duration * 0.3)])
            ])
        ]))

        // The tank itself spins and shrinks as it goes under
        if let texture = cachedTextures.first {
            let hull = SKSpriteNode(texture: texture)
            hull.size = CGSize(width: tankSize, height: tankSize)
            hull.zRotation = zRotation
            pool.addChild(hull)
            hull.run(SKAction.group([
                SKAction.rotate(byAngle: -3 * .pi, duration: duration * 0.85),
                SKAction.scale(to: 0.05, duration: duration * 0.85),
                SKAction.sequence([SKAction.wait(forDuration: duration * 0.35),
                                   SKAction.fadeOut(withDuration: duration * 0.5)])
            ]))
        }

        // Bubbles rising from the spot
        for i in 0..<6 {
            let bubble = SKShapeNode(circleOfRadius: CGFloat.random(in: 1.5...3))
            bubble.strokeColor = SKColor(white: 1, alpha: 0.85)
            bubble.fillColor = SKColor(white: 1, alpha: 0.25)
            bubble.lineWidth = 1
            bubble.position = CGPoint(x: CGFloat.random(in: -radius * 0.4...radius * 0.4),
                                      y: CGFloat.random(in: -radius * 0.4...radius * 0.4))
            bubble.alpha = 0
            pool.addChild(bubble)
            bubble.run(SKAction.sequence([
                SKAction.wait(forDuration: duration * 0.5 + Double(i) * 0.08),
                SKAction.fadeIn(withDuration: 0.05),
                SKAction.group([SKAction.moveBy(x: 0, y: CGFloat.random(in: 8...16), duration: 0.4),
                                SKAction.fadeOut(withDuration: 0.4)])
            ]))
        }

        parent.addChild(pool)
        pool.run(SKAction.sequence([
            SKAction.wait(forDuration: duration + 0.5),
            SKAction.removeFromParent()
        ]))
    }

    private func createExplosion() {
        guard let parent = self.parent else { return }

        let explosion = SKNode()
        explosion.position = self.position
        explosion.zPosition = 100

        // Texture keys for circles
        let circleKeys = ["explosion_red", "explosion_orange", "explosion_yellow"]

        // Create expanding circles for explosion effect (using cached textures)
        for i in 0..<3 {
            let texture = Tank.getExplosionTexture(
                color: [SKColor.red, SKColor.orange, SKColor.yellow][i],
                radius: 5,
                key: circleKeys[i]
            )
            let circle = SKSpriteNode(texture: texture)
            circle.size = CGSize(width: 10, height: 10)
            explosion.addChild(circle)

            let delay = Double(i) * 0.05
            let expand = SKAction.scale(to: 3.0 - CGFloat(i) * 0.5, duration: 0.3)
            let fade = SKAction.fadeOut(withDuration: 0.3)
            let group = SKAction.group([expand, fade])
            let sequence = SKAction.sequence([SKAction.wait(forDuration: delay), group])
            circle.run(sequence)
        }

        // Particle texture keys
        let particleKeys = ["particle_red", "particle_orange", "particle_yellow"]
        let particleColors: [SKColor] = [.red, .orange, .yellow]

        // Add particles (using cached textures)
        for _ in 0..<8 {
            let colorIndex = Int.random(in: 0..<3)
            let texture = Tank.getExplosionTexture(
                color: particleColors[colorIndex],
                radius: 3,
                key: particleKeys[colorIndex]
            )
            let particle = SKSpriteNode(texture: texture)
            particle.size = CGSize(width: 6, height: 6)
            explosion.addChild(particle)

            let angle = CGFloat.random(in: 0...(.pi * 2))
            let distance: CGFloat = CGFloat.random(in: 20...40)
            let dx = cos(angle) * distance
            let dy = sin(angle) * distance

            let move = SKAction.moveBy(x: dx, y: dy, duration: 0.4)
            let fade = SKAction.fadeOut(withDuration: 0.4)
            let group = SKAction.group([move, fade])
            particle.run(group)
        }

        parent.addChild(explosion)

        // Remove explosion after animation
        explosion.run(SKAction.sequence([
            SKAction.wait(forDuration: 0.5),
            SKAction.removeFromParent()
        ]))
    }

    var isAlive: Bool {
        return health > 0
    }

    var tankSize: CGFloat {
        return size.width
    }

    var isWaitingToRespawn: Bool {
        return respawnTimer > 0
    }

    func respawn(at position: CGPoint) {
        pendingRespawnPosition = position
        respawnTimer = GameConstants.respawnDelay
        // Player stays hidden until respawn completes
    }

    func updateRespawnTimer() {
        guard respawnTimer > 0 else { return }

        respawnTimer -= 1
        if respawnTimer == 0 {
            completeRespawn()
        }
    }

    private func completeRespawn() {
        // Set position (use pending or default spawn point)
        let spawnPos = pendingRespawnPosition ?? GameConstants.playerSpawnPosition
        position = spawnPos

        // Restore health and visibility
        health = maxHealth
        isHidden = false
        alpha = 1.0

        // Reset all power-ups on respawn
        resetPowerUps()

        // Give temporary shield after respawn
        hasShield = true
        shieldTimer = GameConstants.temporaryShieldDuration // 3 seconds of shield
        drawTank()

        // Clear pending position
        pendingRespawnPosition = nil
    }

    /// Reset all power-ups (called when player dies)
    func resetPowerUps() {
        starCount = 0
        bulletPower = 1
        speedMultiplier = baseSpeedMultiplier
        canSwim = false
        canDestroyTrees = false
        machinegunCount = 0
        laserRounds = 0
        hasMagic = false
        moveSpeed = isPlayer ? GameConstants.tankSpeed : GameConstants.enemyTankSpeed
    }

    /// Soccer ball: raises the start speed (and the current speed) by one step
    func addBallSpeedBoost() {
        let step = GameConstants.ballSpeedBoost
        let newBase = min(baseSpeedMultiplier + step, GameConstants.ballMaxBaseSpeed)
        let gained = newBase - baseSpeedMultiplier
        baseSpeedMultiplier = newBase
        speedMultiplier = min(speedMultiplier + gained, 2.5)
    }

    func addLives(_ count: Int) {
        lives += count
    }

    func activateShield(duration: Int) {
        hasShield = true
        shieldTimer = duration
        // Redraw to show shield effect
        drawTank()
    }

    func activateShip() {
        canSwim = true
        // Redraw to show ship indicator
        drawTank()
    }

    func convertToType(_ newType: EnemyType) {
        guard !isPlayer, enemyType != .alien, enemyType != .gzhel, enemyType != .boss else { return }  // Special tanks keep their type

        // Stop any existing rainbow animation
        removeAction(forKey: "rainbowAnimation")

        self.enemyType = newType
        self.scoreType = newType

        // Update stats based on new type
        switch newType {
        case .fast:
            self.moveSpeed = GameConstants.enemyTankSpeed * 1.5
            self.health = 1
            self.maxHealth = 1
            self.bulletPower = 1
        case .armored:
            self.moveSpeed = GameConstants.enemyTankSpeed
            self.health = 2
            self.maxHealth = 2
            self.bulletPower = 1
        case .power:
            self.moveSpeed = GameConstants.enemyTankSpeed
            self.health = 2
            self.maxHealth = 2
            self.bulletPower = 1  // Enemies can't destroy steel
        case .heavy:
            self.moveSpeed = GameConstants.enemyTankSpeed * 0.8
            self.health = 3
            self.maxHealth = 3
            self.bulletPower = 2
        default:
            self.moveSpeed = GameConstants.enemyTankSpeed
            self.health = 1
            self.maxHealth = 1
            self.bulletPower = 1
        }

        // Redraw tank with new appearance (this will start rainbow animation for POWER)
        drawTank()
    }

    // MARK: - Update

    func update(map: GameMap, allTanks: [Tank]) {
        // Update cooldowns
        if shootCooldown > 0 {
            shootCooldown -= 1
        }

        // Update shield
        if hasShield {
            shieldTimer -= 1
            if shieldTimer <= 0 {
                hasShield = false
                childNode(withName: "shield")?.removeFromParent()
            } else if shieldTimer <= Tank.shieldWarningFrames {
                // About to run out: the shield flashes 3 times (off/on every half second)
                childNode(withName: "shield")?.isHidden = (shieldTimer % 30) >= 15
            }
        }

        // Update respawn
        updateRespawnTimer()
    }
}

// MARK: - Color Extensions

extension SKColor {
    convenience init(hex: String) {
        var hexSanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        hexSanitized = hexSanitized.replacingOccurrences(of: "#", with: "")

        var rgb: UInt64 = 0
        Scanner(string: hexSanitized).scanHexInt64(&rgb)

        let r = CGFloat((rgb & 0xFF0000) >> 16) / 255.0
        let g = CGFloat((rgb & 0x00FF00) >> 8) / 255.0
        let b = CGFloat(rgb & 0x0000FF) / 255.0

        self.init(red: r, green: g, blue: b, alpha: 1.0)
    }

    func darker(by percentage: CGFloat = 0.3) -> SKColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return SKColor(red: max(r - percentage, 0),
                       green: max(g - percentage, 0),
                       blue: max(b - percentage, 0),
                       alpha: a)
    }

    func lighter(by percentage: CGFloat = 0.2) -> SKColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return SKColor(red: min(r + percentage, 1),
                       green: min(g + percentage, 1),
                       blue: min(b + percentage, 1),
                       alpha: a)
    }
}
