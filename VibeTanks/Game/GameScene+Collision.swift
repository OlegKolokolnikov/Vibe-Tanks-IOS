import SpriteKit

// MARK: - Collision Detection
extension GameScene {

    /// Main collision check entry point - called from update loop
    func checkAllCollisions() {
        checkBulletTankCollisions()
        checkBulletBulletCollisions()
        checkBulletBaseCollision()
        checkBulletUFOCollisions()
    }

    /// Check bullets hitting tanks (player bullets vs enemies, enemy bullets vs player)
    func checkBulletTankCollisions() {
        var bulletsToRemove: [Bullet] = []
        var enemiesToRemove: [Tank] = []

        for bullet in bullets where !isBulletRemoved(bullet) {
            // The friend (Gzhel tank) stops everyone else's bullets; only enemy bullets hurt it
            if !bullet.isFromGzhel, let friend = friends.first(where: { $0.isAlive && bullet.collidesWith($0) }) {
                bulletsToRemove.append(bullet)
                if bullet.isFromEnemy {
                    friend.damage()
                    if friend.isAlive {
                        flashFriendHit(friend)
                    } else {
                        SoundManager.shared.playExplosion()
                        dismissGzhelTank(friend, killed: true)
                    }
                }
                continue
            }

            // Gzhel bullets destroy enemies (no score for the player) and can't hurt players
            if bullet.isFromGzhel {
                if playerTanks.contains(where: { $0.isAlive && bullet.collidesWith($0) }) {
                    bulletsToRemove.append(bullet)  // Absorbed harmlessly
                    continue
                }
                for enemy in enemyTanks where enemy.isAlive && bullet.collidesWith(enemy) {
                    enemy.damage()
                    bulletsToRemove.append(bullet)
                    if !enemy.isAlive {
                        enemiesToRemove.append(enemy)
                        SoundManager.shared.playExplosion()
                        if enemy.enemyType == .boss { showBossDefeated(at: enemy.position) }
                    } else if enemy.enemyType == .boss {
                        flashBossHit(enemy)
                    }
                    break
                }
                continue
            }

            // Player bullets hit enemies
            if !bullet.isFromEnemy {
                // Two players: a teammate stops the other player's bullet harmlessly
                // (lasers pass through, as they do through walls)
                if !bullet.isLaser, playerTanks.contains(where: {
                    $0 !== bullet.owner && $0.isAlive && bullet.collidesWith($0)
                }) {
                    bulletsToRemove.append(bullet)
                    continue
                }
                for enemy in enemyTanks {
                    if enemy.isAlive && bullet.collidesWith(enemy) {
                        let wasPowerTank = enemy.enemyType == .power
                        if bullet.isLaser && enemy.enemyType != .boss {
                            enemy.destroyInstantly()  // Laser kills any enemy with one shot (the boss takes it as one hit)
                        } else {
                            enemy.damage()
                        }
                        if enemy.isAlive && enemy.enemyType == .boss {
                            flashBossHit(enemy)
                        }
                        bulletsToRemove.append(bullet)

                        // Power tanks drop power-up every time they are shot
                        if wasPowerTank {
                            spawnPowerUp(at: enemy.position)
                        }

                        if !enemy.isAlive {
                            enemiesToRemove.append(enemy)
                            // scoreType survives the heavy→armored→regular visual downgrade
                            let killedType = enemy.scoreType
                            addScore(GameConstants.scoreForEnemyType(killedType), for: bullet.owner)
                            playerKills += 1
                            killsByType[killedType, default: 0] += 1
                            let shooterIndex = (bullet.owner?.playerNumber == 2) ? 1 : 0
                            killsByPlayer[shooterIndex][killedType, default: 0] += 1
                            SoundManager.shared.playExplosion()

                            if killedType == .boss {
                                showBossDefeated(at: enemy.position)
                            } else if killedType == .alien {
                                // The alien always drops the LASER (its only source)
                                spawnPowerUp(at: enemy.position, type: .laser)
                                showEffect(text: "ALIEN DOWN!", color: .green)
                            } else if !wasPowerTank && Int.random(in: 1...5) == 1 {
                                // Other enemies have 20% chance to drop power-up when killed
                                spawnPowerUp(at: enemy.position)
                            }
                        }
                        break
                    }
                }
            }
            // Enemy bullets hit players
            else {
                if let player = playerTanks.first(where: { $0.isAlive && bullet.collidesWith($0) }) {
                    if player.hasShield {
                        // Bullet hits shield - destroy bullet but don't damage player
                        bulletsToRemove.append(bullet)
                    } else {
                        // No shield - damage player
                        player.damage()
                        bulletsToRemove.append(bullet)

                        if !player.isAlive {
                            handlePlayerKilled(player)
                        }
                    }
                }
            }
        }

        // Remove destroyed bullets
        for bullet in bulletsToRemove {
            removeBullet(bullet)
        }

        // Remove destroyed enemies
        if !enemiesToRemove.isEmpty {
            for enemy in enemiesToRemove {
                enemy.removeFromParent()
                enemyTanks.removeAll { $0 === enemy }
            }
            invalidateAllTanksCache()
        }
    }

    /// Shared cleanup when the player tank dies (bullet, bomb, etc.).
    /// Respawn itself is started from updatePlayer().
    func handlePlayerKilled(_ player: Tank) {
        SoundManager.shared.playPlayerDeath()
        playerFreezeTimers[player.playerNumber - 1] = 0
        player.childNode(withName: "freezeEffect")?.removeFromParent()
    }

    /// Check bullets colliding with each other
    func checkBulletBulletCollisions() {
        guard bullets.count >= 2 else { return }

        var bulletsToRemove: Set<Bullet> = []

        for i in 0..<bullets.count {
            let a = bullets[i]
            guard !isBulletRemoved(a), !bulletsToRemove.contains(a) else { continue }
            for j in (i+1)..<bullets.count {
                let b = bullets[j]
                guard !isBulletRemoved(b), !bulletsToRemove.contains(b) else { continue }
                if a.isLaser || b.isLaser {
                    // Laser light burns through the other side's bullets and keeps going;
                    // it passes through its own side's bullets (and other lasers)
                    let laser = a.isLaser ? a : b
                    let other = a.isLaser ? b : a
                    if !other.isLaser && other.isFromEnemy != laser.isFromEnemy && laser.collidesWith(other) {
                        bulletsToRemove.insert(other)
                    }
                    continue
                }
                // Shots of the same side fly through each other (a fast machinegun's
                // next burst used to catch up with the last one and wipe both out)
                if a.isFromEnemy != b.isFromEnemy && a.collidesWith(b) {
                    bulletsToRemove.insert(a)
                    bulletsToRemove.insert(b)
                    break
                }
            }
        }

        // Bullet vs bullet collision counts as obstacle
        for bullet in bulletsToRemove {
            removeBullet(bullet, hitObstacle: true)
        }
    }

    /// Check bullets hitting the base
    func checkBulletBaseCollision() {
        // Laser light (the players' and the alien's) passes the cat harmlessly (it also goes through the base walls)
        for bullet in bullets where !isBulletRemoved(bullet) && !bullet.isLaser {
            if base.checkCollision(bulletPosition: bullet.position) {
                // The Gzhel friend can't kill the base: its stray shots stop there harmlessly.
                // Nor can anyone once the cheese made the base invincible
                if bullet.isFromGzhel || baseInvincible {
                    removeBullet(bullet)
                    continue
                }
                base.destroy()
                removeBullet(bullet)
                SoundManager.shared.playBaseDestroyed()
                gameOver(won: false)
                break
            }
        }
    }

    /// Check bullets hitting UFOs
    func checkBulletUFOCollisions() {
        for currentUFO in ufos where currentUFO.isAlive {
            for bullet in bullets where !isBulletRemoved(bullet) {
                guard currentUFO.collidesWith(bullet) else { continue }
                removeBullet(bullet)

                if currentUFO.damage() {
                    // UFO destroyed - spawn easter egg at random empty position (one at a time)
                    ufoWasKilled = true
                    currentUFO.createDestroyEffect()
                    currentUFO.removeFromParent()
                    ufos.removeAll { $0 === currentUFO }

                    if easterEgg == nil {
                        let eggPosition = findRandomEmptyPosition()
                        easterEgg = EasterEgg(x: eggPosition.x, y: eggPosition.y)
                        gameLayer.addChild(easterEgg!)
                    }

                    showUFOMessage("UFO DESTROYED!", color: .green)
                }
                break
            }
        }
    }
}
