import AppKit
import CoreLocation
import SwiftUI

enum WiFiOverviewStatus: Equatable {
    case signal(WiFiQuality)
    case state(WiFiState)

    init(_ sample: WiFiSample?) {
        if let signal = sample?.connectedMeasurements.signalDBm,
           let quality = WiFiQualityMetric.rssi.quality(for: Double(signal)) {
            self = .signal(quality)
        } else {
            self = .state(sample?.state ?? .unknown)
        }
    }
}

struct WiFiRecordingView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var recording: WiFiRecording
    let accessPointDirectory: WiFiAccessPointDirectory?
    let locationStatus: CLAuthorizationStatus
    let requestLocation: @MainActor () -> Void

    let showMeasurements: () -> Void

    private var overview: Bool { recording.tab == .overview }
    private var session: WiFiSession { recording.session }
    private var palette: WiFiDashboardStyle { WiFiDashboardStyle(colorScheme: colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if overview {
                overviewHeader
                permissionHint
                if session.samples.isEmpty {
                    if recording.isRecording {
                        ProgressView("Идёт запись")
                    } else {
                        Label("Начните запись, чтобы увидеть, когда пропадает связь и как меняется сигнал.",
                              systemImage: "record.circle")
                            .foregroundStyle(palette.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    outageSummary.wifiPanel()
                    eventList.wifiPanel()
                }
                Divider()
                networkQualityControls
                networkQualityStatus
            } else {
                WiFiChartPanel(recording: recording).wifiPanel()
                connectionPanel.wifiPanel()
                stabilitySummary.wifiPanel()
                eventList.wifiPanel()
            }
        }
    }

    private var eventList: some View {
        WiFiEventList(recording: recording, accessPointDirectory: accessPointDirectory,
                      showMeasurements: showMeasurements)
    }

    private var overviewHeader: some View {
        let sample = recording.latestSample
        let status = WiFiOverviewStatus(sample)
        return HStack(spacing: 24) {
            Group {
                switch status {
                case .signal(let quality):
                    Image(systemName: "wifi").foregroundStyle(quality.color)
                case .state(let state):
                    Image(systemName: state == .connected ? "wifi" :
                            state == .unknown ? "questionmark.circle" : "wifi.slash")
                        .foregroundStyle(palette.secondary)
                }
            }
            .font(.system(size: 50, weight: .medium))
            .frame(width: 92, height: 92)
            .background(palette.panel, in: Circle())
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                switch status {
                case .signal(let quality):
                    Text("Сигнал").foregroundStyle(palette.secondary)
                    Text(quality.label)
                        .font(.largeTitle.bold())
                case .state(let state):
                    Text("Wi-Fi").foregroundStyle(palette.secondary)
                    Text(state.displayName).font(.title.bold())
                }
                if let sample {
                    Text("Последний замер") + Text(" · ") +
                        Text(sample.time, format: .dateTime.day().month().hour().minute().second())
                }
            }
            .foregroundStyle(palette.ink)
            .monospacedDigit()
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
        }
        .padding(24)
        .background(palette.selection, in: .rect(cornerRadius: 16))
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
                    if overview {
                        Text("Чтобы показать имя сети, приложению нужен доступ к геолокации.")
                    } else {
                        Text("Для SSID и BSSID нужен доступ к геолокации.")
                    }
                    Button("Разрешить", action: requestLocation)
                } else {
                    Text("Доступ к SSID и BSSID зависит от разрешения в «Системных настройках» → «Конфиденциальность и безопасность» → «Службы геолокации».")
                }
            }
            .font(.subheadline)
        }
    }

    private var outageSummary: some View {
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
        }
    }

    private var stabilitySummary: some View {
        VStack(alignment: .leading, spacing: 10) {
            outageSummary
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
}
