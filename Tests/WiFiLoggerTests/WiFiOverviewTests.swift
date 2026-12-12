import Foundation
import Testing
@testable import WiFiLogger

@Test func overviewDoesNotRateMissingOrStaleSignal() {
    func sample(_ state: WiFiState, _ signal: Int?) -> WiFiSample {
        WiFiSample(time: .now, monotonicTime: 0, state: state,
                   measurements: WiFiMeasurements(rssi: signal))
    }
    #expect(WiFiOverviewStatus(nil) == .state(.unknown))
    #expect(WiFiOverviewStatus(sample(.connected, nil)) == .state(.connected))
    for state in [WiFiState.disconnected, .poweredOff, .unknown] {
        #expect(WiFiOverviewStatus(sample(state, -50)) == .state(state))
    }
    #expect(WiFiOverviewStatus(sample(.connected, -80)) == .signal(.weak))
    #expect(WiFiOverviewStatus(sample(.connected, -60)) == .signal(.good))
}

@Test @MainActor func inspectingAnEarlierOutageKeepsTheLatestOverviewSignal() throws {
    var session = WiFiSession()
    for instant in [0, 1, 2, 400] {
        let time = Double(instant)
        session.append(WiFiSample(time: Date(timeIntervalSince1970: time), monotonicTime: time,
                                  state: instant == 1 ? .disconnected : .connected,
                                  measurements: WiFiMeasurements(rssi: -60)))
    }
    let recording = WiFiRecording(session: session)
    let outage = try #require(session.events.first { $0.kind == .disconnected })
    #expect(!recording.chartWindow.samples.contains(outage.sampleIndex))
    recording.selectRadioEvent(outage.sampleIndex)
    #expect(recording.chartWindow.samples.contains(outage.sampleIndex))
    #expect(recording.radioCursorIndex == outage.sampleIndex)
    #expect(WiFiOverviewStatus(recording.displayedSample) == .state(.disconnected))
    #expect(WiFiOverviewStatus(recording.latestSample) == .signal(.good))
}

@Test @MainActor func dashboardStartsOnOverviewAndCyclesInBothDirections() {
    let recording = WiFiRecording()
    #expect(recording.tab == .overview)
    for expected in [WiFiLoggerTab.recording, .modulation, .overview] {
        recording.tab = recording.tab.adjacent(forward: true)
        #expect(recording.tab == expected)
    }
    for expected in [WiFiLoggerTab.modulation, .recording, .overview] {
        recording.tab = recording.tab.adjacent(forward: false)
        #expect(recording.tab == expected)
    }
}
