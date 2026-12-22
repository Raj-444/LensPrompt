import CoreGraphics
import Testing
@testable import LensPrompt

@Suite("Manual Scroll Engine")
@MainActor
struct ManualScrollEngineTests {
    @Test
    func idleAndPausedKeepTimerInactive() {
        let engine = ManualScrollEngine()
        engine.updateContentMetrics(contentHeight: 600, viewportHeight: 120)

        #expect(engine.playbackState == .paused)
        #expect(!engine.isScrollTimerActive)

        engine.play(countdownSeconds: 0)
        #expect(engine.playbackState == .playing)
        #expect(engine.isScrollTimerActive)

        engine.pause()
        #expect(engine.playbackState == .paused)
        #expect(!engine.isScrollTimerActive)
    }

    @Test
    func timeBasedScrollingAdvancesBySpeedAndStopsAtEnd() {
        let engine = ManualScrollEngine()
        engine.updateContentMetrics(contentHeight: 200, viewportHeight: 100) // maxScrollOffset = 100
        engine.selectSpeedPreset(.normal) // 48 pt/s
        engine.play(countdownSeconds: 0)

        engine.advance(by: 0.05) // 48 * 0.05 = 2.4 pt
        #expect(abs(engine.scrollOffset - 2.4) < 0.001)
        #expect(engine.playbackState == .playing)

        // Advance past the end of the script -> clamps and stops timer automatically.
        for _ in 0..<30 {
            engine.advance(by: 0.1)
        }
        #expect(engine.scrollOffset == 100)
        #expect(engine.playbackState == .paused)
        #expect(!engine.isScrollTimerActive)
    }

    @Test
    func hoverPauseStopsTimerAndResumesWhenPointerLeaves() {
        let engine = ManualScrollEngine()
        engine.updateContentMetrics(contentHeight: 600, viewportHeight: 120)
        engine.play(countdownSeconds: 0)

        #expect(engine.isScrollTimerActive)

        engine.setHovering(true)
        #expect(engine.playbackState == .playing)
        #expect(engine.isHoverPaused)
        #expect(!engine.isScrollTimerActive)

        let offsetBefore = engine.scrollOffset
        engine.advance(by: 0.05)
        #expect(engine.scrollOffset == offsetBefore)

        engine.setHovering(false)
        #expect(!engine.isHoverPaused)
        #expect(engine.isScrollTimerActive)
    }

    @Test
    func countdownStartsAtThreeAndCanBeCancelled() {
        let engine = ManualScrollEngine()
        engine.updateContentMetrics(contentHeight: 600, viewportHeight: 120)

        engine.play()
        #expect(engine.playbackState == .countdown(3))
        #expect(!engine.isScrollTimerActive)

        engine.pause()
        #expect(engine.playbackState == .paused)
        #expect(!engine.isScrollTimerActive)
    }

    @Test
    func restartResetsOffsetAndPauses() {
        let engine = ManualScrollEngine()
        engine.updateContentMetrics(contentHeight: 600, viewportHeight: 120)
        engine.play(countdownSeconds: 0)
        engine.advance(by: 0.1)
        #expect(engine.scrollOffset > 0)

        engine.restart()
        #expect(engine.scrollOffset == 0)
        #expect(engine.playbackState == .paused)
        #expect(!engine.isScrollTimerActive)
    }

    @Test
    func speedPresetsAndHotkeyStepsClampProperly() {
        let engine = ManualScrollEngine()

        engine.selectSpeedPreset(.slow)
        #expect(engine.effectiveSpeed == 28)

        engine.selectSpeedPreset(.normal)
        #expect(engine.effectiveSpeed == 48)

        engine.selectSpeedPreset(.fast)
        #expect(engine.effectiveSpeed == 74)

        engine.increaseSpeed()
        #expect(engine.speedPreset == .custom)
        #expect(engine.effectiveSpeed == 84)

        engine.decreaseSpeed()
        #expect(engine.effectiveSpeed == 74)

        engine.setCustomSpeed(500)
        #expect(engine.effectiveSpeed == ScrollSpeedPreset.maximumSpeed)

        engine.setCustomSpeed(1)
        #expect(engine.effectiveSpeed == ScrollSpeedPreset.minimumSpeed)
    }

    @Test
    func trackpadScrollingClampsWithinContentBounds() {
        let engine = ManualScrollEngine()
        engine.updateContentMetrics(contentHeight: 300, viewportHeight: 100) // max = 200

        // Negative deltaY scrolls downward through the script.
        engine.applyTrackpadScroll(deltaY: -45, isPrecise: true)
        #expect(engine.scrollOffset == 45)

        // Positive deltaY scrolls upward, clamped at 0.
        engine.applyTrackpadScroll(deltaY: 100, isPrecise: true)
        #expect(engine.scrollOffset == 0)

        // Discrete mouse wheel scales by 10x and clamps at maxScrollOffset.
        engine.applyTrackpadScroll(deltaY: -50, isPrecise: false)
        #expect(engine.scrollOffset == 200)
    }
}
