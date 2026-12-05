import UIKit
import RealityKit

/// Procedural architectural shell builder constructing floor, perimeter drywall, baseboards,
/// window apertures, and dynamic ceiling planes.
public struct ProceduralRoomShellBuilder {

    /// Constructs a 3D architectural room shell entity.
    /// Uses real scanned walls & openings when `room.planSnapshot` is present;
    /// otherwise builds the generic sample room shell.
    public static func buildShell(for room: Room, includeCeiling: Bool = false) -> Entity {
        buildShell(
            width: room.dimensionsWidth,
            length: room.dimensionsLength,
            height: room.dimensionsHeight,
            planSnapshot: room.planSnapshot,
            includeCeiling: includeCeiling
        )
    }

    /// Value-based entry point supporting persisted scanned room geometry when available.
    public static func buildShell(
        width: Double,
        length: Double,
        height: Double,
        planSnapshot: RoomPlanSnapshot?,
        includeCeiling: Bool = false
    ) -> Entity {
        if let snapshot = planSnapshot, !snapshot.wallSegments.isEmpty {
            return buildScannedShell(
                snapshot: snapshot,
                fallbackWidth: width,
                fallbackLength: length,
                height: height,
                includeCeiling: includeCeiling
            )
        }
        return buildShell(
            width: width,
            length: length,
            height: height,
            includeCeiling: includeCeiling
        )
    }

    private static func buildScannedShell(
        snapshot: RoomPlanSnapshot,
        fallbackWidth: Double,
        fallbackLength: Double,
        height: Double,
        includeCeiling: Bool
    ) -> Entity {
        let shell = Entity()
        shell.name = "RoomShell"

        let bounds = RoomPlanBounds(
            snapshot: snapshot,
            fallbackWidth: Float(fallbackWidth),
            fallbackLength: Float(fallbackLength)
        )
        let roomW = bounds.width
        let roomL = bounds.length
        let centerX = bounds.minX + roomW / 2.0
        let centerZ = bounds.minZ + roomL / 2.0
        let wallThickness: Float = 0.12

        // Floor Plane using RoomPlan's native floor polygon (handles L-shapes, stepped walls, and diagonals),
        // falling back to the 2D convex hull of scanned wall endpoints when floor corners are absent.
        let floorMaterial = SimpleMaterial(
            color: UIColor(red: 0.78, green: 0.64, blue: 0.48, alpha: 1.0),
            roughness: 0.45,
            isMetallic: false
        )
        let polygon = Self.floorPolygon(from: snapshot)
        if let polyFloorMesh = Self.buildPolygonSlabMesh(polygon: polygon, thickness: 0.02, topY: 0.0) {
            let floorEntity = ModelEntity(mesh: polyFloorMesh, materials: [floorMaterial])
            floorEntity.name = "Floor"
            shell.addChild(floorEntity)
        } else {
            let floorMesh = MeshResource.generateBox(
                size: SIMD3<Float>(roomW, 0.02, roomL),
                cornerRadius: 0.005
            )
            let floorEntity = ModelEntity(mesh: floorMesh, materials: [floorMaterial])
            floorEntity.name = "Floor"
            floorEntity.position = SIMD3<Float>(centerX, -0.01, centerZ)
            shell.addChild(floorEntity)
        }

        if includeCeiling {
            let ceilingMaterial = SimpleMaterial(
                color: UIColor(red: 0.96, green: 0.96, blue: 0.95, alpha: 1.0),
                roughness: 0.90,
                isMetallic: false
            )
            if let polyCeilingMesh = Self.buildPolygonSlabMesh(
                polygon: polygon,
                thickness: 0.02,
                topY: Float(height) + 0.02
            ) {
                let ceilingEntity = ModelEntity(mesh: polyCeilingMesh, materials: [ceilingMaterial])
                ceilingEntity.name = "Ceiling"
                shell.addChild(ceilingEntity)
            } else {
                let ceiling = buildCeiling(width: Double(roomW), length: Double(roomL), height: height)
                ceiling.position = SIMD3<Float>(centerX, Float(height) + 0.01, centerZ)
                shell.addChild(ceiling)
            }
        }

        let wallMaterial = SimpleMaterial(
            color: UIColor(red: 0.94, green: 0.93, blue: 0.91, alpha: 1.0),
            roughness: 0.85,
            isMetallic: false
        )
        let trimMaterial = SimpleMaterial(
            color: UIColor(red: 0.96, green: 0.96, blue: 0.95, alpha: 1.0),
            roughness: 0.25,
            isMetallic: false
        )
        let baseboardH: Float = 0.08
        let baseboardThickness: Float = 0.015

        let backGroup = Entity()
        backGroup.name = "BackWallGroup"
        let frontGroup = Entity()
        frontGroup.name = "FrontWallGroup"
        let leftGroup = Entity()
        leftGroup.name = "LeftWallGroup"
        let rightGroup = Entity()
        rightGroup.name = "RightWallGroup"

        struct WallOpeningCutout {
            let xMin: Float
            let xMax: Float
            let yMin: Float
            let yMax: Float
            let type: String
        }

        // Match each opening to its host wall (by parentWallID first, then aligned wall, then nearest wall fallback)
        var openingsByWall: [Int: [WallOpeningCutout]] = [:]
        var orphanOpenings: [RoomPlanSnapshot.OpeningSegment] = []

        func cutoutCandidate(
            for opening: RoomPlanSnapshot.OpeningSegment,
            wallIndex: Int,
            requireAlignment: Bool,
            maxPerpDist: Float
        ) -> (cutout: WallOpeningCutout, perpDist: Float)? {
            let seg = snapshot.wallSegments[wallIndex]
            let dx = seg.endX - seg.startX
            let dz = seg.endZ - seg.startZ
            let segLength = hypot(dx, dz)
            guard segLength > 0.1 else { return nil }

            let wallAngle = -atan2(dz, dx)
            if requireAlignment, abs(cos(opening.yaw - wallAngle)) < 0.55 {
                return nil
            }

            let dirX = dx / segLength
            let dirZ = dz / segLength
            let normX = -dirZ
            let normZ = dirX
            let deltaX = opening.centerX - seg.startX
            let deltaZ = opening.centerZ - seg.startZ
            let u = deltaX * dirX + deltaZ * dirZ
            let perp = abs(deltaX * normX + deltaZ * normZ)
            let halfOpenW = opening.width / 2.0

            guard u >= -halfOpenW - 0.15,
                  u <= segLength + halfOpenW + 0.15,
                  perp <= maxPerpDist else {
                return nil
            }

            let localCenterX = u - segLength / 2.0
            let xMin = max(-segLength / 2.0 + 0.02, localCenterX - halfOpenW)
            let xMax = min(segLength / 2.0 - 0.02, localCenterX + halfOpenW)
            guard xMax - xMin >= 0.18 else { return nil }

            let segH = max(Float(height), seg.height)
            let snapFloor = (opening.type == "door" || opening.type == "opening") && opening.bottomY < 0.15
            let rawYMin: Float = snapFloor ? 0.0 : max(0.0, opening.bottomY)
            let yMin = min(rawYMin, max(0.0, segH - 0.25))
            let yMax = min(segH - 0.04, max(yMin + 0.20, rawYMin + opening.height))

            return (
                WallOpeningCutout(xMin: xMin, xMax: xMax, yMin: yMin, yMax: yMax, type: opening.type),
                perp
            )
        }

        for opening in snapshot.openings {
            var matched: (wallIdx: Int, cutout: WallOpeningCutout)?

            if let parentID = opening.parentWallID,
               let idIdx = snapshot.wallSegments.firstIndex(where: { $0.id == parentID }),
               let hit = cutoutCandidate(for: opening, wallIndex: idIdx, requireAlignment: false, maxPerpDist: 0.65) {
                matched = (idIdx, hit.cutout)
            }

            if matched == nil {
                var bestPerp: Float = 0.60
                for idx in snapshot.wallSegments.indices {
                    if let hit = cutoutCandidate(for: opening, wallIndex: idx, requireAlignment: true, maxPerpDist: bestPerp),
                       hit.perpDist <= bestPerp {
                        bestPerp = hit.perpDist
                        matched = (idx, hit.cutout)
                    }
                }
            }

            if matched == nil {
                var bestPerp: Float = 0.65
                for idx in snapshot.wallSegments.indices {
                    if let hit = cutoutCandidate(for: opening, wallIndex: idx, requireAlignment: false, maxPerpDist: bestPerp),
                       hit.perpDist <= bestPerp {
                        bestPerp = hit.perpDist
                        matched = (idx, hit.cutout)
                    }
                }
            }

            if let matched {
                openingsByWall[matched.wallIdx, default: []].append(matched.cutout)
            } else {
                orphanOpenings.append(opening)
            }
        }

        for (wallIdx, segment) in snapshot.wallSegments.enumerated() {
            let dx = segment.endX - segment.startX
            let dz = segment.endZ - segment.startZ
            let segLength = hypot(dx, dz)
            guard segLength > 0.1 else { continue }

            let midX = (segment.startX + segment.endX) / 2.0
            let midZ = (segment.startZ + segment.endZ) / 2.0
            let segH = max(Float(height), segment.height)
            let angle = -atan2(dz, dx)

            // Offset wall thickness outward so the inner wall surface matches RoomPlan's scanned interior boundary.
            let localZWorld = SIMD2<Float>(-dz / segLength, dx / segLength)
            let toCenter = SIMD2<Float>(centerX - midX, centerZ - midZ)
            let inwardSign: Float = simd_dot(localZWorld, toCenter) >= 0 ? 1.0 : -1.0
            let wallOffsetZ = -inwardSign * (wallThickness / 2.0)
            let baseboardZ = inwardSign * (baseboardThickness / 2.0)

            let wallContainer = Entity()
            wallContainer.name = "WallSegment"
            wallContainer.position = SIMD3<Float>(midX, 0, midZ)
            wallContainer.orientation = simd_quatf(angle: angle, axis: SIMD3<Float>(0, 1, 0))

            func addDrywallPiece(xMin: Float, xMax: Float, yMin: Float, yMax: Float, includeBaseboard: Bool) {
                let w = xMax - xMin
                let h = yMax - yMin
                guard w > 0.015, h > 0.015 else { return }
                let cx = (xMin + xMax) / 2.0
                let cy = (yMin + yMax) / 2.0
                let wallMesh = MeshResource.generateBox(size: SIMD3<Float>(w, h, wallThickness))
                let wallEntity = ModelEntity(mesh: wallMesh, materials: [wallMaterial])
                wallEntity.name = "DrywallStrip"
                wallEntity.position = SIMD3<Float>(cx, cy, wallOffsetZ)
                wallContainer.addChild(wallEntity)

                if includeBaseboard && yMin < 0.02 && h >= baseboardH {
                    let baseboardMesh = MeshResource.generateBox(size: SIMD3<Float>(w, baseboardH, baseboardThickness))
                    let baseboard = ModelEntity(mesh: baseboardMesh, materials: [trimMaterial])
                    baseboard.position = SIMD3<Float>(cx, baseboardH / 2.0, baseboardZ)
                    wallContainer.addChild(baseboard)
                }
            }

            let halfLen = segLength / 2.0
            let rawCutouts = (openingsByWall[wallIdx] ?? []).sorted { $0.xMin < $1.xMin }
            var cursorX = -halfLen

            for cutout in rawCutouts {
                let cxMin = max(cutout.xMin, cursorX)
                let cxMax = min(cutout.xMax, halfLen)
                guard cxMax - cxMin >= 0.16 else { continue }

                if cxMin - cursorX > 0.015 {
                    addDrywallPiece(xMin: cursorX, xMax: cxMin, yMin: 0.0, yMax: segH, includeBaseboard: true)
                }
                if cutout.yMin > 0.015 {
                    addDrywallPiece(xMin: cxMin, xMax: cxMax, yMin: 0.0, yMax: cutout.yMin, includeBaseboard: true)
                }
                if segH - cutout.yMax > 0.015 {
                    addDrywallPiece(xMin: cxMin, xMax: cxMax, yMin: cutout.yMax, yMax: segH, includeBaseboard: false)
                }

                let openW = cxMax - cxMin
                let openH = cutout.yMax - cutout.yMin
                let openCenterX = (cxMin + cxMax) / 2.0
                let openCenterY = (cutout.yMin + cutout.yMax) / 2.0
                let openingEntity = buildDetailedOpeningEntity(
                    type: cutout.type,
                    width: openW,
                    height: openH,
                    wallThickness: wallThickness,
                    inwardSign: inwardSign
                )
                openingEntity.position = SIMD3<Float>(openCenterX, openCenterY, wallOffsetZ)
                wallContainer.addChild(openingEntity)

                cursorX = cxMax
            }

            if halfLen - cursorX > 0.015 {
                addDrywallPiece(xMin: cursorX, xMax: halfLen, yMin: 0.0, yMax: segH, includeBaseboard: true)
            }

            // Assign to cardinal cutaway group by dominant wall orientation so L-shaped/corner walls cut away reliably.
            let relX = midX - centerX
            let relZ = midZ - centerZ
            if abs(dx) >= abs(dz) {
                if relZ <= 0 {
                    backGroup.addChild(wallContainer)
                } else {
                    frontGroup.addChild(wallContainer)
                }
            } else {
                if relX <= 0 {
                    leftGroup.addChild(wallContainer)
                } else {
                    rightGroup.addChild(wallContainer)
                }
            }
        }

        // Render any unmatched openings cleanly using perimeter-closest cutaway grouping.
        for opening in orphanOpenings {
            let localZWorld = SIMD2<Float>(sin(opening.yaw), cos(opening.yaw))
            let toCenter = SIMD2<Float>(centerX - opening.centerX, centerZ - opening.centerZ)
            let inwardSign: Float = simd_dot(localZWorld, toCenter) >= 0 ? 1.0 : -1.0
            let entity = buildDetailedOpeningEntity(
                type: opening.type,
                width: opening.width,
                height: opening.height,
                wallThickness: wallThickness + 0.16,
                inwardSign: inwardSign
            )
            entity.position = SIMD3<Float>(opening.centerX, opening.bottomY + opening.height / 2.0, opening.centerZ)
            entity.orientation = simd_quatf(angle: opening.yaw, axis: SIMD3<Float>(0, 1, 0))

            let relX = opening.centerX - centerX
            let relZ = opening.centerZ - centerZ
            if abs(relZ) / max(roomL, 0.1) >= abs(relX) / max(roomW, 0.1) {
                if relZ <= 0 { backGroup.addChild(entity) } else { frontGroup.addChild(entity) }
            } else {
                if relX <= 0 { leftGroup.addChild(entity) } else { rightGroup.addChild(entity) }
            }
        }

        shell.addChild(backGroup)
        shell.addChild(frontGroup)
        shell.addChild(leftGroup)
        shell.addChild(rightGroup)
        return shell
    }

    // MARK: - Architectural Window, Door & Opening Assemblies

    private static func openingPart(
        _ size: SIMD3<Float>,
        at position: SIMD3<Float>,
        material: any RealityKit.Material,
        radius: Float = 0.004
    ) -> ModelEntity {
        let clamped = SIMD3<Float>(max(0.004, size.x), max(0.004, size.y), max(0.004, size.z))
        let r = min(radius, min(clamped.x, min(clamped.y, clamped.z)) * 0.45)
        let mesh = MeshResource.generateBox(size: clamped, cornerRadius: r)
        let entity = ModelEntity(mesh: mesh, materials: [material])
        entity.position = position
        return entity
    }

    private static func buildDetailedOpeningEntity(
        type: String,
        width: Float,
        height: Float,
        wallThickness: Float,
        inwardSign: Float
    ) -> Entity {
        switch type {
        case "window":
            return buildDetailedWindow(width: width, height: height, wallThickness: wallThickness, inwardSign: inwardSign)
        case "opening":
            return buildDetailedPassage(width: width, height: height, wallThickness: wallThickness)
        default:
            if width >= 1.20 {
                return buildDetailedSlidingGlassDoor(width: width, height: height, wallThickness: wallThickness)
            }
            return buildDetailedDoor(width: width, height: height, wallThickness: wallThickness, inwardSign: inwardSign)
        }
    }

    private static func buildDetailedWindow(
        width w: Float,
        height h: Float,
        wallThickness: Float,
        inwardSign: Float
    ) -> Entity {
        let window = Entity()
        window.name = "ScannedWindow"

        let frameMat = SimpleMaterial(
            color: UIColor(red: 0.16, green: 0.17, blue: 0.19, alpha: 1.0),
            roughness: 0.35,
            isMetallic: true
        )
        let sillMat = SimpleMaterial(
            color: UIColor(red: 0.96, green: 0.96, blue: 0.94, alpha: 1.0),
            roughness: 0.28,
            isMetallic: false
        )
        var glassMat = PhysicallyBasedMaterial()
        glassMat.baseColor.tint = UIColor(red: 0.48, green: 0.75, blue: 0.95, alpha: 0.42)
        glassMat.roughness = PhysicallyBasedMaterial.Roughness(floatLiteral: 0.06)
        glassMat.metallic = PhysicallyBasedMaterial.Metallic(floatLiteral: 0.15)
        glassMat.blending = .transparent(opacity: .init(floatLiteral: 0.42))

        let outerT: Float = min(0.055, min(w, h) * 0.15)
        let frameDepth = wallThickness + 0.036

        // Perimeter frame proud of both wall faces so the window stands out clearly from drywall.
        window.addChild(openingPart([w + outerT, outerT, frameDepth], at: [0, h / 2.0 - outerT / 2.0, 0], material: frameMat))
        window.addChild(openingPart([w + outerT, outerT, frameDepth], at: [0, -h / 2.0 + outerT / 2.0, 0], material: frameMat))
        window.addChild(openingPart([outerT, max(0.05, h - outerT * 2), frameDepth], at: [-w / 2.0 + outerT / 2.0, 0, 0], material: frameMat))
        window.addChild(openingPart([outerT, max(0.05, h - outerT * 2), frameDepth], at: [w / 2.0 - outerT / 2.0, 0, 0], material: frameMat))

        // Projecting interior window sill ledge
        let sillDepth = wallThickness + 0.085
        window.addChild(openingPart(
            [w + 0.12, 0.038, sillDepth],
            at: [0, -h / 2.0 - 0.014, inwardSign * 0.025],
            material: sillMat,
            radius: 0.005
        ))

        let innerW = max(0.08, w - outerT * 2)
        let innerH = max(0.08, h - outerT * 2)

        // Vertical mullions (2 dividers for wide windows, 1 center mullion otherwise)
        let mullionCount = w >= 1.65 ? 2 : 1
        let mullionDepth = wallThickness * 0.55
        for idx in 1...mullionCount {
            let mx = -innerW / 2.0 + innerW * (Float(idx) / Float(mullionCount + 1))
            window.addChild(openingPart([0.028, innerH, mullionDepth], at: [mx, 0, 0], material: frameMat, radius: 0.002))
        }

        // Horizontal transom bar for taller windows
        if h >= 0.85 {
            let transomY = -h / 2.0 + h * 0.58
            window.addChild(openingPart([innerW, 0.026, mullionDepth], at: [0, transomY, 0], material: frameMat, radius: 0.002))
        }

        // Sky-tinted translucent glazing inside the cutout aperture
        let glass = openingPart([innerW, innerH, 0.008], at: [0, 0, 0], material: glassMat, radius: 0.001)
        glass.name = "WindowGlass"
        window.addChild(glass)

        return window
    }

    private static func buildDetailedDoor(
        width w: Float,
        height h: Float,
        wallThickness: Float,
        inwardSign: Float
    ) -> Entity {
        let door = Entity()
        door.name = "ScannedDoor"

        let jambMat = SimpleMaterial(
            color: UIColor(red: 0.34, green: 0.22, blue: 0.14, alpha: 1.0),
            roughness: 0.40,
            isMetallic: false
        )
        let leafMat = SimpleMaterial(
            color: UIColor(red: 0.48, green: 0.33, blue: 0.22, alpha: 1.0),
            roughness: 0.44,
            isMetallic: false
        )
        let panelInsetMat = SimpleMaterial(
            color: UIColor(red: 0.41, green: 0.27, blue: 0.17, alpha: 1.0),
            roughness: 0.48,
            isMetallic: false
        )
        let brassMat = SimpleMaterial(
            color: UIColor(red: 0.84, green: 0.70, blue: 0.38, alpha: 1.0),
            roughness: 0.24,
            isMetallic: true
        )

        let jambT: Float = min(0.06, w * 0.12)
        let jambDepth = wallThickness + 0.036

        // Jambs + header casing proud of both wall faces
        door.addChild(openingPart([w + jambT, jambT, jambDepth], at: [0, h / 2.0 - jambT / 2.0, 0], material: jambMat))
        door.addChild(openingPart([jambT, max(0.10, h - jambT), jambDepth], at: [-w / 2.0 + jambT / 2.0, -jambT / 2.0, 0], material: jambMat))
        door.addChild(openingPart([jambT, max(0.10, h - jambT), jambDepth], at: [w / 2.0 - jambT / 2.0, -jambT / 2.0, 0], material: jambMat))

        // Threshold sill plate
        let leafW = max(0.14, w - jambT * 2)
        let leafH = max(0.14, h - jambT - 0.012)
        door.addChild(openingPart([w, 0.014, wallThickness + 0.012], at: [0, -h / 2.0 + 0.007, 0], material: jambMat, radius: 0.002))

        // Solid recessed door leaf
        let leafDepth: Float = 0.044
        let leafCenterY: Float = -jambT / 2.0 + 0.006
        door.addChild(openingPart([leafW, leafH, leafDepth], at: [0, leafCenterY, 0], material: leafMat, radius: 0.003))

        // Architectural decorative panels on both sides of the door leaf
        let panelW = max(0.08, leafW * 0.66)
        let upperPanelH = leafH * 0.34
        let lowerPanelH = leafH * 0.30
        let upperPanelY = leafCenterY + leafH * 0.21
        let lowerPanelY = leafCenterY - leafH * 0.22
        for side: Float in [-1, 1] {
            let pz = side * (leafDepth / 2.0 + 0.003)
            door.addChild(openingPart([panelW, upperPanelH, 0.008], at: [0, upperPanelY, pz], material: panelInsetMat, radius: 0.002))
            door.addChild(openingPart([panelW, lowerPanelH, 0.008], at: [0, lowerPanelY, pz], material: panelInsetMat, radius: 0.002))
        }

        // Brushed brass lever door handles + backplates on both faces
        let handleY = -h / 2.0 + min(0.98, h * 0.46)
        let handleX = leafW / 2.0 - min(0.10, leafW * 0.16)
        for side: Float in [-1, 1] {
            let plateZ = side * (leafDepth / 2.0 + 0.005)
            let stemZ = side * (leafDepth / 2.0 + 0.018)
            let leverZ = side * (leafDepth / 2.0 + 0.032)
            door.addChild(openingPart([0.032, 0.13, 0.008], at: [handleX, handleY, plateZ], material: brassMat, radius: 0.003))
            door.addChild(openingPart([0.018, 0.018, 0.024], at: [handleX, handleY + 0.015, stemZ], material: brassMat, radius: 0.004))
            door.addChild(openingPart([0.105, 0.016, 0.014], at: [handleX - 0.042, handleY + 0.015, leverZ], material: brassMat, radius: 0.004))
        }

        return door
    }

    private static func buildDetailedSlidingGlassDoor(width w: Float, height h: Float, wallThickness: Float) -> Entity {
        let door = Entity()
        door.name = "ScannedSlidingGlassDoor"

        let frameMat = SimpleMaterial(
            color: UIColor(red: 0.16, green: 0.17, blue: 0.19, alpha: 1.0),
            roughness: 0.35,
            isMetallic: true
        )
        let trackMat = SimpleMaterial(
            color: UIColor(red: 0.78, green: 0.80, blue: 0.82, alpha: 1.0),
            roughness: 0.25,
            isMetallic: true
        )
        var glassMat = PhysicallyBasedMaterial()
        glassMat.baseColor.tint = UIColor(red: 0.48, green: 0.75, blue: 0.95, alpha: 0.42)
        glassMat.roughness = PhysicallyBasedMaterial.Roughness(floatLiteral: 0.06)
        glassMat.metallic = PhysicallyBasedMaterial.Metallic(floatLiteral: 0.15)
        glassMat.blending = .transparent(opacity: .init(floatLiteral: 0.42))

        let outerT: Float = min(0.055, min(w, h) * 0.12)
        let frameDepth = wallThickness + 0.036

        // Outer charcoal perimeter frame (header + left/right jambs) & floor sill track
        door.addChild(openingPart([w + outerT, outerT, frameDepth], at: [0, h / 2.0 - outerT / 2.0, 0], material: frameMat))
        door.addChild(openingPart([outerT, max(0.10, h - outerT), frameDepth], at: [-w / 2.0 + outerT / 2.0, -outerT / 2.0, 0], material: frameMat))
        door.addChild(openingPart([outerT, max(0.10, h - outerT), frameDepth], at: [w / 2.0 - outerT / 2.0, -outerT / 2.0, 0], material: frameMat))
        door.addChild(openingPart([w, 0.018, wallThickness + 0.03], at: [0, -h / 2.0 + 0.009, 0], material: trackMat, radius: 0.002))

        // Two offset overlapping sliding glass panels
        let innerW = max(0.20, w - outerT * 2)
        let innerH = max(0.20, h - outerT - 0.018)
        let panelOverlap: Float = 0.03
        let panelW = innerW / 2.0 + panelOverlap / 2.0
        let panelCenterY: Float = -outerT / 2.0 + 0.009
        let stileT: Float = 0.04
        let sashDepth: Float = 0.026

        let panels: [(centerX: Float, offsetZ: Float)] = [
            (-innerW / 4.0 + panelOverlap / 4.0, -0.018),
            (innerW / 4.0 - panelOverlap / 4.0, 0.018)
        ]

        for panel in panels {
            door.addChild(openingPart([panelW, stileT, sashDepth], at: [panel.centerX, panelCenterY + innerH / 2.0 - stileT / 2.0, panel.offsetZ], material: frameMat, radius: 0.002))
            door.addChild(openingPart([panelW, stileT, sashDepth], at: [panel.centerX, panelCenterY - innerH / 2.0 + stileT / 2.0, panel.offsetZ], material: frameMat, radius: 0.002))
            door.addChild(openingPart([stileT, innerH, sashDepth], at: [panel.centerX - panelW / 2.0 + stileT / 2.0, panelCenterY, panel.offsetZ], material: frameMat, radius: 0.002))
            door.addChild(openingPart([stileT, innerH, sashDepth], at: [panel.centerX + panelW / 2.0 - stileT / 2.0, panelCenterY, panel.offsetZ], material: frameMat, radius: 0.002))

            let glass = openingPart(
                [max(0.05, panelW - stileT * 2), max(0.05, innerH - stileT * 2), 0.008],
                at: [panel.centerX, panelCenterY, panel.offsetZ],
                material: glassMat,
                radius: 0.001
            )
            glass.name = "SlidingDoorGlass"
            door.addChild(glass)
        }

        // Brushed aluminum vertical pull handles on both sides of the active center stile
        let handleY = -h / 2.0 + min(1.02, h * 0.46)
        let handleX: Float = 0.012
        for side: Float in [-1, 1] {
            door.addChild(openingPart(
                [0.018, 0.22, 0.016],
                at: [handleX, handleY, 0.018 + side * (sashDepth / 2.0 + 0.012)],
                material: trackMat,
                radius: 0.004
            ))
        }

        return door
    }

    private static func buildDetailedPassage(width w: Float, height h: Float, wallThickness: Float) -> Entity {
        let passage = Entity()
        passage.name = "ScannedOpening"

        let casingMat = SimpleMaterial(
            color: UIColor(red: 0.96, green: 0.96, blue: 0.95, alpha: 1.0),
            roughness: 0.30,
            isMetallic: false
        )
        let jambT: Float = min(0.05, w * 0.10)
        let jambDepth = wallThickness + 0.028

        passage.addChild(openingPart([w + jambT, jambT, jambDepth], at: [0, h / 2.0 - jambT / 2.0, 0], material: casingMat))
        passage.addChild(openingPart([jambT, max(0.10, h - jambT), jambDepth], at: [-w / 2.0 + jambT / 2.0, -jambT / 2.0, 0], material: casingMat))
        passage.addChild(openingPart([jambT, max(0.10, h - jambT), jambDepth], at: [w / 2.0 - jambT / 2.0, -jambT / 2.0, 0], material: casingMat))
        return passage
    }

    // MARK: - Scanned Polygon Floor Geometry

    /// Primary: uses Apple RoomPlan's native `floorPolygon` corners (supports concave L-shapes,
    /// stepped walls, and diagonals).
    /// Fallback: computes the 2D convex hull (Andrew's monotone chain) of all scanned wall endpoints
    /// so partial/legacy scans always cover the full interior without slicing stepped rooms in half
    /// or poking outside diagonal outer walls.
    static func floorPolygon(from snapshot: RoomPlanSnapshot) -> [SIMD2<Float>] {
        if snapshot.floorPolygon.count >= 3 {
            let raw = snapshot.floorPolygon.map { SIMD2<Float>($0.x, $0.z) }
            let cleaned = deduplicatePolygon(raw)
            if cleaned.count >= 3, polygonArea(cleaned) > 0.05 {
                return ensureCCW(cleaned)
            }
        }

        let wallPoints = snapshot.wallSegments.flatMap { seg in
            [SIMD2<Float>(seg.startX, seg.startZ), SIMD2<Float>(seg.endX, seg.endZ)]
        }
        let hull = convexHull(wallPoints)
        return hull.count >= 3 ? ensureCCW(hull) : []
    }

    private static func deduplicatePolygon(_ points: [SIMD2<Float>]) -> [SIMD2<Float>] {
        var cleaned: [SIMD2<Float>] = []
        cleaned.reserveCapacity(points.count)
        for pt in points {
            if let last = cleaned.last, simd_distance(last, pt) < 0.02 { continue }
            cleaned.append(pt)
        }
        if cleaned.count >= 2, simd_distance(cleaned[0], cleaned[cleaned.count - 1]) < 0.02 {
            cleaned.removeLast()
        }
        return cleaned
    }

    private static func ensureCCW(_ polygon: [SIMD2<Float>]) -> [SIMD2<Float>] {
        var pts = polygon
        if signedPolygonArea(pts) < 0 {
            pts.reverse()
        }
        return pts
    }

    /// 2D Convex Hull via Andrew's Monotone Chain (returns CCW vertices).
    static func convexHull(_ points: [SIMD2<Float>]) -> [SIMD2<Float>] {
        guard points.count >= 3 else { return points }
        let sorted = points.sorted { a, b in
            if abs(a.x - b.x) > 1e-4 { return a.x < b.x }
            return a.y < b.y
        }
        var unique: [SIMD2<Float>] = []
        for pt in sorted {
            if let last = unique.last, simd_distance(last, pt) < 0.01 { continue }
            unique.append(pt)
        }
        guard unique.count >= 3 else { return unique }

        func cross(_ o: SIMD2<Float>, _ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float {
            (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
        }

        var lower: [SIMD2<Float>] = []
        for p in unique {
            while lower.count >= 2 && cross(lower[lower.count - 2], lower[lower.count - 1], p) <= 1e-5 {
                lower.removeLast()
            }
            lower.append(p)
        }

        var upper: [SIMD2<Float>] = []
        for p in unique.reversed() {
            while upper.count >= 2 && cross(upper[upper.count - 2], upper[upper.count - 1], p) <= 1e-5 {
                upper.removeLast()
            }
            upper.append(p)
        }

        lower.removeLast()
        upper.removeLast()
        return lower + upper
    }

    private static func signedPolygonArea(_ polygon: [SIMD2<Float>]) -> Float {
        guard polygon.count >= 3 else { return 0 }
        var area: Float = 0
        for i in 0..<polygon.count {
            let a = polygon[i]
            let b = polygon[(i + 1) % polygon.count]
            area += (a.x * b.y - b.x * a.y)
        }
        return area * 0.5
    }

    static func polygonArea(_ polygon: [SIMD2<Float>]) -> Float {
        abs(signedPolygonArea(polygon))
    }

    /// Ear-clipping triangulation for any simple CCW 2D polygon (both concave RoomPlan floors and convex hulls).
    static func triangulatePolygon(_ polygon: [SIMD2<Float>]) -> [UInt32] {
        let n = polygon.count
        guard n >= 3 else { return [] }
        if n == 3 { return [0, 1, 2] }

        var indices = Array(0..<n)
        var triangles: [UInt32] = []
        triangles.reserveCapacity((n - 2) * 3)

        func cross2D(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>) -> Float {
            (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
        }

        func pointInTriangle(_ p: SIMD2<Float>, _ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>) -> Bool {
            let c1 = cross2D(a, b, p)
            let c2 = cross2D(b, c, p)
            let c3 = cross2D(c, a, p)
            return c1 >= -1e-5 && c2 >= -1e-5 && c3 >= -1e-5
        }

        var guardCounter = 0
        let maxIterations = n * n

        while indices.count > 3 && guardCounter < maxIterations {
            guardCounter += 1
            var earFound = false
            let count = indices.count

            for i in 0..<count {
                let prevIdx = indices[(i + count - 1) % count]
                let currIdx = indices[i]
                let nextIdx = indices[(i + 1) % count]

                let a = polygon[prevIdx]
                let b = polygon[currIdx]
                let c = polygon[nextIdx]

                guard cross2D(a, b, c) > 1e-6 else { continue }

                var containsOther = false
                for j in 0..<count {
                    let testIdx = indices[j]
                    if testIdx == prevIdx || testIdx == currIdx || testIdx == nextIdx { continue }
                    if pointInTriangle(polygon[testIdx], a, b, c) {
                        containsOther = true
                        break
                    }
                }

                if !containsOther {
                    triangles.append(UInt32(prevIdx))
                    triangles.append(UInt32(currIdx))
                    triangles.append(UInt32(nextIdx))
                    indices.remove(at: i)
                    earFound = true
                    break
                }
            }

            if !earFound { break }
        }

        if indices.count == 3 {
            triangles.append(UInt32(indices[0]))
            triangles.append(UInt32(indices[1]))
            triangles.append(UInt32(indices[2]))
        } else if triangles.isEmpty {
            for i in 1..<(n - 1) {
                triangles.append(0)
                triangles.append(UInt32(i))
                triangles.append(UInt32(i + 1))
            }
        }
        return triangles
    }

    private static func buildPolygonSlabMesh(
        polygon: [SIMD2<Float>],
        thickness: Float,
        topY: Float
    ) -> MeshResource? {
        guard polygon.count >= 3 else { return nil }
        let tris = triangulatePolygon(polygon)
        guard tris.count >= 3 else { return nil }

        let bottomY = topY - thickness
        let count = polygon.count

        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []

        // Top face vertices [0 ..< count]
        for pt in polygon {
            positions.append(SIMD3<Float>(pt.x, topY, pt.y))
            normals.append(SIMD3<Float>(0, 1, 0))
        }
        // In right-handed Y-up, CCW in (x, z) has +Y normal when wound (a, c, b)
        for i in stride(from: 0, to: tris.count, by: 3) {
            indices.append(tris[i])
            indices.append(tris[i + 2])
            indices.append(tris[i + 1])
        }

        // Bottom face vertices [count ..< 2*count]
        let bottomOffset = UInt32(count)
        for pt in polygon {
            positions.append(SIMD3<Float>(pt.x, bottomY, pt.y))
            normals.append(SIMD3<Float>(0, -1, 0))
        }
        for i in stride(from: 0, to: tris.count, by: 3) {
            indices.append(bottomOffset + tris[i])
            indices.append(bottomOffset + tris[i + 1])
            indices.append(bottomOffset + tris[i + 2])
        }

        // Perimeter side skirt quads
        for i in 0..<count {
            let a = polygon[i]
            let b = polygon[(i + 1) % count]
            let edge = b - a
            let len = simd_length(edge)
            guard len > 1e-4 else { continue }
            let outward = SIMD3<Float>(edge.y / len, 0, -edge.x / len)
            let base = UInt32(positions.count)

            positions.append(SIMD3<Float>(a.x, topY, a.y))
            positions.append(SIMD3<Float>(b.x, topY, b.y))
            positions.append(SIMD3<Float>(b.x, bottomY, b.y))
            positions.append(SIMD3<Float>(a.x, bottomY, a.y))
            normals.append(contentsOf: [outward, outward, outward, outward])

            indices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
        }

        var descriptor = MeshDescriptor(name: "ScannedPolygonSlab")
        descriptor.positions = MeshBuffer(positions)
        descriptor.normals = MeshBuffer(normals)
        descriptor.primitives = .triangles(indices)
        return try? MeshResource.generate(from: [descriptor])
    }

    /// Shared ceiling geometry; viewports may use it as a visually cutaway shadow occluder.
    public static func buildCeiling(width: Double, length: Double, height: Double) -> ModelEntity {
        let roomW = Float(width)
        let roomL = Float(length)
        let roomH = Float(height)
        let ceilingMesh = MeshResource.generateBox(
            size: SIMD3<Float>(roomW, 0.02, roomL),
            cornerRadius: 0.005
        )
        let ceilingMaterial = SimpleMaterial(
            color: UIColor(red: 0.96, green: 0.96, blue: 0.95, alpha: 1.0),
            roughness: 0.90,
            isMetallic: false
        )
        let ceilingEntity = ModelEntity(mesh: ceilingMesh, materials: [ceilingMaterial])
        ceilingEntity.name = "Ceiling"
        ceilingEntity.position = SIMD3<Float>(0, roomH + 0.01, 0)
        return ceilingEntity
    }

    /// Value-based entry point for immutable viewport snapshots.
    public static func buildShell(width: Double, length: Double, height: Double,
                                  includeCeiling: Bool = false) -> Entity {
        let shell = Entity()
        shell.name = "RoomShell"

        let roomW = Float(width)
        let roomL = Float(length)
        let roomH = Float(height)
        let wallThickness: Float = 0.12
        let halfW = roomW / 2.0
        let halfL = roomL / 2.0

        // Floor Plane (Warm Natural Oak)
        let floorMesh = MeshResource.generateBox(
            size: SIMD3<Float>(roomW, 0.02, roomL),
            cornerRadius: 0.005
        )
        let floorMaterial = SimpleMaterial(
            color: UIColor(red: 0.78, green: 0.64, blue: 0.48, alpha: 1.0),
            roughness: 0.45,
            isMetallic: false
        )
        let floorEntity = ModelEntity(mesh: floorMesh, materials: [floorMaterial])
        floorEntity.name = "Floor"
        floorEntity.position = SIMD3<Float>(0, -0.01, 0)
        shell.addChild(floorEntity)

        // Architectural Drywall & Trim Materials
        let wallMaterial = SimpleMaterial(
            color: UIColor(red: 0.94, green: 0.93, blue: 0.91, alpha: 1.0),
            roughness: 0.85,
            isMetallic: false
        )
        let trimMaterial = SimpleMaterial(
            color: UIColor(red: 0.96, green: 0.96, blue: 0.95, alpha: 1.0),
            roughness: 0.25,
            isMetallic: false
        )
        let windowFrameMaterial = SimpleMaterial(
            color: UIColor(red: 0.22, green: 0.22, blue: 0.24, alpha: 1.0),
            roughness: 0.35,
            isMetallic: true
        )
        var glassMaterial = PhysicallyBasedMaterial()
        glassMaterial.baseColor.tint = UIColor(red: 0.85, green: 0.92, blue: 0.98, alpha: 0.25)
        glassMaterial.roughness = PhysicallyBasedMaterial.Roughness(floatLiteral: 0.05)
        glassMaterial.metallic = PhysicallyBasedMaterial.Metallic(floatLiteral: 0.1)
        glassMaterial.blending = .transparent(opacity: .init(floatLiteral: 0.25))

        let baseboardH: Float = 0.08
        let baseboardThickness: Float = 0.015

        // Optional Dynamic Ceiling Plane
        if includeCeiling {
            shell.addChild(buildCeiling(width: width, length: length, height: height))
        }

        // 1. Back Wall Group (Window Aperture + Baseboard)
        let backWallGroup = Entity()
        backWallGroup.name = "BackWallGroup"

        let windowW: Float = min(1.8, roomW * 0.40)
        let windowH: Float = 1.30
        let sillH: Float = 0.85
        let headerH = roomH - (sillH + windowH)
        let sideW = (roomW - windowW) / 2.0
        let backWallZ = -halfL - (wallThickness / 2.0)

        let backLeftMesh = MeshResource.generateBox(size: SIMD3<Float>(sideW, roomH, wallThickness))
        let backLeft = ModelEntity(mesh: backLeftMesh, materials: [wallMaterial])
        backLeft.position = SIMD3<Float>(-halfW + (sideW / 2.0), roomH / 2.0, backWallZ)
        backWallGroup.addChild(backLeft)

        let backRightMesh = MeshResource.generateBox(size: SIMD3<Float>(sideW, roomH, wallThickness))
        let backRight = ModelEntity(mesh: backRightMesh, materials: [wallMaterial])
        backRight.position = SIMD3<Float>(halfW - (sideW / 2.0), roomH / 2.0, backWallZ)
        backWallGroup.addChild(backRight)

        let backSillMesh = MeshResource.generateBox(size: SIMD3<Float>(windowW, sillH, wallThickness))
        let backSill = ModelEntity(mesh: backSillMesh, materials: [wallMaterial])
        backSill.position = SIMD3<Float>(0, sillH / 2.0, backWallZ)
        backWallGroup.addChild(backSill)

        let backHeaderMesh = MeshResource.generateBox(size: SIMD3<Float>(windowW, headerH, wallThickness))
        let backHeader = ModelEntity(mesh: backHeaderMesh, materials: [wallMaterial])
        backHeader.position = SIMD3<Float>(0, roomH - (headerH / 2.0), backWallZ)
        backWallGroup.addChild(backHeader)

        let sillLedgeMesh = MeshResource.generateBox(
            size: SIMD3<Float>(windowW + 0.10, 0.035, wallThickness + 0.08),
            cornerRadius: 0.005
        )
        let sillLedge = ModelEntity(mesh: sillLedgeMesh, materials: [trimMaterial])
        sillLedge.position = SIMD3<Float>(0, sillH + 0.0175, backWallZ + 0.02)
        backWallGroup.addChild(sillLedge)

        // Window Glass Pane (PhysicallyBased Transparent)
        let glassMesh = MeshResource.generateBox(
            size: SIMD3<Float>(windowW, windowH, 0.005),
            cornerRadius: 0.002
        )
        let glass = ModelEntity(mesh: glassMesh, materials: [glassMaterial])
        glass.position = SIMD3<Float>(0, sillH + (windowH / 2.0), backWallZ)
        backWallGroup.addChild(glass)

        // Architectural Hollow Frame Casing (Perimeter Border + Grid Mullions)
        let frameCasing = Entity()
        frameCasing.name = "WindowFrameCasing"
        let casingThickness: Float = 0.04
        let casingDepth: Float = 0.03

        // Top Frame
        let topFrameMesh = MeshResource.generateBox(size: SIMD3<Float>(windowW + casingThickness * 2, casingThickness, casingDepth))
        let topFrame = ModelEntity(mesh: topFrameMesh, materials: [windowFrameMaterial])
        topFrame.position = SIMD3<Float>(0, sillH + windowH + (casingThickness / 2.0), backWallZ)
        frameCasing.addChild(topFrame)

        // Bottom Frame
        let bottomFrameMesh = MeshResource.generateBox(size: SIMD3<Float>(windowW + casingThickness * 2, casingThickness, casingDepth))
        let bottomFrame = ModelEntity(mesh: bottomFrameMesh, materials: [windowFrameMaterial])
        bottomFrame.position = SIMD3<Float>(0, sillH - (casingThickness / 2.0), backWallZ)
        frameCasing.addChild(bottomFrame)

        // Left Frame
        let leftFrameMesh = MeshResource.generateBox(size: SIMD3<Float>(casingThickness, windowH, casingDepth))
        let leftFrame = ModelEntity(mesh: leftFrameMesh, materials: [windowFrameMaterial])
        leftFrame.position = SIMD3<Float>(-(windowW / 2.0) - (casingThickness / 2.0), sillH + (windowH / 2.0), backWallZ)
        frameCasing.addChild(leftFrame)

        // Right Frame
        let rightFrameMesh = MeshResource.generateBox(size: SIMD3<Float>(casingThickness, windowH, casingDepth))
        let rightFrame = ModelEntity(mesh: rightFrameMesh, materials: [windowFrameMaterial])
        rightFrame.position = SIMD3<Float>((windowW / 2.0) + (casingThickness / 2.0), sillH + (windowH / 2.0), backWallZ)
        frameCasing.addChild(rightFrame)

        // Vertical Center Mullion
        let vertMullionMesh = MeshResource.generateBox(size: SIMD3<Float>(0.025, windowH, casingDepth * 0.8))
        let vertMullion = ModelEntity(mesh: vertMullionMesh, materials: [windowFrameMaterial])
        vertMullion.position = SIMD3<Float>(0, sillH + (windowH / 2.0), backWallZ)
        frameCasing.addChild(vertMullion)

        // Horizontal Center Transom
        let horizMullionMesh = MeshResource.generateBox(size: SIMD3<Float>(windowW, 0.025, casingDepth * 0.8))
        let horizMullion = ModelEntity(mesh: horizMullionMesh, materials: [windowFrameMaterial])
        horizMullion.position = SIMD3<Float>(0, sillH + (windowH / 2.0), backWallZ)
        frameCasing.addChild(horizMullion)

        backWallGroup.addChild(frameCasing)

        let backBaseboardLeftMesh = MeshResource.generateBox(size: SIMD3<Float>(sideW, baseboardH, baseboardThickness))
        let backBaseboardLeft = ModelEntity(mesh: backBaseboardLeftMesh, materials: [trimMaterial])
        backBaseboardLeft.position = SIMD3<Float>(-halfW + (sideW / 2.0), baseboardH / 2.0, -halfL + (baseboardThickness / 2.0))
        backWallGroup.addChild(backBaseboardLeft)

        let backBaseboardRightMesh = MeshResource.generateBox(size: SIMD3<Float>(sideW, baseboardH, baseboardThickness))
        let backBaseboardRight = ModelEntity(mesh: backBaseboardRightMesh, materials: [trimMaterial])
        backBaseboardRight.position = SIMD3<Float>(halfW - (sideW / 2.0), baseboardH / 2.0, -halfL + (baseboardThickness / 2.0))
        backWallGroup.addChild(backBaseboardRight)

        shell.addChild(backWallGroup)

        // 2. Left Wall Group (Full Solid Drywall + Baseboard)
        let leftWallGroup = Entity()
        leftWallGroup.name = "LeftWallGroup"

        let leftWallMesh = MeshResource.generateBox(size: SIMD3<Float>(wallThickness, roomH, roomL))
        let leftWall = ModelEntity(mesh: leftWallMesh, materials: [wallMaterial])
        leftWall.position = SIMD3<Float>(-halfW - (wallThickness / 2.0), roomH / 2.0, 0)
        leftWallGroup.addChild(leftWall)

        let leftBaseboardMesh = MeshResource.generateBox(size: SIMD3<Float>(baseboardThickness, baseboardH, roomL))
        let leftBaseboard = ModelEntity(mesh: leftBaseboardMesh, materials: [trimMaterial])
        leftBaseboard.position = SIMD3<Float>(-halfW + (baseboardThickness / 2.0), baseboardH / 2.0, 0)
        leftWallGroup.addChild(leftBaseboard)

        shell.addChild(leftWallGroup)

        // 3. Right Wall Group (Full Solid Drywall + Baseboard)
        let rightWallGroup = Entity()
        rightWallGroup.name = "RightWallGroup"

        let rightWallMesh = MeshResource.generateBox(size: SIMD3<Float>(wallThickness, roomH, roomL))
        let rightWall = ModelEntity(mesh: rightWallMesh, materials: [wallMaterial])
        rightWall.position = SIMD3<Float>(halfW + (wallThickness / 2.0), roomH / 2.0, 0)
        rightWallGroup.addChild(rightWall)

        let rightBaseboardMesh = MeshResource.generateBox(size: SIMD3<Float>(baseboardThickness, baseboardH, roomL))
        let rightBaseboard = ModelEntity(mesh: rightBaseboardMesh, materials: [trimMaterial])
        rightBaseboard.position = SIMD3<Float>(halfW - (baseboardThickness / 2.0), baseboardH / 2.0, 0)
        rightWallGroup.addChild(rightBaseboard)

        shell.addChild(rightWallGroup)

        // 4. Front Wall Group (Door Opening with Cutaway Geometry)
        let frontWallGroup = Entity()
        frontWallGroup.name = "FrontWallGroup"

        let doorW: Float = 0.90
        let doorH: Float = min(2.10, roomH - 0.20)
        let doorCenterX: Float = -halfW * 0.35
        let doorMinX = doorCenterX - (doorW / 2.0)
        let doorMaxX = doorCenterX + (doorW / 2.0)
        let frontWallZ = halfL + (wallThickness / 2.0)

        let frontLeftW = doorMinX - (-halfW)
        if frontLeftW > 0.05 {
            let frontLeftMesh = MeshResource.generateBox(size: SIMD3<Float>(frontLeftW, roomH, wallThickness))
            let frontLeft = ModelEntity(mesh: frontLeftMesh, materials: [wallMaterial])
            frontLeft.position = SIMD3<Float>(-halfW + (frontLeftW / 2.0), roomH / 2.0, frontWallZ)
            frontWallGroup.addChild(frontLeft)

            let frontBaseboardLeftMesh = MeshResource.generateBox(size: SIMD3<Float>(frontLeftW, baseboardH, baseboardThickness))
            let frontBaseboardLeft = ModelEntity(mesh: frontBaseboardLeftMesh, materials: [trimMaterial])
            frontBaseboardLeft.position = SIMD3<Float>(-halfW + (frontLeftW / 2.0), baseboardH / 2.0, halfL - (baseboardThickness / 2.0))
            frontWallGroup.addChild(frontBaseboardLeft)
        }

        let frontRightW = halfW - doorMaxX
        if frontRightW > 0.05 {
            let frontRightMesh = MeshResource.generateBox(size: SIMD3<Float>(frontRightW, roomH, wallThickness))
            let frontRight = ModelEntity(mesh: frontRightMesh, materials: [wallMaterial])
            frontRight.position = SIMD3<Float>(doorMaxX + (frontRightW / 2.0), roomH / 2.0, frontWallZ)
            frontWallGroup.addChild(frontRight)

            let frontBaseboardRightMesh = MeshResource.generateBox(size: SIMD3<Float>(frontRightW, baseboardH, baseboardThickness))
            let frontBaseboardRight = ModelEntity(mesh: frontBaseboardRightMesh, materials: [trimMaterial])
            frontBaseboardRight.position = SIMD3<Float>(doorMaxX + (frontRightW / 2.0), baseboardH / 2.0, halfL - (baseboardThickness / 2.0))
            frontWallGroup.addChild(frontBaseboardRight)
        }

        let doorHeaderH = roomH - doorH
        let doorHeaderMesh = MeshResource.generateBox(size: SIMD3<Float>(doorW, doorHeaderH, wallThickness))
        let doorHeader = ModelEntity(mesh: doorHeaderMesh, materials: [wallMaterial])
        doorHeader.position = SIMD3<Float>(doorCenterX, doorH + (doorHeaderH / 2.0), frontWallZ)
        frontWallGroup.addChild(doorHeader)

        let doorEntity = buildDetailedDoor(width: doorW, height: doorH, wallThickness: wallThickness, inwardSign: -1.0)
        doorEntity.position = SIMD3<Float>(doorCenterX, doorH / 2.0, frontWallZ)
        frontWallGroup.addChild(doorEntity)

        shell.addChild(frontWallGroup)

        return shell
    }
}
