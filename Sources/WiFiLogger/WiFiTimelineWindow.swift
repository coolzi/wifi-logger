import Foundation

/// A shared window in monotonic seconds. Keep only scalar bounds so the
/// recording can continue appending to its buffers without retaining a snapshot.
struct WiFiTimelineWindow {
    let origin: TimeInterval
    let liveEnd: TimeInterval
    let observed: ClosedRange<TimeInterval>

    init(session: WiFiSession, snapshots: [WiFiModulationSnapshot], span: WiFiChartSpan,
         pinnedEnd: TimeInterval?) {
        let start = session.samples.first?.monotonicTime ?? snapshots.first?.startedUptime
            ?? session.networkQualityMarkers.first?.uptime ?? session.gatewayProbes.first?.uptime ?? 0
        origin = start
        let first = min(start, snapshots.first?.startedUptime ?? start,
                        session.networkQualityMarkers.first?.uptime ?? start, session.gatewayProbes.first?.uptime ?? start)
        let radioEnd = start + (session.chartTimes.last ?? 0)
        liveEnd = max(radioEnd, snapshots.last?.lastObservationUptime ?? radioEnd,
                      session.networkQualityMarkers.last?.uptime ?? radioEnd, session.gatewayProbes.last?.uptime ?? radioEnd)
        let end = min(liveEnd, max(first, pinnedEnd ?? liveEnd))
        observed = max(first, end - span.seconds)...end
    }

    /// Padding is for drawing only. Selection and filtering use observed times.
    var plot: ClosedRange<TimeInterval> {
        observed.lowerBound...max(observed.upperBound, observed.lowerBound + 5)
    }

    func markers(in session: WiFiSession) -> ArraySlice<WiFiNetworkQualityMarker> {
        let markers = session.networkQualityMarkers
        return markers[markers.indices(in: observed, time: \.uptime)]
    }

    func probes(in session: WiFiSession) -> ArraySlice<WiFiGatewayProbe> {
        let probes = session.gatewayProbes
        return probes[probes.indices(in: observed, time: \.uptime)]
    }

    func radioWindow(in session: WiFiSession) -> WiFiChartWindow {
        // Allow one floating-point step when translating normalized radio times.
        let bounds = observed.lowerBound.nextDown...observed.upperBound.nextUp
        let samples = session.chartTimes.indices(in: bounds) { origin + $0 }
        let domain = plot
        var startTime = domain.lowerBound - origin
        var endTime = domain.upperBound - origin
        if let first = samples.first, let last = samples.last {
            // Preserve boundary points if translating the domain rounds by a ULP.
            startTime = min(startTime, session.chartTimes[first])
            endTime = max(endTime, session.chartTimes[last])
        }
        return WiFiChartWindow(samples: samples, times: startTime...endTime)
    }

    func modulationIndices(in snapshots: [WiFiModulationSnapshot]) -> Range<Int> {
        let first = snapshots.partitionIndex { $0.lastObservationUptime >= observed.lowerBound }
        let end = snapshots.partitionIndex { $0.finishedUptime > observed.upperBound }
        return first..<end
    }
}

private extension Array {
    // The points must be ordered by time. Both window boundaries are inclusive.
    func indices(in window: ClosedRange<TimeInterval>, time: (Element) -> TimeInterval) -> Range<Int> {
        let first = partitionIndex { time($0) >= window.lowerBound }
        let end = partitionIndex { time($0) > window.upperBound }
        return first..<end
    }
}
