import Foundation
import SwiftData
import Testing
import simd
@testable import Alcove

@Suite("RoomScan & Capture Mapper Tests") @MainActor
struct RoomScanTests {

    @Test func mapperProducesDualLayoutRoomWithMatchedFurniture() {
        let walls = [
            ScannedWallPayload(position: [0, 1.3, -2.0], dimensions: [4.5, 2.6, 0.1], rotationYaw: 0),
            ScannedWallPayload(position: [0, 1.3, 2.0], dimensions: [4.5, 2.6, 0.1], rotationYaw: .pi),
            ScannedWallPayload(position: [2.25, 1.3, 0], dimensions: [4.0, 2.6, 0.1], rotationYaw: .pi / 2),
            ScannedWallPayload(position: [-2.25, 1.3, 0], dimensions: [4.0, 2.6, 0.1], rotationYaw: -.pi / 2)
        ]
        let objects = [
            ScannedObjectPayload(rawCategory: "bed", position: [-1.0, 0.4, -0.8], dimensions: [1.6, 0.85, 2.0], rotationYaw: 0),
            ScannedObjectPayload(rawCategory: "table", position: [1.2, 0.38, -1.2], dimensions: [1.3, 0.75, 0.7], rotationYaw: 0),
            ScannedObjectPayload(rawCategory: "chair", position: [1.1, 0.45, -0.7], dimensions: [0.55, 0.85, 0.55], rotationYaw: 0.2),
            ScannedObjectPayload(rawCategory: "chair", position: [1.4, 0.45, -0.7], dimensions: [0.55, 0.85, 0.55], rotationYaw: -0.2)
        ]
        let payload = CapturedRoomPayload(
            roomLength: 4.0,
            roomWidth: 4.5,
            roomHeight: 2.6,
            floorLevel: 0.0,
            walls: walls,
            openings: [
                ScannedOpeningPayload(type: "window", position: [0.0, 1.4, -2.0], dimensions: [1.4, 1.1, 0.1], rotationYaw: 0)
            ],
            objects: objects
        )

        let room = RoomCaptureMapper().mapToRoom(payload: payload, roomName: "Scanned Bedroom")
        #expect(room.name == "Scanned Bedroom")
        #expect(room.baselineLayout?.isBaseline == true)
        #expect(room.workingLayout?.isBaseline == false)
        // 1:1 preservation: nearby chairs and tables are not merged or moved
        #expect(room.baselineLayout?.furnitures.count == 4)
        #expect(room.workingLayout?.furnitures.count == 4)
        #expect(room.workingLayout?.furnitures.contains(where: { $0.category == .bed }) == true)
        #expect(room.workingLayout?.furnitures.contains(where: { $0.category == .table }) == true)
        #expect(room.workingLayout?.furnitures.filter { $0.category == .seating }.count == 2)
        #expect(room.planSnapshot?.wallSegments.count == 4)
        #expect(room.planSnapshot?.openings.count == 1)

        let shell = ProceduralRoomShellBuilder.buildShell(for: room)
        #expect(shell.findEntity(named: "BackWallGroup") != nil)
    }

    @Test func viewModelValidatesCornerWallsAndProcessesPayload() throws {
        let container = try ModelContainer.createInMemoryContainer()
        let vm = RoomScanViewModel()

        // Invalid: only 1 wall
        let singleWallPayload = CapturedRoomPayload(
            roomLength: 4.0,
            roomWidth: 4.0,
            roomHeight: 2.6,
            walls: [ScannedWallPayload(position: [0, 1.3, -2.0], dimensions: [4.0, 2.6, 0.1], rotationYaw: 0)],
            openings: [],
            objects: []
        )
        #expect(vm.isValidScan(payload: singleWallPayload) == false)
        let failedRoom = vm.processPayload(singleWallPayload, modelContext: container.mainContext)
        #expect(failedRoom == nil)
        if case .error = vm.state {
            // Expected
        } else {
            Issue.record("Expected .error state for single-wall scan")
        }

        // Valid: 2+ corner walls
        let validPayload = CapturedRoomPayload(
            roomLength: 4.0,
            roomWidth: 4.0,
            roomHeight: 2.6,
            walls: [
                ScannedWallPayload(position: [0, 1.3, -2.0], dimensions: [4.0, 2.6, 0.1], rotationYaw: 0),
                ScannedWallPayload(position: [2.0, 1.3, 0], dimensions: [4.0, 2.6, 0.1], rotationYaw: .pi / 2)
            ],
            openings: [],
            objects: [
                ScannedObjectPayload(rawCategory: "sofa", position: [0.0, 0.4, 0.0], dimensions: [2.0, 0.8, 0.9], rotationYaw: 0)
            ]
        )
        #expect(vm.isValidScan(payload: validPayload) == true)
        let saved = vm.processPayload(validPayload, modelContext: container.mainContext, roomName: "Test Scan")
        #expect(saved != nil)
        #expect(vm.state == .completed(roomId: saved!.id))
    }

    @Test func confirmationAlertAndCancelStateTransitions() {
        let vm = RoomScanViewModel()
        vm.state = .scanning
        vm.requestFinishScanning()
        #expect(vm.isShowingConfirmationAlert == true)

        vm.dismissConfirmationAlert()
        #expect(vm.isShowingConfirmationAlert == false)
        #expect(vm.state == .scanning)

        vm.requestFinishScanning()
        vm.confirmFinishScanning()
        #expect(vm.isShowingConfirmationAlert == false)
        #expect(vm.state == .processing)

        vm.cancelScanning()
        #expect(vm.isCancelled == true)
        #expect(vm.state == .cancelled)
    }

    @Test func mapperAlignsLongestWallWithWidthAndPreservesExactPosition() {
        let walls = [
            ScannedWallPayload(position: [0, 1.3, -1.75], dimensions: [5.5, 2.6, 0.1], rotationYaw: 0),
            ScannedWallPayload(position: [0, 1.3, 1.75], dimensions: [5.5, 2.6, 0.1], rotationYaw: .pi),
            ScannedWallPayload(position: [2.75, 1.3, 0], dimensions: [3.5, 2.6, 0.1], rotationYaw: .pi / 2),
            ScannedWallPayload(position: [-2.75, 1.3, 0], dimensions: [3.5, 2.6, 0.1], rotationYaw: -.pi / 2)
        ]
        let objects = [
            ScannedObjectPayload(rawCategory: "sofa", position: [2.5, 0.4, 1.5], dimensions: [2.0, 0.8, 0.9], rotationYaw: 0)
        ]
        let payload = CapturedRoomPayload(
            roomLength: 3.5,
            roomWidth: 5.5,
            roomHeight: 2.6,
            floorLevel: 0.0,
            walls: walls,
            openings: [],
            objects: objects
        )

        let room = RoomCaptureMapper().mapToRoom(payload: payload, roomName: "Exact Scan")
        #expect(abs(room.dimensionsWidth - 5.5) < 0.01)
        #expect(abs(room.dimensionsLength - 3.5) < 0.01)

        let sofa = room.workingLayout?.furnitures.first
        #expect(sofa != nil)
        if let sofa {
            #expect(abs(sofa.positionX - 2.5) < 0.01)
            #expect(abs(sofa.positionZ - 1.5) < 0.01)
        }
    }

    @Test func roomPlanFloorPolygonSupportsConcaveLShapeAndFallsBackToConvexHull() {
        // 1. Primary path: native RoomPlan L-shaped floor corners (4x4 bounding box minus 2x2 cutout = 12 m^2)
        let walls = [
            ScannedWallPayload(position: [0, 1.3, -2], dimensions: [4.0, 2.6, 0.1], rotationYaw: 0),
            ScannedWallPayload(position: [-2, 1.3, 0], dimensions: [4.0, 2.6, 0.1], rotationYaw: -.pi / 2)
        ]
        let lFloorCorners: [SIMD2<Float>] = [
            [-2, -2], [2, -2], [2, 0], [0, 0], [0, 2], [-2, 2]
        ]
        let lSnapshot = RoomPlanSnapshot(
            walls: walls,
            openings: [],
            floorPolygonWorldPoints: lFloorCorners
        )
        let lPoly = ProceduralRoomShellBuilder.floorPolygon(from: lSnapshot)
        #expect(lPoly.count == 6)
        #expect(abs(ProceduralRoomShellBuilder.polygonArea(lPoly) - 12.0) < 0.05)

        let lTris = ProceduralRoomShellBuilder.triangulatePolygon(lPoly)
        #expect(lTris.count == 12) // 6 vertices -> 4 triangles -> 12 indices

        let lShell = ProceduralRoomShellBuilder.buildShell(
            width: 4.0,
            length: 4.0,
            height: 2.6,
            planSnapshot: lSnapshot
        )
        #expect(lShell.findEntity(named: "Floor") != nil)

        // 2. Fallback path: stepped/diagonal wall scan with empty floorPolygon -> convex hull covers full interior
        let steppedWalls = [
            ScannedWallPayload(position: [1.0, 1.3, -2.5], dimensions: [3.0, 2.6, 0.1], rotationYaw: 0),
            ScannedWallPayload(position: [-1.5, 1.3, -1.5], dimensions: [hypot(2.0, 2.0), 2.6, 0.1], rotationYaw: .pi / 4),
            ScannedWallPayload(position: [-2.5, 1.3, 1.0], dimensions: [3.0, 2.6, 0.1], rotationYaw: .pi / 2)
        ]
        let fallbackSnapshot = RoomPlanSnapshot(walls: steppedWalls, openings: [])
        let hullPoly = ProceduralRoomShellBuilder.floorPolygon(from: fallbackSnapshot)
        #expect(hullPoly.count == 4) // 4 hull vertices covering the full interior without poking past the diagonal
        #expect(ProceduralRoomShellBuilder.polygonArea(hullPoly) > 10.0)
    }

    @Test func mapperClassifiesScannedObjectsIntoNewFurnitureModels() {
        let walls = [
            ScannedWallPayload(position: [0, 1.3, -2.0], dimensions: [4.5, 2.6, 0.1], rotationYaw: 0),
            ScannedWallPayload(position: [0, 1.3, 2.0], dimensions: [4.5, 2.6, 0.1], rotationYaw: .pi),
            ScannedWallPayload(position: [2.25, 1.3, 0], dimensions: [4.0, 2.6, 0.1], rotationYaw: .pi / 2),
            ScannedWallPayload(position: [-2.25, 1.3, 0], dimensions: [4.0, 2.6, 0.1], rotationYaw: -.pi / 2)
        ]
        let objects = [
            ScannedObjectPayload(rawCategory: "refrigerator", position: [1.0, 0.9, 1.0], dimensions: [0.75, 1.8, 0.7], rotationYaw: 0),
            ScannedObjectPayload(rawCategory: "television", position: [0.0, 0.5, -1.5], dimensions: [1.4, 0.9, 0.4], rotationYaw: 0),
            ScannedObjectPayload(rawCategory: "sofa", position: [0.0, 0.4, 0.0], dimensions: [0.9, 0.8, 0.9], rotationYaw: 0),
            ScannedObjectPayload(rawCategory: "sofa", position: [0.0, 0.4, 0.5], dimensions: [1.6, 0.8, 0.9], rotationYaw: 0),
            ScannedObjectPayload(rawCategory: "sofa", position: [0.0, 0.4, 1.0], dimensions: [2.2, 0.8, 0.9], rotationYaw: 0),
            ScannedObjectPayload(rawCategory: "table", position: [-1.0, 0.2, 0.0], dimensions: [1.1, 0.4, 0.6], rotationYaw: 0),
            ScannedObjectPayload(rawCategory: "storage", position: [-1.5, 0.9, 1.0], dimensions: [0.9, 1.8, 0.35], rotationYaw: 0)
        ]
        let payload = CapturedRoomPayload(
            roomLength: 4.0, roomWidth: 4.5, roomHeight: 2.6, floorLevel: 0.0,
            walls: walls, openings: [], objects: objects
        )
        let room = RoomCaptureMapper().mapToRoom(payload: payload)
        let names = room.workingLayout?.furnitures.map(\.name) ?? []
        #expect(names.contains("Fridge"))
        #expect(names.contains("TV Stand"))
        #expect(names.contains("Armchair"))
        #expect(names.contains("2-Seater Sofa"))
        #expect(names.contains("3-Seater Sofa"))
        #expect(names.contains("Coffee Table"))
        #expect(names.contains("Bookshelf"))
    }

    @Test func mapperPreservesAllNativeScannedObjectsIncludingLShapedTablesAndTuckedChairs() {
        let walls = [
            ScannedWallPayload(position: [0, 1.3, -2.0], dimensions: [5.0, 2.6, 0.1], rotationYaw: 0),
            ScannedWallPayload(position: [0, 1.3, 2.0], dimensions: [5.0, 2.6, 0.1], rotationYaw: .pi),
            ScannedWallPayload(position: [2.5, 1.3, 0], dimensions: [4.0, 2.6, 0.1], rotationYaw: .pi / 2),
            ScannedWallPayload(position: [-2.5, 1.3, 0], dimensions: [4.0, 2.6, 0.1], rotationYaw: -.pi / 2)
        ]
        // RoomPlan objects are mapped 1:1 (L-shaped tables, overlapping tucked chair, and low-confidence storage).
        let objects = [
            ScannedObjectPayload(rawCategory: "table", position: [-1.0, 0.38, -1.4], dimensions: [1.6, 0.76, 0.75], rotationYaw: 0, confidence: .high),
            ScannedObjectPayload(rawCategory: "table", position: [-1.55, 0.38, -0.5], dimensions: [0.75, 0.76, 1.4], rotationYaw: 0, confidence: .high),
            ScannedObjectPayload(rawCategory: "chair", position: [-1.0, 0.45, -1.2], dimensions: [0.6, 0.9, 0.6], rotationYaw: 0, confidence: .low),
            ScannedObjectPayload(rawCategory: "storage", position: [1.6, 0.42, 1.4], dimensions: [1.2, 0.84, 0.5], rotationYaw: .pi, confidence: .low)
        ]
        let payload = CapturedRoomPayload(
            roomLength: 4.0, roomWidth: 5.0, roomHeight: 2.6, floorLevel: 0.0,
            walls: walls, openings: [], objects: objects
        )

        let room = RoomCaptureMapper().mapToRoom(payload: payload, roomName: "Native L-Shaped Scan")
        let items = room.workingLayout?.furnitures ?? []
        #expect(items.count == 4)
        #expect(items.filter { $0.category == .table }.count == 2)
        #expect(items.filter { $0.category == .seating }.count == 1)
        #expect(items.contains { $0.name == "Low Dresser" })
    }

    @Test func scannedShellCutsWallOpeningsAndBuildsDetailedWindowAndDoor() {
        let backWallID = UUID()
        let walls = [
            ScannedWallPayload(id: backWallID, position: [0, 1.3, -2.0], dimensions: [4.5, 2.6, 0.1], rotationYaw: 0),
            ScannedWallPayload(position: [0, 1.3, 2.0], dimensions: [4.5, 2.6, 0.1], rotationYaw: .pi),
            ScannedWallPayload(position: [2.25, 1.3, 0], dimensions: [4.0, 2.6, 0.1], rotationYaw: .pi / 2),
            ScannedWallPayload(position: [-2.25, 1.3, 0], dimensions: [4.0, 2.6, 0.1], rotationYaw: -.pi / 2)
        ]
        let openings = [
            ScannedOpeningPayload(type: "window", position: [0.0, 1.4, -2.0], dimensions: [1.5, 1.1, 0.1], rotationYaw: 0, parentWallID: backWallID),
            ScannedOpeningPayload(type: "door", position: [-0.8, 1.05, 2.0], dimensions: [0.9, 2.1, 0.1], rotationYaw: .pi, parentWallID: nil)
        ]
        let payload = CapturedRoomPayload(
            roomLength: 4.0, roomWidth: 4.5, roomHeight: 2.6, floorLevel: 0.0,
            walls: walls, openings: openings, objects: []
        )

        let room = RoomCaptureMapper().mapToRoom(payload: payload, roomName: "Opening Test Room")
        let shell = ProceduralRoomShellBuilder.buildShell(for: room)

        let backGroup = shell.findEntity(named: "BackWallGroup")
        let frontGroup = shell.findEntity(named: "FrontWallGroup")
        let windowEntity = backGroup?.findEntity(named: "ScannedWindow")
        let doorEntity = frontGroup?.findEntity(named: "ScannedDoor")

        #expect(windowEntity != nil)
        #expect((windowEntity?.children.count ?? 0) >= 7)
        #expect(windowEntity?.findEntity(named: "WindowGlass") != nil)

        #expect(doorEntity != nil)
        #expect((doorEntity?.children.count ?? 0) >= 10)

        let backWallSeg = backGroup?.findEntity(named: "WallSegment")
        let backStrips = backWallSeg?.children.filter { $0.name == "DrywallStrip" } ?? []
        #expect(backStrips.count == 4) // Left, sill, header, right -> true window cutout

        let frontWallSeg = frontGroup?.findEntity(named: "WallSegment")
        let frontStrips = frontWallSeg?.children.filter { $0.name == "DrywallStrip" } ?? []
        #expect(frontStrips.count == 3) // Left, header, right -> true door cutout
    }

    @Test func rightWallWindowMismatchedParentAndSwungOpenDoorStillCutHostWall() {
        let frontWallID = UUID()
        let walls = [
            ScannedWallPayload(id: UUID(), position: [0, 1.3, -2.0], dimensions: [4.5, 2.6, 0.1], rotationYaw: 0),
            ScannedWallPayload(id: frontWallID, position: [0, 1.3, 2.0], dimensions: [4.5, 2.6, 0.1], rotationYaw: .pi),
            ScannedWallPayload(id: UUID(), position: [2.25, 1.3, 0], dimensions: [4.0, 2.6, 0.1], rotationYaw: .pi / 2),
            ScannedWallPayload(id: UUID(), position: [-2.25, 1.3, 0], dimensions: [4.0, 2.6, 0.1], rotationYaw: -.pi / 2)
        ]
        // 1. Window on the Right Wall carrying a bogus/mismatched parentWallID (frontWallID)
        // 2. Swung-open sliding/balcony door on Right Wall rotated ~60 deg off wall orientation
        let openings = [
            ScannedOpeningPayload(type: "window", position: [2.25, 1.4, -0.9], dimensions: [1.1, 1.1, 0.1], rotationYaw: .pi / 2, parentWallID: frontWallID),
            ScannedOpeningPayload(type: "door", position: [2.25, 1.05, 0.9], dimensions: [0.95, 2.1, 0.1], rotationYaw: .pi / 2 + 1.05, parentWallID: nil)
        ]
        let payload = CapturedRoomPayload(
            roomLength: 4.0, roomWidth: 4.5, roomHeight: 2.6, floorLevel: 0.0,
            walls: walls, openings: openings, objects: []
        )

        let room = RoomCaptureMapper().mapToRoom(payload: payload, roomName: "Right Wall Openings")
        let shell = ProceduralRoomShellBuilder.buildShell(for: room)

        let rightGroup = shell.findEntity(named: "RightWallGroup")
        let frontGroup = shell.findEntity(named: "FrontWallGroup")
        let rightWallSeg = rightGroup?.findEntity(named: "WallSegment")

        #expect(rightGroup?.findEntity(named: "ScannedWindow") != nil)
        #expect(rightGroup?.findEntity(named: "ScannedDoor") != nil)
        #expect(frontGroup?.findEntity(named: "ScannedDoor") == nil)
        #expect((rightWallSeg?.children.filter { $0.name == "DrywallStrip" }.count ?? 0) >= 4)
    }

    @Test func wideScannedDoorBuildsSlidingGlassDoorWhileStandardDoorBuildsPaneledDoor() {
        let walls = [
            ScannedWallPayload(position: [0, 1.3, -2.0], dimensions: [4.5, 2.6, 0.1], rotationYaw: 0),
            ScannedWallPayload(position: [0, 1.3, 2.0], dimensions: [4.5, 2.6, 0.1], rotationYaw: .pi),
            ScannedWallPayload(position: [2.25, 1.3, 0], dimensions: [4.0, 2.6, 0.1], rotationYaw: .pi / 2),
            ScannedWallPayload(position: [-2.25, 1.3, 0], dimensions: [4.0, 2.6, 0.1], rotationYaw: -.pi / 2)
        ]
        let openings = [
            ScannedOpeningPayload(type: "door", position: [2.25, 1.15, 0.0], dimensions: [1.55, 2.3, 0.1], rotationYaw: .pi / 2),
            ScannedOpeningPayload(type: "door", position: [0.0, 1.05, 2.0], dimensions: [0.90, 2.1, 0.1], rotationYaw: .pi)
        ]
        let payload = CapturedRoomPayload(
            roomLength: 4.0, roomWidth: 4.5, roomHeight: 2.6, floorLevel: 0.0,
            walls: walls, openings: openings, objects: []
        )

        let room = RoomCaptureMapper().mapToRoom(payload: payload, roomName: "Balcony Door Room")
        let shell = ProceduralRoomShellBuilder.buildShell(for: room)

        let rightGroup = shell.findEntity(named: "RightWallGroup")
        let frontGroup = shell.findEntity(named: "FrontWallGroup")
        let slidingDoor = rightGroup?.findEntity(named: "ScannedSlidingGlassDoor")

        #expect(slidingDoor != nil)
        #expect(slidingDoor?.findEntity(named: "SlidingDoorGlass") != nil)
        #expect(rightGroup?.findEntity(named: "ScannedDoor") == nil)
        #expect(frontGroup?.findEntity(named: "ScannedDoor") != nil)
    }
}
