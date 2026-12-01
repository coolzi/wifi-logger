import AppKit
import CoreLocation
import SwiftUI

struct WiFiRecordingView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var recording: WiFiRecording
    let accessPointDirectory: WiFiAccessPointDirectory?
    let locationStatus: CLAuthorizationStatus
    let requestLocation: @MainActor () -> Void

    private var session: WiFiSession { recording.session }
    private var palette: WiFiDashboardStyle { WiFiDashboardStyle(colorScheme: colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            dashboardPanel(connectionPanel)
            dashboardPanel(timeline)
            dashboardPanel(stabilitySummary)
            dashboardPanel(eventList)
        }
    }

    private func dashboardPanel(_ content: some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9)
        return content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.panel, in: shape)
            .overlay { shape.strokeBorder(palette.border).allowsHitTesting(false) }
    }

    private var chartControls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                chartToggles
                rightAxisPicker
            }
            VStack(alignment: .leading, spacing: 8) {
                chartToggles
                rightAxisPicker
            }
        }
    }

    private var chartToggles: some View {
        let trends: [WiFiTrend] = [.signal, .noise, .channel, .phyMode]
        return HStack(spacing: 6) {
            ForEach(trends, id: \.self) { trend in
                let isOn = recording.chartTrends.contains(trend)
                let label = trend.label
                let title = trend == .signal ? "RSSI" : label
                Toggle(isOn: Binding(get: { recording.chartTrends.contains(trend) }, set: {
                    recording.setChartTrend(trend, visible: $0)
                })) {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark")
                            .font(.caption2.weight(.semibold))
                            .frame(width: 10)
                            .opacity(isOn ? 1 : 0)
                            .accessibilityHidden(true)
                        Text(title)
                    }
                }
                .toggleStyle(WiFiChartToggleStyle(palette: palette))
                .disabled(recording.chartTrends == [trend])
                .accessibilityLabel(label)
                .accessibilityInputLabels(title == label ? [label] : [title, label])
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var rightAxisPicker: some View {
        HStack(spacing: 6) {
            Text("Правая ось")
                .font(.subheadline)
                .foregroundStyle(palette.secondary)
                .accessibilityHidden(true)
            WiFiRightAxisPicker(selection: recording.chartRightAxisTrend, canTurnOff: recording.canHideChartRightAxis,
                                palette: palette,
                                onSelect: recording.setChartRightAxisTrend)
                .frame(minHeight: 29)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var connectionPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 24) {
                    connectionFields
                    networkQualityControls.fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: 10) {
                    connectionFields
                    networkQualityControls
                }
            }
            accessPointDetail
            permissionHint
            networkQualityStatus
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var networkQualityControls: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                recording.requestNetworkQuality()
            } label: {
                Text("Проверить скорость интернета")
            }
            .buttonStyle(WiFiDashboardButtonStyle(palette: palette))
            .disabled(recording.networkQualityState.runID != nil)
            .accessibilityHint("Тест нагружает интернет-канал.")
            Text("Тест нагружает интернет-канал.")
                .font(.caption)
                .foregroundStyle(palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var networkQualityStatus: some View {
        switch recording.networkQualityState {
        case .idle:
            EmptyView()
        case .running:
            Text("Идёт проверка скорости интернета…")
        case .measured(let result):
            let speedFormat = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...2))
            let download = result.downloadMbps.formatted(speedFormat)
            let upload = result.uploadMbps.formatted(speedFormat)
            let rpm = result.rpm.formatted(.number.precision(.fractionLength(0)))
            Text("Скачивание \(download) Мбит/с · Отдача \(upload) Мбит/с · \(rpm) RPM")
                .textSelection(.enabled)
        case .failed(.noInterface):
            Text("Включите Wi-Fi и повторите проверку.")
        case .failed(.timedOut):
            Text("Проверка скорости заняла слишком много времени. Повторите попытку.")
        case .failed(.failed):
            Text("Не удалось измерить скорость интернета. Проверьте подключение и повторите попытку.")
        }
    }

    private var connectionFields: some View {
        let fields = recording.displayedSample?.connectedMeasurements
        return HStack(alignment: .top, spacing: 14) {
            parameter("Канал", fields?.channel?.displayLabel)
            parameter("Режим", fields?.wifiGenerationLabel)
            parameter("Скорость передачи", fields?.displayTransmitRate)
        }
    }

    private var accessPointDetail: some View {
        let bssid = recording.displayedSample?.connectedMeasurements.bssid
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("BSSID").foregroundStyle(palette.secondary)
            Text(bssid ?? "—").monospacedDigit().textSelection(.enabled)
            if let name = accessPointDirectory?.name(for: bssid) {
                Text(name).textSelection(.enabled)
            }
        }
        .font(.caption)
        .accessibilityElement(children: .combine)
    }

    private func parameter(_ title: LocalizedStringKey, _ value: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(palette.secondary)
            Text(value ?? "—")
                .font(.subheadline.weight(.medium).monospacedDigit())
                .foregroundStyle(value == nil ? palette.secondary : palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .frame(minWidth: 95, maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var permissionHint: some View {
        let current = recording.latestSample
        if current?.state == .connected, current?.connectedMeasurements.bssid == nil,
           locationStatus == .notDetermined || locationStatus == .denied || locationStatus == .restricted {
            HStack(spacing: 10) {
                if locationStatus == .notDetermined {
                    Text("Для SSID и BSSID нужен доступ к геолокации.")
                    Button("Разрешить", action: requestLocation)
                } else {
                    Text("Доступ к SSID и BSSID зависит от разрешения в «Системных настройках» → «Конфиденциальность и безопасность» → «Службы геолокации».")
                }
            }
            .font(.subheadline)
        }
    }

    private var timeline: some View {
        let sessionID = session.id
        let sampleCount = session.samples.count
        let displayedSample = recording.displayedSample
        let fields = displayedSample?.connectedMeasurements
        let selected = recording.chartTrends
        let readouts = recording.chartLanes.flatMap(\.trends).filter(selected.contains)
        let readoutColumns = Array(repeating: GridItem(.flexible(minimum: 135), spacing: 8, alignment: .top),
                                   count: min(3, readouts.count))
        let additional: [WiFiTrend] = recording.selectedIndex == nil ? [] : [.signal, .noise, .snr].filter { !selected.contains($0) }
        let window = recording.chartWindow
        let range = window.samples
        let networkQualityMarkers = recording.visibleNetworkQualityMarkers
        let probes = selected.contains(.gatewayRTT) ? recording.visibleGatewayProbes : []
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text("Графики").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                if !range.isEmpty, let sample = displayedSample {
                    let time = recording.isShowingHistory
                        ? WiFiInspectionTime.observation(sample.time, comparedTo: recording.inspectedAt)
                        : sample.time.formatted(WiFiTimelineChart.clock)
                    if let time {
                        Text("Замер Wi-Fi · \(time)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(palette.secondary)
                            .multilineTextAlignment(.trailing)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            chartControls
            VStack(alignment: .leading, spacing: 4) {
                LazyVGrid(columns: readoutColumns, alignment: .leading, spacing: 8) {
                    ForEach(readouts, id: \.self) { trend in
                        chartReadout(trend, fields: fields)
                    }
                }
                if let sample = displayedSample, !additional.isEmpty {
                    let summary = additional.map { trend in
                        guard case let .number(value)? = trend.value(in: sample) else { return "\(trend.label) —" }
                        let metric: WiFiQualityMetric = trend == .snr ? .snr : .rssi
                        return "\(trend.label) \(value.formatted()) \(metric.unit)"
                    }.joined(separator: " · ")
                    Text(summary)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if range.isEmpty, probes.isEmpty, networkQualityMarkers.isEmpty {
                let title: LocalizedStringKey = sampleCount == 0 && !recording.isShowingHistory
                    ? "Запись ещё не началась" : "Нет замеров за этот период"
                ContentUnavailableView(title, systemImage: "waveform.path")
                    .frame(maxWidth: .infinity)
                    .frame(height: WiFiTimelineChart.height)
            } else {
                WiFiTimelineChart(recording: recording, content: .init(
                    session: session, window: window, selectedIndex: recording.radioCursorIndex, trends: selected,
                    networkQualityMarkers: networkQualityMarkers, gatewayProbes: probes, chartOrigin: recording.chartOrigin,
                    inspectedUptime: recording.inspectedUptime, inspectedAt: recording.inspectedAt))
                .equatable()
                .frame(height: WiFiTimelineChart.height)
                // Swift Charts centers the last time label when its tick is near the right edge.
                .padding(.trailing, 16)
                .environment(\.layoutDirection, .leftToRight)
            }
            if sampleCount > max(1, range.count) {
                chartNavigation(in: range)
                    .environment(\.layoutDirection, .leftToRight)
            } else if range.isEmpty, sampleCount > 0 {
                Button("К замеру") { moveChart(to: 0, in: sessionID) }
            }
            if !selected.isDisjoint(with: [.signal, .noise, .snr]) {
                DisclosureGroup("Как читать цвета") {
                    VStack(alignment: .leading, spacing: 8) {
                        if !selected.isDisjoint(with: [.signal, .noise]) { qualityLegend }
                        if selected.contains(.snr) { snrLegend }
                    }
                    .font(.caption)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 6)
                }
                .font(.subheadline)
            }
        }
    }

    @ViewBuilder private func chartReadout(_ trend: WiFiTrend, fields: WiFiMeasurements?) -> some View {
        switch trend {
        case .signal:
            qualityReadout(trend.label, value: fields?.signalDBm, metric: .rssi, trend: trend)
        case .noise:
            qualityReadout(trend.label, value: fields?.noiseDBm, metric: .noise, trend: trend)
        case .snr:
            qualityReadout(trend.label, value: fields?.snrDB, metric: .snr, trend: trend)
        case .channel:
            readout(trend.label, value: fields?.channel?.displayChartLabel, trend: trend)
        case .phyMode:
            readout(trend.label, value: fields?.wifiGenerationLabel, trend: trend)
        case .transmitRate:
            readout(trend.label, value: fields?.displayTransmitRate, trend: trend)
        case .gatewayRTT:
            let probe = recording.displayedGatewayProbe
            let detail = probe.map { probe in
                let time = recording.inspectedAt.flatMap { WiFiInspectionTime.observation(probe.time, comparedTo: $0) }
                    ?? probe.time.formatted(WiFiTimelineChart.clock)
                return String(localized: "Время пробы · \(time)")
            }
            let valueFont: Font = switch probe?.result {
            case .timeout, .unavailable: .subheadline
            default: .system(size: 19)
            }
            readout(trend.label, value: probe?.result.displayLabel, trend: trend, detail: detail, valueFont: valueFont)
        }
    }

    private func chartNavigation(in range: Range<Int>) -> some View {
        let title: LocalizedStringKey = "Окно графика"
        let sessionID = session.id
        let last = session.samples.count - 1
        let endIndex = range.last ?? min(range.lowerBound, last)
        let next = range.isEmpty
            ? (range.lowerBound <= last ? range.lowerBound : nil)
            : session.nextChartEnd(after: endIndex, span: recording.chartSpan)
        let position = Binding(
            get: { Double(endIndex) },
            set: { moveChart(to: Int($0.rounded()), in: sessionID) }
        )
        return HStack(spacing: 12) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize()
                .accessibilityHidden(true)
            Button {
                moveChart(to: range.lowerBound - 1, in: sessionID)
            } label: {
                Label("Предыдущие замеры", systemImage: "chevron.left").labelStyle(.iconOnly)
            }
            .disabled(range.lowerBound == 0)
            // A stepped SwiftUI slider lays out a mark for every step.
            Slider(value: position, in: 0...Double(last)) {
                Text(title)
            }
            .labelsHidden()
            .accessibilityValue(range.isEmpty ? String(localized: "Нет замеров за этот период")
                : WiFiInspectionTime.timestamp(session.samples[endIndex].time))
            Button {
                if let next { moveChart(to: next, in: sessionID) }
            } label: {
                Label("Следующие замеры", systemImage: "chevron.right").labelStyle(.iconOnly)
            }
            .disabled(next == nil)
        }
    }

    private func moveChart(to endIndex: Int, in sessionID: UUID) {
        guard session.id == sessionID else { return }
        recording.moveRadioWindow(to: endIndex)
    }

    private func qualityReadout(_ title: String, value: Int?, metric: WiFiQualityMetric,
                                trend: WiFiTrend? = nil) -> some View {
        let quality = metric.quality(for: value.map(Double.init))
        return readout(title, value: value.map { "\($0.formatted()) \(metric.unit)" },
                       trend: trend, qualityLabel: quality.map { metric.label(for: $0) })
    }

    private func readout(_ title: String, value: String?, trend: WiFiTrend? = nil,
                         qualityLabel: String? = nil,
                         detail: String? = nil, valueFont: Font = .system(size: 19)) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                if let trend {
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: 1))
                        path.addLine(to: CGPoint(x: 12, y: 1))
                    }
                    .stroke(palette.series(trend), style: trend.stroke)
                    .frame(width: 12, height: 2)
                    .accessibilityHidden(true)
                }
                Text(title).foregroundStyle(palette.secondary).font(.caption)
            }
            Text(value ?? "—")
                .font(valueFont.weight(.semibold).monospacedDigit())
                .foregroundStyle(value == nil ? palette.secondary : palette.ink)
            if let explanation = detail ?? qualityLabel {
                Text(explanation)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(palette.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading)
        .background(palette.tile, in: RoundedRectangle(cornerRadius: 7))
        .accessibilityElement(children: .combine)
    }

    private var qualityLegend: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 12) {
                Text("RSSI, дБм").frame(width: 65, alignment: .leading)
                legendItem("≥ −67", quality: .good)
                legendItem("−70…<−67", quality: .fair)
                legendItem("−80…<−70", quality: .weak)
                legendItem("< −80", quality: .poor)
            }
            HStack(spacing: 12) {
                Text("Шум, дБм").frame(width: 65, alignment: .leading)
                legendItem("≤ −92", quality: .good, metric: .noise)
                legendItem(">−92…≤−87", quality: .fair, metric: .noise)
                legendItem("> −87", quality: .poor, metric: .noise)
            }
            Text("Шум показан пунктиром. Пороги качества шума рассчитаны для сигнала −67 дБм. Фактическое соотношение — SNR.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var snrLegend: some View {
        HStack(spacing: 12) {
            Text("SNR, дБ").frame(width: 65, alignment: .leading)
            legendItem("≥ 25", quality: .good, metric: .snr)
            legendItem("20…<25", quality: .fair, metric: .snr)
            legendItem("< 20", quality: .poor, metric: .snr)
        }
    }

    private func legendItem(_ title: String, quality: WiFiQuality, metric: WiFiQualityMetric = .rssi) -> some View {
        HStack(spacing: 4) {
            Circle().fill(quality.color).frame(width: 7, height: 7).accessibilityHidden(true)
            Text(title)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(metric.label(for: quality)): \(title)")
    }

    private var stabilitySummary: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Обрывы за всю запись").font(.headline).accessibilityAddTraits(.isHeader)
            HStack(alignment: .top, spacing: 16) {
                parameter("Обрывов замечено", session.outages.count.formatted())
                    .help("Переходы из подключённого состояния в отсутствие связи или выключенный Wi-Fi.")
                parameter("Без связи", approximateDuration(session.outages.totalDuration))
                    .help("Наблюдаемое время без связи, включая периоды, начавшиеся до записи. Сон, паузы и неизвестное состояние исключены.")
                parameter("Самый долгий период", approximateDuration(session.outages.longestDuration))
                    .help("Самый длинный непрерывно наблюдавшийся период без связи, включая текущий. Длительность ограничена записанными замерами.")
            }
            Divider()
            Text("Колебания за 60 с на момент последнего замера").font(.headline).accessibilityAddTraits(.isHeader)
            HStack(alignment: .top, spacing: 16) {
                variationReadout("RSSI", variation: session.rssiVariation, unit: WiFiQualityMetric.rssi.unit)
                variationReadout("SNR", variation: session.snrVariation, unit: WiFiQualityMetric.snr.unit)
            }
        }
    }

    private func approximateDuration(_ duration: TimeInterval) -> String {
        String(localized: "≈ \(duration.formatted(.number.precision(.fractionLength(0 ... 1)))) с")
    }

    private func variationReadout(_ title: LocalizedStringKey, variation: WiFiSignalVariation, unit: String) -> some View {
        let range = variation.minimum.flatMap { minimum in
            variation.maximum.map { maximum in
                minimum == maximum ? "\(minimum) \(unit)" : "\(minimum)…\(maximum) \(unit)"
            }
        }
        let decibels = WiFiQualityMetric.snr.unit
        let spread = variation.spread.map { "\($0) \(decibels)" } ?? "—"
        let change = variation.change.map { "\($0 > 0 ? "+" : "")\($0) \(decibels)" } ?? "—"
        return VStack(alignment: .leading, spacing: 3) {
            parameter(title, range)
            Text("Размах \(spread) · изменение с предыдущего замера \(change)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .help("Окно в 60 секунд заканчивается последним замером и включает его. Размах — максимум минус минимум. Изменение считается относительно соседнего замера без паузы.")
        .accessibilityElement(children: .combine)
    }

    private var eventList: some View {
        let sessionID = session.id
        let eventIndices = session.events.indices
        let selectedIndex = recording.selectedIndex
        return VStack(alignment: .leading, spacing: 8) {
            Text("События").font(.headline).accessibilityAddTraits(.isHeader)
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
                        if let detail = eventDetail(event, previous: previous, current: sample.measurements) {
                            Text(detail).foregroundStyle(.secondary)
                        }
                    }
                    if let transition = accessPointTransition(event, previous: previous, current: sample.measurements) {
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

private struct WiFiDashboardButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    let palette: WiFiDashboardStyle
    var isSelected = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6)
        return configuration.label
            .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected ? palette.accent : palette.ink)
            .padding(.horizontal, 8)
            .frame(minHeight: 29)
            .background(isSelected || configuration.isPressed ? palette.selection : palette.tile, in: shape)
            .overlay { shape.strokeBorder(isFocused ? palette.accent : palette.border,
                                          lineWidth: isFocused ? 2 : 1).allowsHitTesting(false) }
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.56)
    }
}

private struct WiFiChartToggleStyle: ToggleStyle {
    let palette: WiFiDashboardStyle

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            configuration.label
        }
        .buttonStyle(WiFiDashboardButtonStyle(palette: palette, isSelected: configuration.isOn))
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.checkbox)
        }
    }
}

// SwiftUI's segmented Picker does not apply a disabled state to an individual segment on macOS.
private struct WiFiRightAxisPicker: NSViewRepresentable {
    private static let trends: [WiFiTrend?] = [.gatewayRTT, .snr, .transmitRate, nil]

    let selection: WiFiTrend?
    let canTurnOff: Bool
    let palette: WiFiDashboardStyle
    let onSelect: @MainActor (WiFiTrend?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onSelect: onSelect)
    }

    func makeNSView(context: Context) -> NSSegmentedControl {
        let labels = ["RTT", "SNR", "PHY", String(localized: "Выкл.")]
        let control = NSSegmentedControl(labels: labels,
                                         trackingMode: .selectOne, target: context.coordinator,
                                         action: #selector(Coordinator.selectSegment(_:)))
        control.controlSize = .regular
        control.segmentStyle = .rounded
        let font = NSFont.systemFont(ofSize: 13)
        control.font = font
        for (index, label) in labels.enumerated() {
            let width = NSAttributedString(string: label, attributes: [.font: font]).size().width
            control.setWidth(ceil(width) + 18, forSegment: index)
        }
        control.setAccessibilityLabel(String(localized: "Правая ось"))
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.onSelect = onSelect
        let selectionColor = NSColor(palette.selection)
        if control.selectedSegmentBezelColor != selectionColor {
            control.selectedSegmentBezelColor = selectionColor
        }
        control.userInterfaceLayoutDirection = context.environment.layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
        if let off = Self.trends.firstIndex(of: nil) {
            control.setEnabled(canTurnOff, forSegment: off)
        }
        let selected = Self.trends.firstIndex(of: selection) ?? -1
        if control.selectedSegment != selected {
            control.selectedSegment = selected
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSSegmentedControl, context: Context) -> CGSize? {
        nsView.fittingSize
    }

    @MainActor final class Coordinator: NSObject {
        var onSelect: @MainActor (WiFiTrend?) -> Void

        init(onSelect: @escaping @MainActor (WiFiTrend?) -> Void) {
            self.onSelect = onSelect
        }

        @objc func selectSegment(_ control: NSSegmentedControl) {
            let segment = control.selectedSegment
            guard trends.indices.contains(segment), control.isEnabled(forSegment: segment) else { return }
            onSelect(trends[segment])
        }
    }
}
