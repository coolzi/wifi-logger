import SwiftUI

struct WiFiEventList: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var recording: WiFiRecording

    private var session: WiFiSession { recording.session }
    private var palette: WiFiDashboardStyle { WiFiDashboardStyle(colorScheme: colorScheme) }

    let accessPointDirectory: WiFiAccessPointDirectory?
    let showMeasurements: () -> Void

    private var overview: Bool { recording.tab == .overview }

    var body: some View {
        let sessionID = session.id
        let eventIndices = session.events.indices.suffix(overview ? 3 : session.events.count)
        let selectedIndex = overview ? nil : recording.selectedIndex
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("События").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                if overview {
                    Button(action: showMeasurements) {
                        Label("Замеры Wi-Fi", systemImage: "chart.xyaxis.line")
                    }
                    .buttonStyle(.link)
                }
            }
            if eventIndices.isEmpty {
                Text("Событий пока нет").foregroundStyle(.secondary).font(.subheadline)
            } else {
                LazyVStack(spacing: 2) {
                    ForEach(eventIndices.reversed(), id: \.self) { eventIndex in
                        if session.id == sessionID, session.events.indices.contains(eventIndex) {
                            let event = session.events[eventIndex]
                            let index = event.sampleIndex
                            eventRow(event, sessionID: sessionID, sample: session.samples[index],
                                     previous: session.samples[index - 1].measurements, isSelected: selectedIndex == index)
                        }
                    }
                }
            }
        }
    }

    private func eventRow(_ event: WiFiEvent, sessionID: UUID, sample: WiFiSample, previous: WiFiMeasurements,
                          isSelected: Bool) -> some View {
        Button {
            guard session.id == sessionID else { return }
            recording.selectRadioEvent(event.sampleIndex)
            if overview { showMeasurements() }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Text(sample.time, format: WiFiTimelineChart.clock)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Image(systemName: event.kind.icon)
                    .foregroundStyle(event.kind.color)
                    .frame(width: 16)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(event.kind.title)
                        Spacer()
                        if overview {
                            Image(systemName: "chevron.forward")
                                .foregroundStyle(palette.secondary)
                                .accessibilityHidden(true)
                        } else if let detail = eventDetail(event, previous: previous, current: sample.measurements) {
                            Text(detail).foregroundStyle(.secondary)
                        }
                    }
                    if !overview, let transition = accessPointTransition(event, previous: previous, current: sample.measurements) {
                        Text(transition)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .font(.subheadline)
            .padding(8)
            .background(isSelected ? Color.accentColor.opacity(0.14) : .clear, in: .rect(cornerRadius: 5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func accessPointTransition(_ event: WiFiEvent, previous: WiFiMeasurements, current: WiFiMeasurements) -> String? {
        guard event.kind == .accessPointChanged,
              let before = previous.bssid, let after = current.bssid else { return nil }
        return "\(accessPointLabel(before)) → \(accessPointLabel(after))"
    }

    private func accessPointLabel(_ bssid: String) -> String {
        guard let name = accessPointDirectory?.name(for: bssid) else { return bssid }
        return "\(name) (\(bssid))"
    }

    private func eventDetail(_ event: WiFiEvent, previous: WiFiMeasurements, current: WiFiMeasurements) -> String? {
        if let duration = event.duration {
            return String(localized: "Через \(duration.formatted(.number.precision(.fractionLength(0 ... 2)))) с")
        }
        if event.kind == .channelChanged,
           let before = previous.channel?.displayChartLabel,
           let after = current.channel?.displayChartLabel {
            return "\(before) → \(after)"
        }
        if event.kind == .accessPointChanged,
           let before = previous.channel?.number,
           let after = current.channel?.number,
           before != after {
            return String(localized: "Канал \(before) → \(after)")
        }
        return nil
    }
}
