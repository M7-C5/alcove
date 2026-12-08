import Foundation
import SwiftData

public enum SampleData {
    public static func createStarterRoom() -> Room {
        let baselineFurnitures = [
            Furniture(
                name: "Queen Bed",
                category: .bed,
                positionX: -1.2,
                positionY: 0.0,
                positionZ: -1.5,
                rotationYaw: 0.0,
                width: 1.6,
                length: 2.1,
                height: 0.9
            ),
            Furniture(
                name: "Work Desk",
                category: .table,
                positionX: 1.3,
                positionY: 0.0,
                positionZ: -1.0,
                rotationYaw: 0.0,
                width: 1.2,
                length: 0.7,
                height: 0.75
            ),
            Furniture(
                name: "Ergonomic Chair",
                category: .seating,
                positionX: 1.3,
                positionY: 0.0,
                positionZ: -0.3,
                rotationYaw: Double.pi,
                width: 0.6,
                length: 0.6,
                height: 0.95
            ),
            Furniture(
                name: "Bookshelf",
                category: .storage,
                positionX: -1.8,
                positionY: 0.0,
                positionZ: 1.0,
                rotationYaw: Double.pi / 2,
                width: 0.8,
                length: 0.35,
                height: 1.8
            ),
            Furniture(
                name: "Floor Lamp",
                category: .lighting,
                positionX: -1.8,
                positionY: 0.0,
                positionZ: -2.0,
                rotationYaw: 0.0,
                width: 0.4,
                length: 0.4,
                height: 1.6
            )
        ]

        let baseline = Layout(
            name: "Original Room Scan",
            isBaseline: true,
            createdAt: Date(),
            furnitures: baselineFurnitures
        )

        let working = baseline.createCopy(name: "Active Workspace", isBaseline: false)

        let room = Room(
            name: "Sample Studio Apartment",
            dimensionsWidth: 4.5,
            dimensionsLength: 5.5,
            dimensionsHeight: 2.6,
            baselineLayout: baseline,
            workingLayout: working
        )

        baseline.room = room
        working.room = room

        return room
    }

    public static func createCozyBedroom() -> Room {
        let bedroomFurnitures = [
            Furniture(
                name: "King Bed",
                category: .bed,
                positionX: 0.0,
                positionY: 0.0,
                positionZ: -1.2,
                rotationYaw: 0.0,
                width: 1.9,
                length: 2.1,
                height: 1.0
            ),
            Furniture(
                name: "Nightstand Left",
                category: .storage,
                positionX: -1.3,
                positionY: 0.0,
                positionZ: -1.2,
                rotationYaw: 0.0,
                width: 0.5,
                length: 0.5,
                height: 0.6
            ),
            Furniture(
                name: "Nightstand Right",
                category: .storage,
                positionX: 1.3,
                positionY: 0.0,
                positionZ: -1.2,
                rotationYaw: 0.0,
                width: 0.5,
                length: 0.5,
                height: 0.6
            ),
            Furniture(
                name: "Reading Armchair",
                category: .seating,
                positionX: -1.2,
                positionY: 0.0,
                positionZ: 1.1,
                rotationYaw: Double.pi / 4,
                width: 0.85,
                length: 0.85,
                height: 0.9
            ),
            Furniture(
                name: "Wardrobe",
                category: .storage,
                positionX: 1.3,
                positionY: 0.0,
                positionZ: 1.0,
                rotationYaw: Double.pi,
                width: 1.2,
                length: 0.6,
                height: 2.1
            )
        ]

        let fixtures = [
            LightFixture(
                name: "Ceiling Flushmount",
                layer: .ambient,
                positionX: 0.0,
                positionZ: 0.0,
                elevationY: 2.5,
                lumens: 2400.0,
                colorTemperatureKelvin: 3000,
                isOn: true
            ),
            LightFixture(
                name: "Bedside Reading Lamp",
                layer: .task,
                positionX: -1.3,
                positionZ: -1.2,
                elevationY: 0.7,
                lumens: 450.0,
                colorTemperatureKelvin: 2700,
                isOn: true
            ),
            LightFixture(
                name: "Headboard LED Strip",
                layer: .accent,
                positionX: 0.0,
                positionZ: -2.1,
                elevationY: 1.2,
                lumens: 300.0,
                colorTemperatureKelvin: 2500,
                isOn: true
            )
        ]

        let baseline = Layout(
            name: "Original Bedroom Scan",
            isBaseline: true,
            createdAt: Date(),
            furnitures: bedroomFurnitures,
            lightFixtures: fixtures
        )

        let working = baseline.createCopy(name: "Active Bedroom", isBaseline: false)

        let room = Room(
            name: "Cozy Master Bedroom",
            dimensionsWidth: 4.2,
            dimensionsLength: 4.8,
            dimensionsHeight: 2.7,
            baselineLayout: baseline,
            workingLayout: working
        )

        baseline.room = room
        working.room = room

        return room
    }

    public static func createCompactDormRoom() -> Room {
        let dormFurnitures = [
            Furniture(
                name: "Single Bed",
                category: .bed,
                positionX: -1.05,
                positionY: 0.0,
                positionZ: -0.85,
                rotationYaw: 0.0,
                width: 1.05,
                length: 1.95,
                height: 0.95
            ),
            Furniture(
                name: "Compact Desk",
                category: .table,
                positionX: 0.95,
                positionY: 0.0,
                positionZ: -1.35,
                rotationYaw: 0.0,
                width: 1.10,
                length: 0.65,
                height: 0.75
            ),
            Furniture(
                name: "Desk Chair",
                category: .seating,
                positionX: 0.95,
                positionY: 0.0,
                positionZ: -0.65,
                rotationYaw: Double.pi,
                width: 0.62,
                length: 0.62,
                height: 0.95
            ),
            Furniture(
                name: "Bookshelf",
                category: .storage,
                positionX: 1.45,
                positionY: 0.0,
                positionZ: 0.65,
                rotationYaw: -Double.pi / 2,
                width: 0.90,
                length: 0.35,
                height: 1.80
            ),
            Furniture(
                name: "Low Dresser",
                category: .storage,
                positionX: -1.05,
                positionY: 0.0,
                positionZ: 1.35,
                rotationYaw: Double.pi,
                width: 1.10,
                length: 0.50,
                height: 0.85
            ),
            Furniture(
                name: "Full-Length Mirror",
                category: .decor,
                positionX: 0.30,
                positionY: 0.0,
                positionZ: 1.55,
                rotationYaw: Double.pi,
                width: 0.55,
                length: 0.35,
                height: 1.68
            ),
            Furniture(
                name: "Floor Lamp",
                category: .lighting,
                positionX: -1.40,
                positionY: 0.0,
                positionZ: 0.45,
                rotationYaw: 0.0,
                width: 0.40,
                length: 0.40,
                height: 1.65
            )
        ]

        let baseline = Layout(
            name: "Original Dorm Scan",
            isBaseline: true,
            createdAt: Date(),
            furnitures: dormFurnitures
        )
        let working = baseline.createCopy(name: "Active Dorm", isBaseline: false)

        let room = Room(
            name: "Compact Dorm Room",
            dimensionsWidth: 3.4,
            dimensionsLength: 3.8,
            dimensionsHeight: 2.6,
            baselineLayout: baseline,
            workingLayout: working
        )

        baseline.room = room
        working.room = room

        return room
    }

    public static func createModernLivingRoom() -> Room {
        let livingFurnitures = [
            Furniture(
                name: "3-Seater Sofa",
                category: .seating,
                positionX: -0.20,
                positionY: 0.0,
                positionZ: 1.25,
                rotationYaw: Double.pi,
                width: 2.15,
                length: 0.92,
                height: 0.84
            ),
            Furniture(
                name: "Coffee Table",
                category: .table,
                positionX: -0.20,
                positionY: 0.0,
                positionZ: 0.15,
                rotationYaw: 0.0,
                width: 1.15,
                length: 0.60,
                height: 0.42
            ),
            Furniture(
                name: "TV Stand",
                category: .storage,
                positionX: -0.20,
                positionY: 0.0,
                positionZ: -1.85,
                rotationYaw: 0.0,
                width: 1.60,
                length: 0.45,
                height: 1.15
            ),
            Furniture(
                name: "Armchair",
                category: .seating,
                positionX: 1.65,
                positionY: 0.0,
                positionZ: 0.25,
                rotationYaw: -Double.pi / 2,
                width: 0.85,
                length: 0.85,
                height: 0.86
            ),
            Furniture(
                name: "Ottoman",
                category: .seating,
                positionX: 0.95,
                positionY: 0.0,
                positionZ: 0.25,
                rotationYaw: -Double.pi / 2,
                width: 0.65,
                length: 0.50,
                height: 0.42
            ),
            Furniture(
                name: "Bookshelf",
                category: .storage,
                positionX: -2.25,
                positionY: 0.0,
                positionZ: -0.40,
                rotationYaw: Double.pi / 2,
                width: 0.90,
                length: 0.35,
                height: 1.80
            ),
            Furniture(
                name: "Floor Lamp",
                category: .lighting,
                positionX: 1.95,
                positionY: 0.0,
                positionZ: 1.45,
                rotationYaw: 0.0,
                width: 0.40,
                length: 0.40,
                height: 1.65
            )
        ]

        let fixtures = [
            LightFixture(
                name: "Ceiling Flushmount",
                layer: .ambient,
                positionX: 0.0,
                positionZ: 0.0,
                elevationY: 2.6,
                lumens: 2600.0,
                colorTemperatureKelvin: 3200,
                isOn: true
            ),
            LightFixture(
                name: "Lounge Corner Lamp",
                layer: .task,
                positionX: 1.95,
                positionZ: 1.45,
                elevationY: 1.65,
                lumens: 650.0,
                colorTemperatureKelvin: 2700,
                isOn: true
            )
        ]

        let baseline = Layout(
            name: "Original Living Scan",
            isBaseline: true,
            createdAt: Date(),
            furnitures: livingFurnitures,
            lightFixtures: fixtures
        )
        let working = baseline.createCopy(name: "Active Living Room", isBaseline: false)

        let room = Room(
            name: "Modern Living Room",
            dimensionsWidth: 5.2,
            dimensionsLength: 4.6,
            dimensionsHeight: 2.7,
            baselineLayout: baseline,
            workingLayout: working
        )

        baseline.room = room
        working.room = room

        return room
    }

    public static func createSunlitStudioLoft() -> Room {
        let loftFurnitures = [
            Furniture(
                name: "2-Seater Sofa",
                category: .seating,
                positionX: -1.10,
                positionY: 0.0,
                positionZ: 1.35,
                rotationYaw: Double.pi,
                width: 1.55,
                length: 0.88,
                height: 0.82
            ),
            Furniture(
                name: "Coffee Table",
                category: .table,
                positionX: -1.10,
                positionY: 0.0,
                positionZ: 0.30,
                rotationYaw: 0.0,
                width: 1.15,
                length: 0.60,
                height: 0.42
            ),
            Furniture(
                name: "TV Stand",
                category: .storage,
                positionX: -1.10,
                positionY: 0.0,
                positionZ: -2.10,
                rotationYaw: 0.0,
                width: 1.60,
                length: 0.45,
                height: 1.15
            ),
            Furniture(
                name: "Accent Chair",
                category: .seating,
                positionX: 0.25,
                positionY: 0.0,
                positionZ: 0.35,
                rotationYaw: -Double.pi / 3,
                width: 0.78,
                length: 0.78,
                height: 0.85
            ),
            Furniture(
                name: "Vanity",
                category: .table,
                positionX: 1.95,
                positionY: 0.0,
                positionZ: -1.15,
                rotationYaw: -Double.pi / 2,
                width: 1.00,
                length: 0.48,
                height: 1.35
            ),
            Furniture(
                name: "Tall Wardrobe",
                category: .storage,
                positionX: 1.95,
                positionY: 0.0,
                positionZ: 0.55,
                rotationYaw: -Double.pi / 2,
                width: 1.00,
                length: 0.60,
                height: 2.00
            ),
            Furniture(
                name: "Fridge",
                category: .storage,
                positionX: 1.85,
                positionY: 0.0,
                positionZ: 1.90,
                rotationYaw: Double.pi,
                width: 0.75,
                length: 0.72,
                height: 1.78
            ),
            Furniture(
                name: "Floor Lamp",
                category: .lighting,
                positionX: -2.10,
                positionY: 0.0,
                positionZ: 1.85,
                rotationYaw: 0.0,
                width: 0.40,
                length: 0.40,
                height: 1.65
            )
        ]

        let fixtures = [
            LightFixture(
                name: "Loft Pendant",
                layer: .ambient,
                positionX: -0.4,
                positionZ: 0.0,
                elevationY: 2.7,
                lumens: 2400.0,
                colorTemperatureKelvin: 3000,
                isOn: true
            ),
            LightFixture(
                name: "Vanity Accent Light",
                layer: .accent,
                positionX: 1.95,
                positionZ: -1.15,
                elevationY: 1.45,
                lumens: 400.0,
                colorTemperatureKelvin: 3500,
                isOn: true
            )
        ]

        let baseline = Layout(
            name: "Original Loft Scan",
            isBaseline: true,
            createdAt: Date(),
            furnitures: loftFurnitures,
            lightFixtures: fixtures
        )
        let working = baseline.createCopy(name: "Active Loft", isBaseline: false)

        let room = Room(
            name: "Sunlit Studio Loft",
            dimensionsWidth: 5.0,
            dimensionsLength: 5.2,
            dimensionsHeight: 2.8,
            baselineLayout: baseline,
            workingLayout: working
        )

        baseline.room = room
        working.room = room

        return room
    }

    /// Five curated mock rooms seeded for booth demos and first-time exploration.
    public static func createBoothShowcaseRooms() -> [Room] {
        let now = Date()
        let rooms = [
            createStarterRoom(),
            createCozyBedroom(),
            createCompactDormRoom(),
            createModernLivingRoom(),
            createSunlitStudioLoft()
        ]
        for (index, room) in rooms.enumerated() {
            room.createdAt = now.addingTimeInterval(Double(-index * 60))
        }
        return rooms
    }
}
