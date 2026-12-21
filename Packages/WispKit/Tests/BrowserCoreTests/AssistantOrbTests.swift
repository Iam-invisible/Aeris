@testable import BrowserCore
import CoreGraphics
import Foundation
import Testing

@Suite("Assistant orb")
struct AssistantOrbTests {
    // MARK: What it's doing

    @Test func askingWorkingAndAnswering() {
        var orb = OrbState()
        #expect(orb.mood() == .idle)
        orb.openField()
        #expect(orb.mood() == .attentive)
        orb.startWork()
        #expect(!orb.isAsking && orb.mood() == .working)
        orb.finishWork(withAnswer: true)
        #expect(orb.mood() == .dividing && !orb.hasAnswer)
        orb.formAnswer()
        #expect(orb.mood() == .holding && orb.hasAnswer)
        orb.dismissAnswer()
        #expect(orb.mood() == .absorbing)
        orb.absorbed()
        #expect(orb == OrbState())
    }

    @Test func stoppingLeavesNothingBehind() {
        var orb = OrbState()
        orb.startWork()
        orb.finishWork(withAnswer: false)
        #expect(orb == OrbState())
    }

    @Test func lateTimersChangeNothing() {
        var orb = OrbState()
        orb.formAnswer()
        orb.absorbed()
        orb.finishWork(withAnswer: true)
        #expect(orb == OrbState())
        // A new question while the last droplet was still on its way.
        orb.startWork()
        orb.finishWork(withAnswer: true)
        orb.startWork()
        orb.formAnswer()
        #expect(orb.stage == .working && !orb.hasAnswer)
    }

    @Test func followingUpKeepsTheAnswerUntilAsked() {
        var orb = OrbState()
        orb.startWork()
        orb.finishWork(withAnswer: true)
        orb.formAnswer()
        orb.openField()
        #expect(orb.hasAnswer && orb.mood() == .attentive)
        orb.startWork()
        #expect(!orb.hasAnswer)
    }

    @Test func cantAskWhileItWorks() {
        var orb = OrbState()
        orb.startWork()
        orb.openField()
        #expect(!orb.isAsking)
    }

    @Test func thinksWhileAPlanRuns() {
        var orb = OrbState()
        orb.startWork()
        orb.finishWork(withAnswer: true)
        orb.formAnswer()
        #expect(orb.mood(isRunningPlan: true) == .working)
    }

    // MARK: How it moves

    /// The orb's poses over `seconds` in one mood, at 60 frames a second.
    private func run(_ body: inout OrbBody, _ mood: OrbMood, _ seconds: Double, side: Double = -1) -> [OrbPose] {
        (0..<Int(seconds * 60)).map { _ in
            body.advance(by: 1.0 / 60, mood: mood, side: side)
            return body.pose(side: side)
        }
    }

    @Test func movesWhenIdleButStaysInItsCorner() {
        var body = OrbBody()
        let xs = run(&body, .idle, 30).map(\.offset.x), ys = run(&body, .idle, 30).map(\.offset.y)
        #expect(xs.max()! - xs.min()! > 8)
        #expect(ys.max()! - ys.min()! > 4)
        #expect(xs.allSatisfy { abs($0) < 22 } && ys.allSatisfy { abs($0) < 8 })
    }

    @Test func thinkingStaysInItsCorner() {
        var body = OrbBody()
        _ = run(&body, .working, 1)
        for pose in run(&body, .working, 20) {
            #expect(hypot(pose.offset.x, pose.offset.y) < 4)
            for bead in pose.beads {
                // Nothing pokes past the window's edge or down to where the answer goes.
                #expect(pose.offset.x + abs(bead.offset.x) + bead.radius < OrbPlacement.margin + 3)
                #expect(pose.offset.y + abs(bead.offset.y) + bead.radius < OrbPlacement.answerTop - 8)
            }
        }
    }

    @Test func opensIntoThreeEqualDropsAndFusesAgain() {
        var body = OrbBody()
        _ = run(&body, .working, OrbBody.thoughtDuration)
        let poses = run(&body, .working, OrbBody.thoughtDuration)
        let reach = poses.map { pose in pose.beads.map { hypot($0.offset.x, $0.offset.y) }.max() ?? 0 }
        // Far enough out to pull free of each other, then back in as one, every time.
        #expect(reach.max()! * 3.0.squareRoot() > 2 * 8.2 + 5)
        #expect(reach.min()! < 2)
        let open = poses[reach.firstIndex(of: reach.max()!)!], whole = poses[reach.firstIndex(of: reach.min()!)!]
        #expect(open.radius < 5 && whole.radius > 13)
    }

    /// The window went behind another while it was thinking, so its clock stopped.
    @Test func goesStillInOnePiece() {
        var body = OrbBody()
        _ = run(&body, .working, OrbBody.thoughtDuration / 2)
        #expect(!body.pose().beads.isEmpty)
        body.settle()
        let pose = body.pose()
        #expect(pose.beads.isEmpty && pose.droplet == nil)
        #expect(pose.stretch == 0 && pose.lean == 0 && pose.radius == OrbBody.restingRadius)
    }

    @Test func pullsItselfTogetherBeforeThePieceDrops() {
        var body = OrbBody()
        _ = run(&body, .working, 3)
        let splitting = run(&body, .dividing, OrbBody.divideDuration)
        #expect(splitting[Int(OrbBody.divideDuration * 60 * 0.44)].beads.allSatisfy { hypot($0.offset.x, $0.offset.y) < 5 })
        #expect(splitting.last!.beads.isEmpty)
    }

    @Test func wobblesToAStop() {
        var body = OrbBody()
        _ = run(&body, .idle, 2)
        body.nudge()
        let settling = run(&body, .attentive, 3)
        #expect(settling.map(\.stretch).max()! > 0.03 && settling.map(\.stretch).min()! < 0)
        #expect(abs(settling.last!.stretch) < 0.02 && abs(settling.last!.offset.x) < 0.5)
    }

    @Test func changingMoodNeverJumps() {
        var body = OrbBody()
        var poses = run(&body, .idle, 2) + run(&body, .working, 1.3)
        poses += run(&body, .dividing, OrbBody.divideDuration) + run(&body, .holding, 1)
        poses += run(&body, .absorbing, OrbBody.absorbDuration) + run(&body, .idle, 1)
        for (a, b) in zip(poses, poses.dropFirst()) {
            #expect(hypot(a.offset.x - b.offset.x, a.offset.y - b.offset.y) < 7)
            #expect(abs(a.radius - b.radius) < 1.8)
        }
    }

    @Test(arguments: [-1.0, 1.0]) func thePieceSplitsOffAndLandsWhereTheAnswerStarts(side: Double) {
        var body = OrbBody()
        _ = run(&body, .working, 1.4, side: side)
        let droplets = run(&body, .dividing, OrbBody.divideDuration + 0.1, side: side).map { $0.droplet! }
        #expect(droplets.first!.neck == 1 && droplets.last!.neck == 0)
        let landing = OrbBody.landing(side: side)
        #expect(hypot(droplets.last!.offset.x - landing.x, droplets.last!.offset.y - landing.y) < 0.5)
        // Giving a piece away leaves it smaller.
        #expect(body.pose(side: side).radius < OrbBody.restingRadius - 1.5)
    }

    @Test func thePieceComesBack() {
        var body = OrbBody()
        _ = run(&body, .holding, 1)
        let poses = run(&body, .absorbing, OrbBody.absorbDuration)
        #expect(poses.first!.droplet!.offset.y > 40)
        #expect(abs(poses.last!.droplet!.offset.y - poses.last!.offset.y) < 4)
    }

    @Test func aLongPauseIsOneShortFrame() {
        var body = OrbBody()
        _ = run(&body, .idle, 1)
        let before = body.pose()
        body.advance(by: 600, mood: .idle)
        #expect(body.pose().clock - before.clock < 0.1)
    }

    // MARK: Where it goes

    @Test func opensToTheSideWithRoom() {
        let right = OrbPlacement(page: CGSize(width: 1200, height: 800), inset: 32)
        #expect(right.side == -1 && right.home.x == 1168 && right.width == 350)
        #expect(right.minX + right.width == right.home.x + OrbPlacement.overhang)
        let left = OrbPlacement(page: CGSize(width: 1200, height: 800), inset: 1100)
        #expect(left.side == 1 && left.minX > 0)
    }

    @Test(arguments: [300.0, 420, 700, 1600], [0.0, 32, 200, 5000]) func everythingStaysOnThePage(width: Double, inset: Double) {
        let place = OrbPlacement(page: CGSize(width: width, height: 500), inset: inset)
        #expect(place.minX >= 0 && place.minX + place.width <= width)
        #expect(place.home.y + OrbPlacement.answerTop + place.answerHeight <= 500)
    }

    // MARK: Settings

    @Test func settingsSurviveOldFiles() throws {
        let old = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(old.assistantOrb && old.assistantOrbInset == OrbPlacement.margin)
        var changed = old
        changed.assistantOrb = false
        changed.assistantOrbInset = 240
        #expect(try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(changed)) == changed)
    }

    @Test func showsOnlyWithTheAssistant() {
        var settings = BrowserSettings()
        #expect(!settings.showsAssistantOrb)
        settings.setEnabled(.assistant, true)
        #expect(settings.showsAssistantOrb)
        settings.assistantOrb = false
        #expect(!settings.showsAssistantOrb)
    }
}
