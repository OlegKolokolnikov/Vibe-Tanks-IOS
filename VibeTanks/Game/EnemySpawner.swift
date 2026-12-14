import SpriteKit

/// Handles spawning of enemy tanks
class EnemySpawner {

    private var totalEnemies: Int
    private let maxOnScreen: Int
    private var spawnedCount: Int = 0
    private var spawnCooldown: Int
    private let spawnDelay: Int

    // Pre-planned enemy types for guaranteed distribution
    private var plannedEnemyTypes: [Tank.EnemyType] = []

    // Spawn positions (top of map)
    private let spawnPositions: [CGPoint]

    /// Every 10th level: the last planned tank is the boss
    private let hasBoss: Bool

    /// `plannedTypes`: the exact enemies to send (crazy mode); otherwise they are planned for the level
    init(totalEnemies: Int, maxOnScreen: Int, hasBoss: Bool = false,
         spawnDelay: Int = GameConstants.spawnDelay, plannedTypes: [Tank.EnemyType]? = nil) {
        self.totalEnemies = plannedTypes?.count ?? totalEnemies
        self.hasBoss = hasBoss
        self.maxOnScreen = maxOnScreen
        self.spawnDelay = spawnDelay
        self.spawnCooldown = spawnDelay

        // Initialize spawn positions
        let tileSize = GameConstants.tileSize
        let mapWidth = GameConstants.mapWidth
        let mapHeight = GameConstants.mapHeight

        spawnPositions = [
            CGPoint(x: tileSize * 2, y: CGFloat(mapHeight - 2) * tileSize),
            CGPoint(x: CGFloat(mapWidth / 2) * tileSize, y: CGFloat(mapHeight - 2) * tileSize),
            CGPoint(x: CGFloat(mapWidth - 2) * tileSize, y: CGFloat(mapHeight - 2) * tileSize)
        ]

        // Plan enemy types with guaranteed distribution
        plannedEnemyTypes = plannedTypes ?? planEnemyTypes(total: totalEnemies)
    }

    /// Crazy mode: any enemy at all, bosses and aliens included
    static func crazyEnemyTypes(count: Int) -> [Tank.EnemyType] {
        let weighted: [(Tank.EnemyType, Int)] = [(.regular, 20), (.fast, 18), (.armored, 18), (.power, 15),
                                                 (.heavy, 15), (.alien, 7), (.boss, 7)]
        let total = weighted.reduce(0) { $0 + $1.1 }
        return (0..<count).map { _ in
            var roll = Int.random(in: 0..<total)
            for (type, weight) in weighted {
                if roll < weight { return type }
                roll -= weight
            }
            return .regular
        }
    }

    /// Plan enemy types ensuring guaranteed heavy and power tank counts
    /// Alien mode: exactly 10 heavy, max 5 power (tough challenge!)
    /// Easy mode: exactly 3 heavy, at least 10 power
    /// Normal mode: exactly 5 heavy, at least 5 power
    private func planEnemyTypes(total: Int) -> [Tank.EnemyType] {
        var types: [Tank.EnemyType] = []

        // Heavy and power counts differ by mode
        var heavyCount: Int
        var powerCount: Int

        if GameScene.isAlienModeActive {
            // Alien mode - tough challenge with many heavy tanks
            heavyCount = 10
            powerCount = 5
        } else if GameScene.isEasyMode {
            // Easy mode - fewer heavy, more power-ups
            heavyCount = 3
            powerCount = 10
        } else {
            // Normal mode
            heavyCount = 5
            powerCount = 5
        }

        // HARD difficulty: 70% of the tanks are heavy (easy levels can't happen on HARD)
        let isHard = GameSettings.shared.difficulty == .hard && !GameScene.isEasyMode
        if isHard {
            heavyCount = max(heavyCount, Int((Double(total) * GameConstants.hardHeavyShare).rounded()))
            powerCount = min(powerCount, max(total - heavyCount, 0))
        }

        // Very short levels (fewer tanks than the guaranteed ones) still fit
        let heavyFit = min(heavyCount, total)
        let powerFit = min(powerCount, total - heavyFit)
        for _ in 0..<heavyFit {
            types.append(.heavy)
        }

        for _ in 0..<powerFit {
            types.append(.power)
        }

        // Fill the rest with regular, fast, armored (and possibly more power)
        let remaining = total - heavyFit - powerFit
        let otherTypes: [Tank.EnemyType] = [.regular, .fast, .armored, .power]
        for _ in 0..<remaining {
            types.append(otherTypes.randomElement() ?? .regular)
        }

        // Shuffle so they don't spawn in predictable order (but heavy tanks spawn later)
        // (In alien mode one of the heavy slots becomes the alien, chosen below.)
        // Separate heavy tanks and others, shuffle others, then place heavy at end
        var nonHeavy = types.filter { $0 != .heavy }
        let heavy = types.filter { $0 == .heavy }
        nonHeavy.shuffle()

        // Insert heavy tanks spread across the last portion (on HARD they're mixed in from the start)
        var result = nonHeavy
        if isHard {
            result = (nonHeavy + heavy).shuffled()
        } else {
            for (index, heavyTank) in heavy.enumerated() {
                // Place heavy tanks in the last third of spawns
                let insertPos = result.count - (heavy.count - index - 1)
                result.insert(heavyTank, at: max(insertPos, result.count * 2 / 3))
            }
        }

        // Alien mode: one random heavy tank is replaced by the small alien
        // (never the last one on a boss level: that slot becomes the boss below)
        let lastSlotIsBoss = hasBoss && !result.isEmpty
        if GameScene.isAlienModeActive,
           let alienIndex = result.indices.filter({ result[$0] == .heavy && !(lastSlotIsBoss && $0 == result.count - 1) }).randomElement() {
            result[alienIndex] = .alien
        }

        // Secret Gorodets bonus stage: every tank is a rainbow POWER bird (the alien stays itself)
        if Tank.isBirdStage {
            result = result.map { $0 == .alien ? .alien : .power }
        }

        // Boss level: the very last tank is the boss
        if lastSlotIsBoss {
            result[result.count - 1] = .boss
        }

        return result
    }

    func update(existingEnemies: [Tank], playerTank: Tank?, map: GameMap, otherTanks: [Tank] = []) -> Tank? {
        // Check if we can spawn more
        guard spawnedCount < totalEnemies else { return nil }
        guard existingEnemies.count < maxOnScreen else { return nil }

        spawnCooldown -= 1
        guard spawnCooldown <= 0 else { return nil }

        // Reset cooldown
        spawnCooldown = spawnDelay

        // Determine enemy type
        let type = determineEnemyType()

        // Find valid spawn position (also checks player position)
        guard let position = findValidSpawnPosition(
            type: type,
            existingEnemies: existingEnemies,
            playerTank: playerTank,
            map: map,
            otherTanks: otherTanks
        ) else {
            return nil
        }

        // Create enemy
        let enemy = Tank(
            position: position,
            direction: .down,
            isPlayer: false,
            playerNumber: 0,
            enemyType: type
        )

        spawnedCount += 1
        return enemy
    }

    private func determineEnemyType() -> Tank.EnemyType {
        // Use pre-planned type if available
        if spawnedCount < plannedEnemyTypes.count {
            return plannedEnemyTypes[spawnedCount]
        }
        // Fallback for any extra spawns
        return .regular
    }

    private func findValidSpawnPosition(
        type: Tank.EnemyType,
        existingEnemies: [Tank],
        playerTank: Tank?,
        map: GameMap,
        otherTanks: [Tank]
    ) -> CGPoint? {
        let tankSize = GameConstants.tankSize

        // Try random spawn position. Heavy tanks use the side spawns
        // and take the center one only when both sides are blocked.
        let candidates: [CGPoint]
        if type == .heavy {
            let center = spawnPositions[1]
            candidates = [spawnPositions[0], spawnPositions[2]].shuffled() + [center]
        } else {
            candidates = spawnPositions.shuffled()
        }
        for pos in candidates {
            if isPositionValid(pos, tankSize: tankSize, existingEnemies: existingEnemies + otherTanks, playerTank: playerTank, map: map) {
                return pos
            }
        }

        return nil
    }

    private func isPositionValid(
        _ position: CGPoint,
        tankSize: CGFloat,
        existingEnemies: [Tank],
        playerTank: Tank?,
        map: GameMap
    ) -> Bool {
        // Check collision with other enemy tanks.
        // Must use the same axis-aligned box test as Tank movement: a circular
        // distance check lets diagonal overlaps through, and overlapping tanks
        // can never move apart.
        for enemy in existingEnemies where enemy.isAlive {
            if EnemySpawner.boxesOverlap(position, tankSize, enemy.position, enemy.size.width) {
                return false
            }
        }

        // Check collision with player tank (prevent spawning on player)
        if let player = playerTank, player.isAlive {
            if EnemySpawner.boxesOverlap(position, tankSize, player.position, player.size.width) {
                return false
            }
        }

        // Check collision with map
        if map.checkTankCollision(position: position, size: tankSize) {
            return false
        }

        return true
    }

    /// Axis-aligned overlap test for two square tanks (matches Tank movement collision)
    static func boxesOverlap(_ p1: CGPoint, _ size1: CGFloat, _ p2: CGPoint, _ size2: CGFloat) -> Bool {
        let minDist = (size1 + size2) / 2
        return abs(p1.x - p2.x) < minDist && abs(p1.y - p2.y) < minDist
    }

    func allEnemiesDefeated(currentEnemies: [Tank]) -> Bool {
        return spawnedCount >= totalEnemies && currentEnemies.isEmpty && extraEnemiesToSpawn == 0
    }

    /// Red lightning: nobody else comes this level
    func cancelRemaining() {
        spawnedCount = max(spawnedCount, totalEnemies)
        extraEnemiesToSpawn = 0
    }

    var remainingEnemies: Int {
        return totalEnemies - spawnedCount + extraEnemiesToSpawn
    }

    // Extra enemies from tank power-up (spawned separately, don't affect boss logic)
    private var extraEnemiesToSpawn: Int = 0

    /// Queue an extra enemy to spawn (when enemy collects tank power-up)
    func addExtraEnemy() {
        extraEnemiesToSpawn += 1
    }

    /// Try to spawn an extra enemy (called from GameScene)
    func spawnExtraEnemy(existingEnemies: [Tank], playerTank: Tank?, map: GameMap, otherTanks: [Tank] = []) -> Tank? {
        guard extraEnemiesToSpawn > 0 else { return nil }
        guard existingEnemies.count < maxOnScreen else { return nil }

        // Pick a random non-boss type
        let types: [Tank.EnemyType] = [.regular, .fast, .armored, .power]
        let type = types.randomElement() ?? .regular

        // Find valid spawn position (also checks player position)
        guard let position = findValidSpawnPosition(
            type: type,
            existingEnemies: existingEnemies,
            playerTank: playerTank,
            map: map,
            otherTanks: otherTanks
        ) else {
            return nil
        }

        // Create extra enemy
        let enemy = Tank(
            position: position,
            direction: .down,
            isPlayer: false,
            playerNumber: 0,
            enemyType: type
        )

        extraEnemiesToSpawn -= 1
        return enemy
    }
}
