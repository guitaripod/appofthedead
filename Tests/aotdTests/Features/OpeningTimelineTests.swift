import XCTest
@testable import aotd

final class OpeningTimelineTests: XCTestCase {
    func testOnlyTheStarsDriftUntilTheCrossingSetsOff() {
        let timeline = OpeningTimeline(reduceMotion: false)
        let frame = timeline.frame(at: 1.2)
        XCTAssertEqual(frame.approach, 0)
        XCTAssertEqual(frame.lantern, 0)
        XCTAssertEqual(frame.embers, 0)
        XCTAssertGreaterThan(frame.sky, 0.9)
        XCTAssertFalse(timeline.isAtRest(at: 10))
    }

    func testTheCrossingRunsFromWhereItSetOff() {
        var timeline = OpeningTimeline(reduceMotion: false)
        timeline.setOffAt = 0.8
        XCTAssertEqual(timeline.frame(at: 0.8).approach, 0)
        XCTAssertEqual(timeline.frame(at: 0.8 + OpeningTimeline.crossing).approach, 1)
        XCTAssertEqual(timeline.frame(at: 0.8 + OpeningTimeline.crossing).lantern, 1)
        XCTAssertLessThan(timeline.frame(at: 1.5).bloom, 0.01)
        XCTAssertEqual(timeline.frame(at: 5).bloom, 1)
        XCTAssertFalse(timeline.isAtRest(at: 0.8 + OpeningTimeline.crossing))
        XCTAssertTrue(timeline.isAtRest(at: 0.8 + OpeningTimeline.crossing + 0.5))
    }

    func testTheWordsArriveAfterTheLanternHasCome() {
        XCTAssertLessThan(OpeningTimeline.titleAfter, OpeningTimeline.crossing)
        XCTAssertGreaterThan(OpeningTimeline.titleAfter, OpeningTimeline.crossing / 2)
        XCTAssertGreaterThanOrEqual(OpeningTimeline.shortestDrift, 0.7)
    }

    func testReduceMotionShowsTheStillSceneAtOnce() {
        let timeline = OpeningTimeline(reduceMotion: true)
        XCTAssertEqual(timeline.setOffAt, 0)
        let frame = timeline.frame(at: 1)
        XCTAssertEqual(frame.approach, 1)
        XCTAssertEqual(frame.embers, 0)
        XCTAssertEqual(frame.drift, 0)
        XCTAssertTrue(timeline.isAtRest(at: 0))
    }

    func testPacingCountsLateFramesAgainstTheRateAsked() {
        var pacing = OpeningPacing()
        let frame = 1.0 / 120
        var time = 0.0
        for _ in 0..<10 {
            pacing.note(timestamp: time, rate: 120)
            time += frame
        }
        time += frame
        pacing.note(timestamp: time, rate: 120)
        XCTAssertEqual(pacing.lateFrames, 1)
        XCTAssertEqual(pacing.onTimeRun, 0)
        XCTAssertEqual(pacing.framesPerSecond, 10 / (11 * frame), accuracy: 0.5)
    }

    func testTheOpeningIsOnlyForAFirstRunOutsideTheDemoRig() {
        XCTAssertTrue(OpeningPolicy.shouldShow(firstRun: true, demoRoute: false, environment: [:]))
        XCTAssertFalse(OpeningPolicy.shouldShow(firstRun: false, demoRoute: false, environment: [:]))
        XCTAssertFalse(OpeningPolicy.shouldShow(firstRun: true, demoRoute: true, environment: [:]))
        XCTAssertTrue(OpeningPolicy.shouldShow(firstRun: false, demoRoute: false, environment: ["AOTD_OPENING": "1"]))
        XCTAssertFalse(OpeningPolicy.shouldShow(firstRun: true, demoRoute: false, environment: ["AOTD_OPENING": "0"]))
    }
}
