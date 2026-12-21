import Foundation
import Testing
@testable import DesignSystem

struct SoarWingTests {
    @Test func restMatchesIconComposer() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let assets = root.appending(path: "App/Resources/AppIcon.icon/Assets")
        let names = ["Fourth", "Third", "Second", "Primary", "Leading edge"]
        for feather in SoarFeather.allCases {
            let svg = try String(contentsOf: assets.appending(path: names[feather.rawValue] + ".svg"), encoding: .utf8)
            let d = try #require(svg.components(separatedBy: " d=\"").last?.split(separator: "\"").first)
            let expected = d.split(separator: " ").compactMap { Int($0) }
            for t in [0.0, 1.0] {
                let points = feather.points.map { feather.position($0, phase: t) }
                #expect(points.flatMap { [Int($0.x), Int($0.y)] } == expected)
            }
        }
    }

    @Test func featherTipsFollowTheLeadingEdgeAndStayInsideTheTile() {
        let tip = CGPoint(x: 692, y: 114)
        for step in 0...100 {
            let t = Double(step) / 100
            #expect(SoarFeather.primary.position(tip, phase: t) == SoarFeather.edge.position(tip, phase: t))
            for feather in SoarFeather.allCases {
                let box = feather.path(phase: t).boundingRect
                #expect(CGRect(x: 0, y: 0, width: 1024, height: 1024).contains(box))
            }
        }
        #expect(SoarFeather.primary.position(tip, phase: 0.16).y < tip.y)
        #expect(SoarFeather.primary.position(tip, phase: 0.37).y > tip.y)
        #expect(SoarFeather.fourth.position(tip, phase: 0.1) == tip)
        #expect(SoarFeather.primary.position(tip, phase: 0.1) != tip)
    }
}
