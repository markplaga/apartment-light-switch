import SwiftUI

/// Everything about the panorama: where each light is, what to tap, and how its glow spreads.
/// Coordinates are pixels in off.jpg (2576 x 690).
struct Wash: Identifiable {
    let id = UUID()
    let center: CGPoint
    let radius: CGFloat
    let color: Color
    let strength: Double
}

struct Area: Identifiable {
    let id: String
    let name: String
    let room: String
    /// Names in the Google Home app that this area switches (matched without caring about case or apostrophe style).
    let googleNames: [String]
    /// If set, every on/off device in this Google Home room is switched too.
    let googleRoom: String?
    let hit: [CGPoint]
    let patch: String
    let patchFrame: CGRect
    let washes: [Wash]

    var labelPoint: CGPoint {
        let top = patchFrame.minY > 44 ? patchFrame.minY - 16 : patchFrame.maxY + 16
        return CGPoint(x: patchFrame.midX, y: top)
    }
}

enum Pano {
    static let size = CGSize(width: 2576, height: 690)
    static let kitchenX: CGFloat = 1732

    static func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ n: Int = 16) -> [CGPoint] {
        (0..<n).map { i in
            let a = Double(i) / Double(n) * .pi * 2
            return CGPoint(x: cx + CGFloat(cos(a)) * rx, y: cy + CGFloat(sin(a)) * ry)
        }
    }

    static func rect(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> [CGPoint] {
        [CGPoint(x: x0, y: y0), CGPoint(x: x1, y: y0), CGPoint(x: x1, y: y1), CGPoint(x: x0, y: y1)]
    }

    static let warm = Color(red: 1.0, green: 0.81, blue: 0.54)

    static let areas: [Area] = [
        Area(id: "bedroom", name: "Bedroom light", room: "Bedroom",
             googleNames: ["bedroom"], googleRoom: nil,
             hit: rect(0, 0, 965, 690),
             patch: "patch_bedroom.png", patchFrame: CGRect(x: 421, y: 0, width: 179, height: 110),
             washes: [Wash(center: CGPoint(x: 510, y: 110), radius: 620, color: warm, strength: 1)]),
        Area(id: "emma", name: "Emma's Star", room: "Bedroom",
             googleNames: ["Emma's Star"], googleRoom: nil,
             hit: ellipse(858, 215, 58, 62),
             patch: "patch_emma.png", patchFrame: CGRect(x: 796, y: 147, width: 125, height: 137),
             washes: [Wash(center: CGPoint(x: 858, y: 215), radius: 190, color: Color(red: 1, green: 0.5, blue: 0.65), strength: 0.75)]),
        Area(id: "flowers", name: "Flowers", room: "Kitchen",
             googleNames: ["Flowers"], googleRoom: nil,
             hit: rect(1430, 168, 2060, 250),
             patch: "patch_flowers.png", patchFrame: CGRect(x: 1761, y: 160, width: 115, height: 101),
             washes: [Wash(center: CGPoint(x: 1818, y: 210), radius: 230, color: Color(red: 1, green: 0.82, blue: 0.48), strength: 0.8)]),
        Area(id: "kitchen", name: "Kitchen light", room: "Kitchen",
             googleNames: ["kitchen"], googleRoom: nil,
             hit: rect(1100, 0, 2090, 690),
             patch: "patch_kitchen.png", patchFrame: CGRect(x: 1657, y: 101, width: 151, height: 115),
             washes: [Wash(center: CGPoint(x: 1732, y: 210), radius: 680, color: Color(red: 1, green: 0.88, blue: 0.68), strength: 1)]),
        Area(id: "study", name: "Study lights", room: "Study",
             googleNames: ["Study Lights"], googleRoom: "Study",
             hit: rect(2090, 0, 2576, 690),
             patch: "patch_study.png", patchFrame: CGRect(x: 2100, y: 231, width: 257, height: 203),
             washes: [Wash(center: CGPoint(x: 2180, y: 350), radius: 420, color: Color(red: 1, green: 0.76, blue: 0.48), strength: 1),
                      Wash(center: CGPoint(x: 2305, y: 283), radius: 120, color: Color(red: 1, green: 0.43, blue: 0.43), strength: 0.6)]),
    ]

    /// Smallest areas first, so a lamp wins over the room around it.
    static let tapOrder: [Area] = areas.sorted { polygonArea($0.hit) < polygonArea($1.hit) }

    static func polygonArea(_ p: [CGPoint]) -> CGFloat {
        var s: CGFloat = 0
        for i in p.indices {
            let a = p[i], b = p[(i + 1) % p.count]
            s += a.x * b.y - b.x * a.y
        }
        return abs(s / 2)
    }

    static func contains(_ poly: [CGPoint], _ pt: CGPoint) -> Bool {
        var inside = false
        var j = poly.count - 1
        for i in poly.indices {
            let a = poly[i], b = poly[j]
            if (a.y > pt.y) != (b.y > pt.y),
               pt.x < (b.x - a.x) * (pt.y - a.y) / (b.y - a.y) + a.x {
                inside.toggle()
            }
            j = i
        }
        return inside
    }

    static func area(at pt: CGPoint) -> Area? {
        tapOrder.first { contains($0.hit, pt) }
    }
}
