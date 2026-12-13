import Testing
@testable import CaptureKit

@Test("⌘R : démarrer, mettre en pause, reprendre")
func toggleCycle() {
    var state = SessionState.idle
    state.toggle()
    #expect(state == .running)
    state.toggle()
    #expect(state == .paused)
    state.toggle()
    #expect(state == .running)
}

@Test("Arrêter revient à l'état initial depuis n'importe quel état")
func stopFromAnyState() {
    for initial in [SessionState.idle, .running, .paused, .disconnected] {
        var state = initial
        state.stop()
        #expect(state == .idle)
    }
}

@Test("Débrancher pendant la capture met en pause, rebrancher reprend")
func unplugAndReplug() {
    var state = SessionState.running
    state.deviceLost()
    #expect(state == .disconnected)
    state.toggle()
    #expect(state == .disconnected) // pas de reprise sans iPhone
    state.deviceBack()
    #expect(state == .running)
}

@Test("Une pause manuelle n'est pas levée par le rebranchement")
func manualPauseSurvivesReplug() {
    var state = SessionState.paused
    state.deviceLost()
    #expect(state == .paused)
    state.deviceBack()
    #expect(state == .paused)
}

@Test("Débrancher sans session ne change rien")
func unplugWhileIdle() {
    var state = SessionState.idle
    state.deviceLost()
    #expect(state == .idle)
}

@Test("Le débranchement n'est signalé (annonce VoiceOver) qu'au passage en pause automatique")
func unplugReportedOnce() {
    var state = SessionState.running
    let first = state.deviceLost()
    let second = state.deviceLost() // liste relue : déjà en pause
    #expect(first && !second)
    for initial in [SessionState.idle, .paused] {
        var state = initial
        let reported = state.deviceLost()
        #expect(!reported)
    }
}

@Test("Écran noir signalé une fois après 2 s d'images noires ; plus d'image l'emporte ; rien sans flux")
func screenWatch() {
    var watch = ScreenWatch()
    let start = ContinuousClock.now
    let steps: [(age: Duration, luminance: Double, at: Duration)] = [
        (.zero, 0, .zero), (.zero, 0, .seconds(2.5)), (.zero, 0, .seconds(3)), (.zero, 0.5, .seconds(3.5)), (.seconds(3), 0, .seconds(6)),
    ]
    let reported = steps.map { watch.update(age: $0.age, luminance: $0.luminance, now: start + $0.at) }
    #expect(reported == [nil, .black, nil, nil, .frozen]) // signalé une fois, puis levé
    #expect(watch.alert == .frozen)
    watch.reset()
    #expect(watch.alert == nil)
    let afterReset = watch.update(age: .zero, luminance: 0, now: start + .seconds(7))
    #expect(afterReset == nil) // compteur du noir remis à zéro
}
