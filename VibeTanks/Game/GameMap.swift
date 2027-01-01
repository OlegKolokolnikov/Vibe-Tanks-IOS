import SpriteKit
import GameplayKit

/// Game map with tile-based terrain
class GameMap: SKNode {

    enum TileType: Int {
        case empty = 0
        case brick
        case steel
        case water
        case forest
        case ice
    }

    // Static texture cache for performance
    private static var textureCache: [TileType: SKTexture] = [:]

    private let mapWidth: Int
    private let mapHeight: Int
    private let tileSize: CGFloat
    private var tiles: [[TileType]]
    private var tileNodes: [[SKNode?]]

    // Seeded random source for deterministic level generation
    private var randomSource: GKMersenneTwisterRandomSource!

    var pixelSize: CGSize {
        CGSize(
            width: CGFloat(mapWidth) * tileSize,
            height: CGFloat(mapHeight) * tileSize
        )
    }

    /// Two-player game: also keep player 2's spawn area (right of the base) clear
    private var clearsPlayer2Spawn = false

    /// Seed of the whole game: shuffles the theme order from level 8 on
    private let sessionSeed: UInt64

    init(level: Int = 1, seed: UInt64 = 0, sessionSeed: UInt64 = 0, twoPlayers: Bool = false) {
        self.sessionSeed = sessionSeed
        self.clearsPlayer2Spawn = twoPlayers
        self.mapWidth = GameConstants.mapWidth
        self.mapHeight = GameConstants.mapHeight
        self.tileSize = GameConstants.tileSize
        self.tiles = Array(repeating: Array(repeating: .empty, count: mapWidth), count: mapHeight)
        self.tileNodes = Array(repeating: Array(repeating: nil, count: GameConstants.mapWidth), count: GameConstants.mapHeight)

        super.init()

        // Initialize seeded random source
        // If seed is provided (from session), use it; otherwise generate randomly
        let finalSeed = seed != 0 ? seed : UInt64.random(in: 0..<UInt64.max)
        self.randomSource = GKMersenneTwisterRandomSource(seed: finalSeed)

        // Pre-generate textures if needed
        Self.generateTexturesIfNeeded(tileSize: tileSize)

        generateLevel(levelNumber: level)
        renderMap()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Seeded Random Helpers

    // `.init(...)` / `Int(...)` keep this compiling whether the SDK imports
    // nextInt(upperBound:) with Int or UInt (newer SDKs use UInt).
    private func randomInt(in range: ClosedRange<Int>) -> Int {
        return Int(randomSource.nextInt(upperBound: .init(range.upperBound - range.lowerBound + 1))) + range.lowerBound
    }

    private func randomInt(in range: Range<Int>) -> Int {
        guard range.upperBound > range.lowerBound else { return range.lowerBound }
        return Int(randomSource.nextInt(upperBound: .init(range.upperBound - range.lowerBound))) + range.lowerBound
    }

    private func randomDouble() -> Double {
        return Double(randomSource.nextUniform())
    }

    private func randomBool() -> Bool {
        return randomSource.nextBool()
    }

    private func pick<T>(_ items: [T]) -> T? {
        return items.isEmpty ? nil : items[randomInt(in: 0..<items.count)]
    }

    // MARK: - Level Generation

    /// Every level has a theme. They come round in this order, so two levels in a row never
    /// look alike; the seed makes each visit to a theme different.
    private enum Theme: CaseIterable {
        case city, river, forest, fortress, winter, maze, islands
    }

    /// Levels 1-7 show the themes in their fixed order, easiest first. From level 8 on,
    /// every round of 7 levels uses each theme once in an order shuffled per game, and a
    /// round never starts with the theme the previous round ended on.
    private func theme(forLevel level: Int) -> Theme {
        let themes = Theme.allCases
        let count = themes.count
        guard level > count else { return themes[level - 1] }
        var order = themes
        var previousLast = themes[count - 1]
        for round in 1...((level - 1) / count) {
            let shuffler = GKMersenneTwisterRandomSource(seed: sessionSeed &+ UInt64(round) &* 7919)
            order = themes
            for i in stride(from: count - 1, to: 0, by: -1) {
                order.swapAt(i, Int(shuffler.nextInt(upperBound: .init(i + 1))))
            }
            if order[0] == previousLast { order.swapAt(0, count - 1) }
            previousLast = order[count - 1]
        }
        return order[(level - 1) % count]
    }

    /// 0 on level 1, rising to 1 by level 13: more walls, and more of them steel
    private var toughness: Double = 0

    private func generateLevel(levelNumber: Int) {
        // Empty field inside a steel border
        for row in 0..<mapHeight {
            for col in 0..<mapWidth {
                let border = row == 0 || row == mapHeight - 1 || col == 0 || col == mapWidth - 1
                tiles[row][col] = border ? .steel : .empty
            }
        }

        let level = max(1, levelNumber)
        toughness = min(1, Double(level - 1) / 12)
        switch theme(forLevel: level) {
        case .city: generateCity()
        case .river: generateRiver()
        case .forest: generateForest()
        case .fortress: generateFortress()
        case .winter: generateWinter()
        case .maze: generateMaze()
        case .islands: generateIslands()
        }

        // Not too bare: later levels have more to hide behind and shoot through
        fillUp(toEmpty: 0.66 - 0.08 * toughness)

        // The themes are mirrored left/right; a little battle damage keeps them from looking sterile
        weather()

        // Clear spawn areas (after every shape, so nothing is placed over them again)
        clearSpawnAreas()

        // Create base protection (after the shapes so nothing overwrites it)
        createBaseProtection()

        // Never lock anyone in: open a way through steel/water if a spawn is cut off
        ensureSpawnsReachable()
    }

    // MARK: - Themes

    /// City: wall blocks on a regular street grid, the classic look
    private func generateCity() {
        // 2x2 blocks with one-tile streets between them, a wider avenue down the middle
        let blockRows = [4, 7, 10, 13, 16, 19]
        let blockCols = [1, 4, 7, 10]
        let skipChance = 0.12 - 0.08 * toughness
        for row in blockRows {
            for (index, col) in blockCols.enumerated() {
                let roll = randomDouble()
                if roll < skipChance { continue }
                if roll < skipChance + 0.1 {
                    fillRect(row, col, 2, 2, .forest)
                    continue
                }
                let type = wallType()
                switch randomInt(in: 0...9) {
                case 0...3: fillRect(row, col, 2, 2, type)          // Square block
                case 4: fillRect(row - 1, col, 3, 2, type)          // Tower
                case 5: fillRect(row, col, 1, 2, type)              // Low wall
                case 6: fillRect(row, col, 2, 1, type)              // Post
                default:
                    // Long wall joining this block to the next one across the street
                    let width = index < blockCols.count - 1 ? 5 : 2
                    fillRect(row, col, 1, width, type)
                }
            }
        }
        // A frozen street or two
        for _ in 0..<randomInt(in: 0...2) {
            let row = pick([6, 9, 12, 15])!
            let start = randomInt(in: 1...6)
            fillRect(row, start, 1, randomInt(in: 4...8), .ice)
        }
    }

    /// River: a wide river across the middle with fords of ice; fortified banks
    private func generateRiver() {
        let top = 10 + randomInt(in: 0...3)
        var offset = 0
        var riverRow = Array(repeating: top, count: mapWidth)
        for col in 1...(mapWidth / 2 - 1) {
            if randomDouble() < 0.35 {
                offset = max(-1, min(1, offset + (randomBool() ? 1 : -1)))
            }
            riverRow[col] = top + offset
            put(top + offset, col, .water)
            put(top + offset + 1, col, .water)
            // Wide stretches
            if randomDouble() < 0.25 { put(top + offset + 2, col, .water) }
        }

        // Fords: 2 tiles wide, one in each outer third (mirrored), sometimes one in the middle
        var fords = [randomInt(in: 2...4), randomInt(in: 7...9)]
        if randomBool() { fords.append(11) }
        for ford in fords {
            for col in ford...(ford + 1) {
                let r = riverRow[min(col, mapWidth / 2 - 1)]
                for row in (r - 1)...(r + 3) where tiles[row][col] == .water {
                    put(row, col, .ice)
                }
            }
            // Bridgehead cover on both banks
            let r = riverRow[ford]
            let cover = wallType()
            put(r - 2, ford - 1, cover)
            put(r - 2, ford + 2, cover)
            put(r + 4, ford - 1, wallType())
            put(r + 4, ford + 2, wallType())
        }

        // North bank: scattered blocks and woods; south bank: walls guarding the base
        scatterPieces(rows: 4...(top - 3), count: 5 + Int(4 * toughness))
        scatterPieces(rows: (top + 5)...21, count: 5 + Int(4 * toughness))
        paintBlob(rows: 4...(top - 2), cols: 1...12, fill: 0.38, type: .forest)
    }

    /// Forest: big woods to hide in, with walls hidden inside them
    private func generateForest() {
        let woods = blob(rows: 3...21, cols: 1...12, fill: 0.5)
        for row in 3...21 {
            for col in 1...12 where woods[row][col] {
                put(row, col, randomDouble() < 0.1 + 0.08 * toughness ? wallType() : .forest)
            }
        }
        scatterPieces(rows: 4...20, count: 4 + Int(4 * toughness), onlyOnEmpty: true)
    }

    /// Fortress: the base sits inside a walled keep behind a moat; towers guard the field
    private func generateFortress() {
        // Keep: a double brick wall with gates in front and at the sides, steel corner towers
        let wallRow = 16
        fillRect(wallRow, 4, 2, 9, .brick)
        fillRect(wallRow, 4, 6, 2, .brick)
        fillRect(wallRow, 8, 2, 2, .empty)                     // Front gate
        fillRect(19, 4, 2, 2, .empty)                          // Side gate
        fillRect(wallRow - 1, 3, 2, 2, steelOr(.brick))        // Corner towers
        put(wallRow, 7, steelOr(.brick))                       // Gate posts
        put(wallRow, 10, steelOr(.brick))

        // Moat in front of the keep, crossed by bridges
        let moatRow = 12 + randomInt(in: 0...1)
        for col in 1...12 {
            put(moatRow, col, .water)
            put(moatRow + 1, col, .water)
        }
        for bridge in [randomInt(in: 2...4), randomInt(in: 7...10)] {
            fillRect(moatRow, bridge, 2, 2, .empty)
            put(moatRow - 1, bridge - 1, .brick)               // Bridge guard posts
            put(moatRow - 1, bridge + 2, .brick)
        }

        // Watchtowers out in the field: steel core in brick
        for _ in 0..<(3 + Int(2 * toughness)) {
            let row = randomInt(in: 4...(moatRow - 4)), col = randomInt(in: 1...10)
            fillRect(row, col, 2, 2, .brick)
            put(row + randomInt(in: 0...1), col + randomInt(in: 0...1), steelOr(.brick))
        }
        // Palisade walls between the towers
        scatterPieces(rows: 4...(moatRow - 2), count: 3 + Int(3 * toughness), onlyOnEmpty: true)
        paintBlob(rows: 3...(moatRow - 1), cols: 1...12, fill: 0.4, type: .forest, onlyOnEmpty: true)
        // Courtyard: a little cover around the player's spawn
        scatterPieces(rows: 19...21, count: 2)
    }

    /// Winter: ice fields, frozen ponds and steel posts to slide into
    private func generateWinter() {
        paintBlob(rows: 3...21, cols: 1...12, fill: 0.55, type: .ice)
        // Frozen ponds: open water with an icy rim
        for _ in 0..<randomInt(in: 1...2) {
            let row = randomInt(in: 5...16), col = randomInt(in: 2...9)
            fillRect(row - 1, col - 1, 4, 4, .ice)
            fillRect(row, col, 2, 2, .water)
        }
        // Steel posts and snow walls
        for _ in 0..<(5 + Int(5 * toughness)) {
            let row = randomInt(in: 4...20), col = randomInt(in: 1...12)
            put(row, col, randomDouble() < 0.4 + 0.3 * toughness ? .steel : .brick)
        }
        scatterPieces(rows: 4...20, count: 2 + Int(2 * toughness))
        // A few pine clusters
        for _ in 0..<randomInt(in: 2...3) {
            let row = randomInt(in: 4...19), col = randomInt(in: 1...10)
            fillRect(row, col, 2, 2, .forest)
        }
    }

    /// Maze: rooms joined by passages, carved out of brick (shoot your own shortcuts)
    private func generateMaze() {
        let cellRows = [4, 7, 10, 13, 16, 19]   // Each room is 2x2 tiles, walls are 1 tile
        let cellCols = [1, 4, 7, 10]
        for row in 3...21 {
            for col in 1...12 {
                put(row, col, randomDouble() < steelChance * 0.6 ? .steel : .brick)
            }
        }
        // Random depth-first maze over the rooms
        var visited = Array(repeating: Array(repeating: false, count: cellCols.count), count: cellRows.count)
        var stack = [(0, 0)]
        visited[0][0] = true
        func carveRoom(_ r: Int, _ c: Int) { fillRect(cellRows[r], cellCols[c], 2, 2, .empty) }
        func carveWall(_ r: Int, _ c: Int, _ dr: Int, _ dc: Int) {
            if dr != 0 {
                fillRect(cellRows[r] + (dr > 0 ? 2 : -1), cellCols[c], 1, 2, .empty)
            } else {
                fillRect(cellRows[r], cellCols[c] + (dc > 0 ? 2 : -1), 2, 1, .empty)
            }
        }
        carveRoom(0, 0)
        while let (r, c) = stack.last {
            let options = [(-1, 0), (1, 0), (0, -1), (0, 1)].filter { dr, dc in
                let nr = r + dr, nc = c + dc
                return nr >= 0 && nr < cellRows.count && nc >= 0 && nc < cellCols.count && !visited[nr][nc]
            }
            guard let (dr, dc) = pick(options) else {
                stack.removeLast()
                continue
            }
            carveWall(r, c, dr, dc)
            carveRoom(r + dr, c + dc)
            visited[r + dr][c + dc] = true
            stack.append((r + dr, c + dc))
        }
        // Knock out extra walls so there are loops, not just dead ends
        for r in cellRows.indices {
            for c in cellCols.indices {
                if r + 1 < cellRows.count && randomDouble() < 0.2 { carveWall(r, c, 1, 0) }
                if c + 1 < cellCols.count && randomDouble() < 0.2 { carveWall(r, c, 0, 1) }
            }
        }
        // Doors: to the top, to the bottom and across the middle
        for c in Set([randomInt(in: 0...3), randomInt(in: 0...3)]) { carveWall(0, c, -1, 0) }
        for c in Set([randomInt(in: 0...3), randomInt(in: 0...3)]) { carveWall(cellRows.count - 1, c, 1, 0) }
        for r in Set([randomInt(in: 0...5), randomInt(in: 0...5)]) { carveWall(r, cellCols.count - 1, 0, 1) }
        // Dark rooms (forest) and slippery rooms (ice)
        for r in cellRows.indices {
            for c in cellCols.indices {
                let roll = randomDouble()
                if roll < 0.12 {
                    fillRect(cellRows[r], cellCols[c], 2, 2, .forest)
                } else if roll < 0.2 {
                    fillRect(cellRows[r], cellCols[c], 2, 2, .ice)
                }
            }
        }
    }

    /// Islands: lakes with wooded shores; the land between them is fortified
    private func generateIslands() {
        let lakes = blob(rows: 4...20, cols: 1...12, fill: 0.52, steps: 4)
        for row in 4...20 {
            for col in 1...12 where lakes[row][col] { put(row, col, .water) }
        }
        // Wooded shores
        for row in 3...20 {
            for col in 1...12 where tiles[row][col] == .empty && randomDouble() < 0.45 {
                let nearWater = [(-1, 0), (1, 0), (0, -1), (0, 1)].contains { tiles[row + $0][col + $1] == .water }
                if nearWater { put(row, col, .forest) }
            }
        }
        scatterPieces(rows: 4...21, count: 8 + Int(5 * toughness), onlyOnEmpty: true)
    }

    // MARK: - Theme Helpers

    /// Chance that a wall is steel: low on early levels, higher later
    private var steelChance: Double { 0.08 + 0.27 * toughness }

    private func wallType() -> TileType {
        return randomDouble() < steelChance ? .steel : .brick
    }

    /// Steel on later levels, otherwise the given type
    private func steelOr(_ type: TileType) -> TileType {
        return randomDouble() < 0.3 + 0.7 * toughness ? .steel : type
    }

    /// Place a tile on the left half and its mirror image on the right
    private func put(_ row: Int, _ col: Int, _ type: TileType) {
        placeTile(row: row, col: col, type: type)
        placeTile(row: row, col: mapWidth - 1 - col, type: type)
    }

    /// Mirrored rectangle (row, col = top-left corner on the left half)
    private func fillRect(_ row: Int, _ col: Int, _ height: Int, _ width: Int, _ type: TileType) {
        for r in row..<(row + height) {
            for c in col..<(col + width) where c <= mapWidth / 2 - 1 {
                put(r, c, type)
            }
        }
    }

    /// Small wall pieces (block, wall, post, single) at random spots, mirrored
    private func scatterPieces(rows: ClosedRange<Int>, count: Int, onlyOnEmpty: Bool = false) {
        guard rows.lowerBound <= rows.upperBound else { return }
        let shapes = [(2, 2), (1, 3), (3, 1), (1, 1), (1, 2), (2, 1)]
        for _ in 0..<count {
            let (h, w) = pick(shapes)!
            let row = randomInt(in: rows), col = randomInt(in: 1...(mapWidth / 2 - 1))
            if onlyOnEmpty && tiles[row][col] != .empty { continue }
            fillRect(row, col, h, w, wallType())
        }
    }

    /// Organic patches: random noise smoothed by a cellular automaton (left half only)
    private func blob(rows: ClosedRange<Int>, cols: ClosedRange<Int>, fill: Double, steps: Int = 3) -> [[Bool]] {
        var cells = Array(repeating: Array(repeating: false, count: mapWidth), count: mapHeight)
        for r in rows { for c in cols { cells[r][c] = randomDouble() < fill } }
        for _ in 0..<steps {
            var next = cells
            for r in rows {
                for c in cols {
                    var neighbours = 0
                    for dr in -1...1 {
                        for dc in -1...1 where !(dr == 0 && dc == 0) {
                            let nr = r + dr, nc = c + dc
                            if rows.contains(nr) && cols.contains(nc) && cells[nr][nc] { neighbours += 1 }
                        }
                    }
                    next[r][c] = neighbours >= 5 || (cells[r][c] && neighbours >= 4)
                }
            }
            cells = next
        }
        return cells
    }

    private func paintBlob(rows: ClosedRange<Int>, cols: ClosedRange<Int>, fill: Double,
                           type: TileType, onlyOnEmpty: Bool = false) {
        guard rows.lowerBound <= rows.upperBound else { return }
        let cells = blob(rows: rows, cols: cols, fill: fill)
        for r in rows {
            for c in cols where cells[r][c] && (!onlyOnEmpty || tiles[r][c] == .empty) {
                put(r, c, type)
            }
        }
    }

    /// Add mirrored wall pieces on open ground until no more than `toEmpty` of the field is empty
    private func fillUp(toEmpty target: Double) {
        func emptyShare() -> Double {
            var empty = 0
            for row in 1...(mapHeight - 2) {
                for col in 1...(mapWidth - 2) where tiles[row][col] == .empty { empty += 1 }
            }
            return Double(empty) / Double((mapHeight - 2) * (mapWidth - 2))
        }
        var attempts = 0
        while emptyShare() > target && attempts < 40 {
            scatterPieces(rows: 4...21, count: 1, onlyOnEmpty: true)
            attempts += 1
        }
    }

    /// Battle damage: knock out a few bricks and trees here and there (not mirrored)
    private func weather() {
        let chance = 0.02 + 0.05 * randomDouble()
        for row in 1...(mapHeight - 2) {
            for col in 1...(mapWidth - 2) {
                let tile = tiles[row][col]
                if (tile == .brick || tile == .forest) && randomDouble() < chance {
                    tiles[row][col] = .empty
                }
            }
        }
    }

    // MARK: - Reachability

    /// Tanks can drive through these, or shoot their way through (brick)
    private func isPassable(_ tile: TileType) -> Bool {
        switch tile {
        case .empty, .brick, .forest, .ice: return true
        case .steel, .water: return false
        }
    }

    /// Every enemy spawn (and player 2's) must connect to player 1's spawn without crossing
    /// steel or water. If one is cut off, the cheapest path is opened by clearing the few
    /// steel/water tiles on it. Deterministic: same seed, same map.
    private func ensureSpawnsReachable() {
        let start = (row: mapHeight - 2, col: 8)  // Player 1 spawn
        var targets = [(row: 1, col: 2), (row: 1, col: mapWidth / 2), (row: 1, col: mapWidth - 3)]
        if clearsPlayer2Spawn {
            targets.append((row: mapHeight - 2, col: 18))
        }

        // Cost to drive into a tile: free if passable, 1 per steel/water tile to clear.
        // The base walls and the steel barrier above the base are avoided whenever possible.
        func cost(_ row: Int, _ col: Int) -> Int {
            if isPassable(tiles[row][col]) { return 0 }
            let nearBase = (12...14).contains(col) && (row >= 18)
            return nearBase ? 1000 : 1
        }

        // Dijkstra over inner tiles (border steel stays)
        let inner = { (r: Int, c: Int) in r >= 1 && r <= self.mapHeight - 2 && c >= 1 && c <= self.mapWidth - 2 }
        var dist = Array(repeating: Array(repeating: Int.max, count: mapWidth), count: mapHeight)
        var previous = Array(repeating: Array(repeating: (-1, -1), count: mapWidth), count: mapHeight)
        var frontier: [(cost: Int, row: Int, col: Int)] = [(0, start.row, start.col)]
        dist[start.row][start.col] = 0
        while !frontier.isEmpty {
            // Small map (24x24): a linear scan for the cheapest entry is plenty fast
            let bestIndex = frontier.indices.min { frontier[$0].cost < frontier[$1].cost }!
            let current = frontier.remove(at: bestIndex)
            guard current.cost == dist[current.row][current.col] else { continue }
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let r = current.row + dr, c = current.col + dc
                guard inner(r, c) else { continue }
                let next = current.cost + cost(r, c)
                if next < dist[r][c] {
                    dist[r][c] = next
                    previous[r][c] = (current.row, current.col)
                    frontier.append((next, r, c))
                }
            }
        }

        for target in targets where dist[target.row][target.col] > 0 && dist[target.row][target.col] != Int.max {
            // Walk back from the spawn and clear what blocks the way
            var (r, c) = (target.row, target.col)
            while !(r == start.row && c == start.col) {
                if !isPassable(tiles[r][c]) {
                    tiles[r][c] = .empty
                }
                (r, c) = previous[r][c]
            }
        }
    }

    // MARK: - Helper Methods

    private func placeTile(row: Int, col: Int, type: TileType) {
        guard row > 0 && row < mapHeight - 1 && col > 0 && col < mapWidth - 1 else { return }
        // Don't overwrite base area (rows 23-24, cols 12-14)
        if row >= 23 && row <= 24 && col >= 12 && col <= 14 { return }
        tiles[row][col] = type
    }

    private func clearSpawnAreas() {
        // Enemy spawn 1 (left)
        for row in 1...3 {
            for col in 1...4 {
                tiles[row][col] = .empty
            }
        }
        // Enemy spawn 2 (center): the boss is tank-sized, so a small apron is enough
        for row in 1...3 {
            for col in 10...15 {
                tiles[row][col] = .empty
            }
        }
        // Enemy spawn 3 (right)
        for row in 1...3 {
            for col in (mapWidth - 5)...(mapWidth - 2) {
                tiles[row][col] = .empty
            }
        }
        // Player spawn (bottom)
        for row in 22...(mapHeight - 2) {
            for col in 7...9 {
                tiles[row][col] = .empty
            }
        }
        // Player 2 spawn (bottom, mirrored to the right of the base)
        if clearsPlayer2Spawn {
            for row in 22...(mapHeight - 2) {
                for col in 17...19 {
                    tiles[row][col] = .empty
                }
            }
        }
    }

    private func createBaseProtection() {
        // Base (eagle) is at center bottom, roughly at col 13
        // Create tight U-shaped brick protection around the eagle
        // Classic Battle City layout (3 wide):
        //   [B][B][B]    <- top row
        //   [B]   [B]    <- sides with eagle space
        //   [B][E][B]    <- bottom with eagle in center

        // Top of protection (row 23)
        tiles[23][12] = .brick
        tiles[23][13] = .brick
        tiles[23][14] = .brick

        // Left side (col 12)
        tiles[24][12] = .brick

        // Right side (col 14)
        tiles[24][14] = .brick

        // Clear the eagle space (col 13, row 24)
        tiles[24][13] = .empty

        // Steel barrier above base - prevents shooting base directly from top
        // Place at row 18-19 to block vertical shots to base at col 13
        tiles[18][12] = .steel
        tiles[18][13] = .steel
        tiles[18][14] = .steel
        tiles[19][12] = .steel
        tiles[19][13] = .steel
        tiles[19][14] = .steel
    }

    // MARK: - Rendering

    private func renderMap() {
        removeAllChildren()

        for row in 0..<mapHeight {
            for col in 0..<mapWidth {
                let tile = tiles[row][col]
                let position = CGPoint(
                    x: CGFloat(col) * tileSize + tileSize / 2,
                    y: CGFloat(mapHeight - 1 - row) * tileSize + tileSize / 2
                )
                renderTile(tile: tile, at: position, row: row, col: col)
            }
        }
    }

    private func renderTile(tile: TileType, at position: CGPoint, row: Int, col: Int) {
        guard tile != .empty else { return }
        guard let texture = Self.textureCache[tile] else { return }

        let sprite = SKSpriteNode(texture: texture)
        sprite.position = position
        if tile == .forest {
            sprite.zPosition = 15 // Above tanks
        }
        addChild(sprite)
        tileNodes[row][col] = sprite
    }

    // MARK: - Texture Generation (called once)

    private static func generateTexturesIfNeeded(tileSize: CGFloat) {
        guard textureCache.isEmpty else { return }

        // Generate all tile textures once
        textureCache[.brick] = generateBrickTexture(tileSize: tileSize)
        textureCache[.steel] = generateSteelTexture(tileSize: tileSize)
        textureCache[.water] = generateWaterTexture(tileSize: tileSize)
        textureCache[.forest] = generateForestTexture(tileSize: tileSize)
        textureCache[.ice] = generateIceTexture(tileSize: tileSize)
    }

    private static func renderShapeToTexture(_ node: SKNode, size: CGSize) -> SKTexture {
        // SKView renders at the display's scale, so on a 1x display draw the tile enlarged
        let view = SKView()
        let enlarge = max(1, UIGraphicsImageRenderer.minTextureScale / view.contentScaleFactor)
        let renderSize = CGSize(width: size.width * enlarge, height: size.height * enlarge)
        view.frame = CGRect(origin: .zero, size: renderSize)
        let scene = SKScene(size: renderSize)
        scene.backgroundColor = .clear
        node.setScale(enlarge)
        node.position = CGPoint(x: renderSize.width / 2, y: renderSize.height / 2)
        scene.addChild(node)
        let image = view.texture(from: scene)!.cgImage()
        // Back to the tile's size in points, keeping all the pixels
        return SKTexture(image: UIImage(cgImage: image, scale: CGFloat(image.width) / size.width, orientation: .up))
    }

    private static func generateBrickTexture(tileSize: CGFloat) -> SKTexture {
        let node = SKNode()
        let half = tileSize / 2

        // Background mortar color
        let background = SKShapeNode(rectOf: CGSize(width: tileSize, height: tileSize))
        background.fillColor = SKColor(red: 0.35, green: 0.25, blue: 0.15, alpha: 1.0)  // Dark mortar
        background.strokeColor = .clear
        node.addChild(background)

        // Brick dimensions
        let brickWidth: CGFloat = tileSize / 2 - 1
        let brickHeight: CGFloat = tileSize / 4 - 1
        let mortarGap: CGFloat = 1.5

        // Brick colors (slight variations for realism)
        let brickColors: [SKColor] = [
            SKColor(red: 0.72, green: 0.32, blue: 0.15, alpha: 1.0),
            SKColor(red: 0.68, green: 0.28, blue: 0.12, alpha: 1.0),
            SKColor(red: 0.75, green: 0.35, blue: 0.18, alpha: 1.0),
            SKColor(red: 0.65, green: 0.30, blue: 0.14, alpha: 1.0)
        ]

        // Draw 4 rows of bricks (alternating offset pattern)
        for row in 0..<4 {
            let yPos = -half + CGFloat(row) * (brickHeight + mortarGap) + brickHeight / 2 + mortarGap / 2
            let offset: CGFloat = (row % 2 == 0) ? 0 : brickWidth / 2

            for col in 0..<3 {
                let xPos = -half + CGFloat(col) * (brickWidth + mortarGap) + brickWidth / 2 + mortarGap / 2 + offset - brickWidth / 4

                // Only draw bricks that are mostly visible
                if xPos > -half - brickWidth / 2 && xPos < half + brickWidth / 2 {
                    let brick = SKShapeNode(rectOf: CGSize(width: brickWidth, height: brickHeight), cornerRadius: 1)
                    brick.fillColor = brickColors[(row + col) % brickColors.count]
                    brick.strokeColor = SKColor(red: 0.5, green: 0.2, blue: 0.1, alpha: 1.0)
                    brick.lineWidth = 0.5
                    brick.position = CGPoint(x: xPos, y: yPos)

                    // Add subtle highlight on top edge
                    let highlight = SKShapeNode(rectOf: CGSize(width: brickWidth - 2, height: 1))
                    highlight.fillColor = SKColor.white.withAlphaComponent(0.15)
                    highlight.strokeColor = .clear
                    highlight.position = CGPoint(x: 0, y: brickHeight / 2 - 1.5)
                    brick.addChild(highlight)

                    // Add subtle shadow on bottom edge
                    let shadow = SKShapeNode(rectOf: CGSize(width: brickWidth - 2, height: 1))
                    shadow.fillColor = SKColor.black.withAlphaComponent(0.2)
                    shadow.strokeColor = .clear
                    shadow.position = CGPoint(x: 0, y: -brickHeight / 2 + 1.5)
                    brick.addChild(shadow)

                    node.addChild(brick)
                }
            }
        }

        return renderShapeToTexture(node, size: CGSize(width: tileSize, height: tileSize))
    }

    private static func generateSteelTexture(tileSize: CGFloat) -> SKTexture {
        let node = SKNode()
        let half = tileSize / 2

        // Steel plate background with gradient effect
        let background = SKShapeNode(rectOf: CGSize(width: tileSize, height: tileSize))
        background.fillColor = SKColor(red: 0.45, green: 0.48, blue: 0.52, alpha: 1.0)
        background.strokeColor = SKColor(red: 0.25, green: 0.28, blue: 0.32, alpha: 1.0)
        background.lineWidth = 2
        node.addChild(background)

        // Metal plate pattern (rivets in corners)
        let rivetPositions: [CGPoint] = [
            CGPoint(x: -half + 5, y: -half + 5),
            CGPoint(x: half - 5, y: -half + 5),
            CGPoint(x: -half + 5, y: half - 5),
            CGPoint(x: half - 5, y: half - 5)
        ]

        for pos in rivetPositions {
            let rivet = SKShapeNode(circleOfRadius: 2)
            rivet.fillColor = SKColor(red: 0.3, green: 0.32, blue: 0.35, alpha: 1.0)
            rivet.strokeColor = SKColor(red: 0.55, green: 0.58, blue: 0.62, alpha: 1.0)
            rivet.lineWidth = 0.5
            rivet.position = pos
            node.addChild(rivet)
        }

        // Metallic shine effect (diagonal)
        let shine = SKShapeNode()
        let shinePath = CGMutablePath()
        shinePath.move(to: CGPoint(x: -half + 4, y: half - 4))
        shinePath.addLine(to: CGPoint(x: -half + 12, y: half - 4))
        shinePath.addLine(to: CGPoint(x: -half + 4, y: half - 12))
        shinePath.closeSubpath()
        shine.path = shinePath
        shine.fillColor = SKColor.white.withAlphaComponent(0.25)
        shine.strokeColor = .clear
        node.addChild(shine)

        // Barbed wire across the top
        let wireY: CGFloat = half - 6
        let wireColor = SKColor(red: 0.25, green: 0.25, blue: 0.25, alpha: 1.0)

        // Main horizontal wire
        let mainWire = SKShapeNode()
        let wirePath = CGMutablePath()
        wirePath.move(to: CGPoint(x: -half, y: wireY))
        wirePath.addLine(to: CGPoint(x: half, y: wireY))
        mainWire.path = wirePath
        mainWire.strokeColor = wireColor
        mainWire.lineWidth = 1.5
        node.addChild(mainWire)

        // Second wire slightly below
        let secondWire = SKShapeNode()
        let wire2Path = CGMutablePath()
        wire2Path.move(to: CGPoint(x: -half, y: wireY - 4))
        wire2Path.addLine(to: CGPoint(x: half, y: wireY - 4))
        secondWire.path = wire2Path
        secondWire.strokeColor = wireColor
        secondWire.lineWidth = 1
        node.addChild(secondWire)

        // Barbs (X shapes along the wire)
        let barbSpacing: CGFloat = 8
        let numBarbs = Int(tileSize / barbSpacing)
        for i in 0..<numBarbs {
            let barbX = -half + CGFloat(i) * barbSpacing + barbSpacing / 2

            let barb = SKShapeNode()
            let barbPath = CGMutablePath()
            // X shape
            barbPath.move(to: CGPoint(x: barbX - 2, y: wireY + 3))
            barbPath.addLine(to: CGPoint(x: barbX + 2, y: wireY - 3))
            barbPath.move(to: CGPoint(x: barbX + 2, y: wireY + 3))
            barbPath.addLine(to: CGPoint(x: barbX - 2, y: wireY - 3))
            // Small diagonal spikes
            barbPath.move(to: CGPoint(x: barbX, y: wireY))
            barbPath.addLine(to: CGPoint(x: barbX - 1.5, y: wireY + 4))
            barbPath.move(to: CGPoint(x: barbX, y: wireY))
            barbPath.addLine(to: CGPoint(x: barbX + 1.5, y: wireY - 5))
            barb.path = barbPath
            barb.strokeColor = wireColor
            barb.lineWidth = 1
            barb.lineCap = .round
            node.addChild(barb)
        }

        return renderShapeToTexture(node, size: CGSize(width: tileSize, height: tileSize))
    }

    private static func generateWaterTexture(tileSize: CGFloat) -> SKTexture {
        let node = SKNode()
        let half = tileSize / 2

        // Blue water background
        let background = SKShapeNode(rectOf: CGSize(width: tileSize, height: tileSize))
        background.fillColor = SKColor(red: 0.15, green: 0.4, blue: 0.75, alpha: 1.0)
        background.strokeColor = SKColor(red: 0.1, green: 0.25, blue: 0.5, alpha: 1.0)
        background.lineWidth = 1
        node.addChild(background)

        // Darker blue dots scattered across
        let dotPositions: [CGPoint] = [
            CGPoint(x: -half + 6, y: -half + 5),
            CGPoint(x: -half + 18, y: -half + 8),
            CGPoint(x: -half + 10, y: -half + 20),
            CGPoint(x: -half + 24, y: -half + 15),
            CGPoint(x: -half + 4, y: -half + 26),
            CGPoint(x: -half + 20, y: -half + 25),
            CGPoint(x: -half + 14, y: -half + 12),
            CGPoint(x: -half + 28, y: -half + 6),
            CGPoint(x: -half + 8, y: -half + 14),
            CGPoint(x: -half + 26, y: -half + 22)
        ]

        for pos in dotPositions {
            let dot = SKShapeNode(circleOfRadius: 1.5)
            dot.fillColor = SKColor(red: 0.08, green: 0.25, blue: 0.55, alpha: 0.8)
            dot.strokeColor = .clear
            dot.position = pos
            node.addChild(dot)
        }

        // White wave lines
        let wave1 = SKShapeNode()
        let path1 = CGMutablePath()
        path1.move(to: CGPoint(x: -half, y: 6))
        path1.addQuadCurve(to: CGPoint(x: -half / 2, y: 6), control: CGPoint(x: -half + 8, y: 10))
        path1.addQuadCurve(to: CGPoint(x: 0, y: 6), control: CGPoint(x: -4, y: 2))
        path1.addQuadCurve(to: CGPoint(x: half, y: 6), control: CGPoint(x: half / 2, y: 10))
        wave1.path = path1
        wave1.strokeColor = SKColor.white.withAlphaComponent(0.5)
        wave1.lineWidth = 1.5
        wave1.lineCap = .round
        node.addChild(wave1)

        let wave2 = SKShapeNode()
        let path2 = CGMutablePath()
        path2.move(to: CGPoint(x: -half, y: -6))
        path2.addQuadCurve(to: CGPoint(x: -half / 2, y: -6), control: CGPoint(x: -half + 6, y: -2))
        path2.addQuadCurve(to: CGPoint(x: 4, y: -6), control: CGPoint(x: 0, y: -10))
        path2.addQuadCurve(to: CGPoint(x: half, y: -6), control: CGPoint(x: half - 4, y: -2))
        wave2.path = path2
        wave2.strokeColor = SKColor.white.withAlphaComponent(0.4)
        wave2.lineWidth = 1
        wave2.lineCap = .round
        node.addChild(wave2)

        // Small white highlights
        let highlight1 = SKShapeNode(circleOfRadius: 2)
        highlight1.fillColor = SKColor.white.withAlphaComponent(0.3)
        highlight1.strokeColor = .clear
        highlight1.position = CGPoint(x: -6, y: 10)
        node.addChild(highlight1)

        let highlight2 = SKShapeNode(circleOfRadius: 1.5)
        highlight2.fillColor = SKColor.white.withAlphaComponent(0.25)
        highlight2.strokeColor = .clear
        highlight2.position = CGPoint(x: 8, y: -8)
        node.addChild(highlight2)

        return renderShapeToTexture(node, size: CGSize(width: tileSize, height: tileSize))
    }

    private static func generateForestTexture(tileSize: CGFloat) -> SKTexture {
        let node = SKNode()
        let half = tileSize / 2

        // Ground/grass background
        let background = SKShapeNode(rectOf: CGSize(width: tileSize, height: tileSize))
        background.fillColor = SKColor(red: 0.15, green: 0.4, blue: 0.1, alpha: 0.6)
        background.strokeColor = .clear
        node.addChild(background)

        // Draw 4 trees in a 2x2 pattern
        let treePositions: [CGPoint] = [
            CGPoint(x: -half / 2 + 2, y: -half / 2 + 2),
            CGPoint(x: half / 2 - 2, y: -half / 2 + 2),
            CGPoint(x: -half / 2 + 2, y: half / 2 - 2),
            CGPoint(x: half / 2 - 2, y: half / 2 - 2)
        ]

        for (index, pos) in treePositions.enumerated() {
            // Tree trunk
            let trunkWidth: CGFloat = 3
            let trunkHeight: CGFloat = 8
            let trunk = SKShapeNode(rectOf: CGSize(width: trunkWidth, height: trunkHeight))
            trunk.fillColor = SKColor(red: 0.4, green: 0.25, blue: 0.1, alpha: 1.0)
            trunk.strokeColor = SKColor(red: 0.3, green: 0.15, blue: 0.05, alpha: 1.0)
            trunk.lineWidth = 0.5
            trunk.position = CGPoint(x: pos.x, y: pos.y - 3)
            node.addChild(trunk)

            // Tree foliage (layered triangles for pine tree look)
            let foliageColors: [SKColor] = [
                SKColor(red: 0.1, green: 0.5, blue: 0.15, alpha: 0.95),
                SKColor(red: 0.05, green: 0.45, blue: 0.1, alpha: 0.95),
                SKColor(red: 0.15, green: 0.55, blue: 0.2, alpha: 0.95),
                SKColor(red: 0.0, green: 0.4, blue: 0.1, alpha: 0.95)
            ]

            // Bottom layer (largest)
            let bottom = SKShapeNode()
            let bottomPath = CGMutablePath()
            bottomPath.move(to: CGPoint(x: pos.x, y: pos.y + 8))
            bottomPath.addLine(to: CGPoint(x: pos.x - 7, y: pos.y - 1))
            bottomPath.addLine(to: CGPoint(x: pos.x + 7, y: pos.y - 1))
            bottomPath.closeSubpath()
            bottom.path = bottomPath
            bottom.fillColor = foliageColors[index % foliageColors.count]
            bottom.strokeColor = SKColor(red: 0.0, green: 0.3, blue: 0.05, alpha: 1.0)
            bottom.lineWidth = 0.5
            node.addChild(bottom)

            // Middle layer
            let middle = SKShapeNode()
            let middlePath = CGMutablePath()
            middlePath.move(to: CGPoint(x: pos.x, y: pos.y + 11))
            middlePath.addLine(to: CGPoint(x: pos.x - 5, y: pos.y + 3))
            middlePath.addLine(to: CGPoint(x: pos.x + 5, y: pos.y + 3))
            middlePath.closeSubpath()
            middle.path = middlePath
            middle.fillColor = foliageColors[(index + 1) % foliageColors.count].withAlphaComponent(0.9)
            middle.strokeColor = .clear
            node.addChild(middle)

            // Top layer (smallest)
            let top = SKShapeNode()
            let topPath = CGMutablePath()
            topPath.move(to: CGPoint(x: pos.x, y: pos.y + 13))
            topPath.addLine(to: CGPoint(x: pos.x - 3, y: pos.y + 7))
            topPath.addLine(to: CGPoint(x: pos.x + 3, y: pos.y + 7))
            topPath.closeSubpath()
            top.path = topPath
            top.fillColor = foliageColors[(index + 2) % foliageColors.count].withAlphaComponent(0.85)
            top.strokeColor = .clear
            node.addChild(top)
        }

        return renderShapeToTexture(node, size: CGSize(width: tileSize, height: tileSize))
    }

    private static func generateIceTexture(tileSize: CGFloat) -> SKTexture {
        let node = SKNode()
        let half = tileSize / 2

        // White/gray ice background
        let background = SKShapeNode(rectOf: CGSize(width: tileSize, height: tileSize))
        background.fillColor = SKColor(red: 0.85, green: 0.88, blue: 0.92, alpha: 1.0)
        background.strokeColor = SKColor(red: 0.7, green: 0.75, blue: 0.8, alpha: 1.0)
        background.lineWidth = 1
        node.addChild(background)

        // Gray dots scattered across (frozen bubbles/imperfections)
        let dotPositions: [CGPoint] = [
            CGPoint(x: -half + 5, y: -half + 7),
            CGPoint(x: -half + 15, y: -half + 4),
            CGPoint(x: -half + 8, y: -half + 18),
            CGPoint(x: -half + 22, y: -half + 12),
            CGPoint(x: -half + 3, y: -half + 28),
            CGPoint(x: -half + 18, y: -half + 24),
            CGPoint(x: -half + 26, y: -half + 8),
            CGPoint(x: -half + 12, y: -half + 14),
            CGPoint(x: -half + 28, y: -half + 20),
            CGPoint(x: -half + 6, y: -half + 22)
        ]

        for pos in dotPositions {
            let dot = SKShapeNode(circleOfRadius: 1.2)
            dot.fillColor = SKColor(red: 0.65, green: 0.68, blue: 0.72, alpha: 0.7)
            dot.strokeColor = .clear
            dot.position = pos
            node.addChild(dot)
        }

        // Crack lines (light gray)
        let crack1 = SKShapeNode()
        let path1 = CGMutablePath()
        path1.move(to: CGPoint(x: -half + 4, y: -half + 6))
        path1.addLine(to: CGPoint(x: -half + 10, y: -half + 12))
        path1.addLine(to: CGPoint(x: -half + 8, y: -half + 18))
        path1.addLine(to: CGPoint(x: -half + 14, y: -half + 22))
        crack1.path = path1
        crack1.strokeColor = SKColor(red: 0.7, green: 0.73, blue: 0.78, alpha: 0.8)
        crack1.lineWidth = 1
        crack1.lineCap = .round
        node.addChild(crack1)

        let crack2 = SKShapeNode()
        let path2 = CGMutablePath()
        path2.move(to: CGPoint(x: -half + 20, y: -half + 2))
        path2.addLine(to: CGPoint(x: -half + 18, y: -half + 10))
        path2.addLine(to: CGPoint(x: -half + 24, y: -half + 16))
        crack2.path = path2
        crack2.strokeColor = SKColor(red: 0.7, green: 0.73, blue: 0.78, alpha: 0.7)
        crack2.lineWidth = 0.8
        crack2.lineCap = .round
        node.addChild(crack2)

        let crack3 = SKShapeNode()
        let path3 = CGMutablePath()
        path3.move(to: CGPoint(x: -half + 26, y: -half + 24))
        path3.addLine(to: CGPoint(x: -half + 20, y: -half + 28))
        path3.addLine(to: CGPoint(x: -half + 16, y: -half + 26))
        crack3.path = path3
        crack3.strokeColor = SKColor(red: 0.7, green: 0.73, blue: 0.78, alpha: 0.6)
        crack3.lineWidth = 0.8
        crack3.lineCap = .round
        node.addChild(crack3)

        // White shine highlights
        let shine1 = SKShapeNode(rectOf: CGSize(width: 6, height: 3), cornerRadius: 1)
        shine1.fillColor = SKColor.white.withAlphaComponent(0.5)
        shine1.strokeColor = .clear
        shine1.position = CGPoint(x: -6, y: 8)
        node.addChild(shine1)

        let shine2 = SKShapeNode(rectOf: CGSize(width: 4, height: 2), cornerRadius: 1)
        shine2.fillColor = SKColor.white.withAlphaComponent(0.4)
        shine2.strokeColor = .clear
        shine2.position = CGPoint(x: 7, y: -4)
        node.addChild(shine2)

        return renderShapeToTexture(node, size: CGSize(width: tileSize, height: tileSize))
    }

    // MARK: - Collision Detection

    func checkTankCollision(position: CGPoint, size: CGFloat, canSwim: Bool = false) -> Bool {
        let halfSize = size / 2

        // Check map boundaries first
        if position.x - halfSize < 0 || position.x + halfSize > CGFloat(mapWidth) * tileSize ||
           position.y - halfSize < 0 || position.y + halfSize > CGFloat(mapHeight) * tileSize {
            return true
        }

        // Convert to tile coordinates (Y is flipped)
        let minCol = max(0, Int((position.x - halfSize) / tileSize))
        let maxCol = min(mapWidth - 1, Int((position.x + halfSize) / tileSize))
        let minRow = max(0, mapHeight - 1 - Int((position.y + halfSize) / tileSize))
        let maxRow = min(mapHeight - 1, mapHeight - 1 - Int((position.y - halfSize) / tileSize))

        guard minCol <= maxCol && minRow <= maxRow else { return true }

        for row in minRow...maxRow {
            for col in minCol...maxCol {
                let tile = tiles[row][col]
                if tile == .brick || tile == .steel {
                    return true
                }
                if tile == .water && !canSwim {
                    return true
                }
            }
        }

        return false
    }

    func checkBulletCollision(position: CGPoint, power: Int) -> (hit: Bool, tileDestroyed: Bool) {
        // Convert to tile coordinates
        let col = Int(position.x / tileSize)
        let row = mapHeight - 1 - Int(position.y / tileSize)

        guard row >= 0 && row < mapHeight && col >= 0 && col < mapWidth else {
            return (true, false)
        }

        let tile = tiles[row][col]

        switch tile {
        case .brick:
            tiles[row][col] = .empty
            updateTileVisual(row: row, col: col)
            return (true, true)
        case .steel:
            if power >= 2 {
                tiles[row][col] = .empty
                updateTileVisual(row: row, col: col)
                return (true, true)
            }
            return (true, false)
        case .water, .ice, .forest:
            return (false, false) // Bullets pass through
        case .empty:
            return (false, false)
        }
    }

    private func updateTileVisual(row: Int, col: Int) {
        // Remove existing tile using cached reference
        if let node = tileNodes[row][col] {
            node.removeFromParent()
            tileNodes[row][col] = nil
        }
    }

    // Check if a tile is ice (for tank sliding)
    func isIceTile(at position: CGPoint) -> Bool {
        let col = Int(position.x / tileSize)
        let row = mapHeight - 1 - Int(position.y / tileSize)
        guard row >= 0 && row < mapHeight && col >= 0 && col < mapWidth else { return false }
        return tiles[row][col] == .ice
    }

    // Get tile type at a position (for collision detection)
    func getTile(at position: CGPoint) -> TileType {
        let col = Int(position.x / tileSize)
        let row = mapHeight - 1 - Int(position.y / tileSize)
        guard row >= 0 && row < mapHeight && col >= 0 && col < mapWidth else { return .empty }
        return tiles[row][col]
    }

    // MARK: - Base Protection

    /// Set base protection tiles to steel or brick. A tile a tank is standing on is left
    /// open (the wall would lock the tank in); it is filled on a later call once the tank has moved.
    func setBaseProtection(steel: Bool, avoiding tanks: [Tank] = []) {
        let type: TileType = steel ? .steel : .brick

        // Base protection positions (same as createBaseProtection):
        // top row 23 (cols 12-14), left and right sides of row 24
        let wallTiles = [(23, 12), (23, 13), (23, 14), (24, 12), (24, 14)]
        for (row, col) in wallTiles {
            let center = CGPoint(x: CGFloat(col) * tileSize + tileSize / 2,
                                 y: CGFloat(mapHeight - 1 - row) * tileSize + tileSize / 2)
            let occupied = tanks.contains { tank in
                tank.isAlive && EnemySpawner.boxesOverlap(center, tileSize, tank.position, tank.size.width)
            }
            if !occupied {
                setTileAndUpdate(row: row, col: col, type: type)
            }
        }
    }

    /// Clear base protection entirely (remove all protection tiles)
    func clearBaseProtection() {
        setTileAndUpdate(row: 23, col: 12, type: .empty)
        setTileAndUpdate(row: 23, col: 13, type: .empty)
        setTileAndUpdate(row: 23, col: 14, type: .empty)
        setTileAndUpdate(row: 24, col: 12, type: .empty)
        setTileAndUpdate(row: 24, col: 14, type: .empty)
    }

    /// Set a tile and update its visual representation
    private func setTileAndUpdate(row: Int, col: Int, type: TileType) {
        guard row >= 0 && row < mapHeight && col >= 0 && col < mapWidth else { return }
        tiles[row][col] = type

        // Remove existing node
        if let node = tileNodes[row][col] {
            node.removeFromParent()
            tileNodes[row][col] = nil
        }

        // Add new node if not empty
        if type != .empty {
            let position = CGPoint(
                x: CGFloat(col) * tileSize + tileSize / 2,
                y: CGFloat(mapHeight - 1 - row) * tileSize + tileSize / 2
            )
            renderTile(tile: type, at: position, row: row, col: col)
        }
    }

    /// True while any destructible block (brick, steel incl. the border, forest) is left.
    /// Water and ice can't be destroyed, so they don't count.
    var hasBlocksLeft: Bool {
        tiles.contains { row in
            row.contains { $0 == .brick || $0 == .steel || $0 == .forest }
        }
    }

    // MARK: - Forest Destruction

    /// Destroy forest tile at position (for SAW power-up)
    func destroyForest(at position: CGPoint) -> Bool {
        let col = Int(position.x / tileSize)
        let row = mapHeight - 1 - Int(position.y / tileSize)
        guard row >= 0 && row < mapHeight && col >= 0 && col < mapWidth else { return false }

        if tiles[row][col] == .forest {
            setTileAndUpdate(row: row, col: col, type: .empty)
            return true
        }
        return false
    }
}
