import SwiftUI
import Charts

/// Home-screen card: does Lupita actually help you sleep?
struct SleepCard: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if !model.healthEnabled {
            connectPrompt
        } else if let report = model.sleepReport {
            if report.nights.isEmpty {
                noData
            } else if let gained = report.minutesGained {
                NavigationLink {
                    SleepInsightsView(report: report).environmentObject(model)
                } label: {
                    result(report, gained: gained)
                }
            } else {
                collecting(report)
            }
        } else {
            HStack {
                ProgressView()
                Text("Reading Apple Health…").foregroundStyle(.secondary)
            }
        }
    }

    private var connectPrompt: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Does Lupita help you sleep?", systemImage: "heart.text.square.fill")
                .font(.headline)
                .foregroundStyle(.primary, .pink)
            Text(
                "Connect Apple Health to compare the sleep you get on guarded nights with every other night. Your data stays on your iPhone."
            )
            .font(.subheadline).foregroundStyle(.secondary)
            Button("Connect Apple Health") { Task { await model.connectHealth() } }
                .buttonStyle(.bordered)
        }
        .padding(.vertical, 4)
    }

    private var noData: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("No sleep data yet", systemImage: "moon.zzz")
                .font(.headline)
            Text(
                "Wear your Apple Watch to bed, or set a Sleep Schedule in the Health app. If you turned off access, go to Settings › Health › Data Access & Devices › Nightlock."
            )
            .font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private func collecting(_ report: SleepReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Lupita's taking notes", systemImage: "chart.bar.xaxis")
                .font(.headline)
            Text(
                "She needs \(SleepReport.minimumNights) guarded nights and \(SleepReport.minimumNights) other nights with sleep data to compare."
            )
            .font(.subheadline).foregroundStyle(.secondary)
            progressRow("Guarded nights", count: report.guarded.count)
            progressRow("Other nights", count: report.other.count)
        }
        .padding(.vertical, 4)
    }

    private func progressRow(_ title: String, count: Int) -> some View {
        let n = SleepReport.minimumNights
        return HStack {
            Text(title).font(.subheadline)
            Spacer()
            ProgressView(value: Double(min(count, n)), total: Double(n)).frame(width: 90)
            Text("\(min(count, n))/\(n)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
        }
    }

    private func result(_ report: SleepReport, gained: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(SleepReport.headline(gained))
                .font(.system(.title2, design: .rounded).bold())
                .foregroundStyle(gained >= 5 ? Color.accentColor : .primary)
            Text("on guarded nights vs. other nights")
                .font(.subheadline).foregroundStyle(.secondary)
            if let g = report.guardedBedtime, let o = report.otherBedtime {
                Label(
                    "Asleep around \(SleepReport.clock(g)) vs. \(SleepReport.clock(o))", systemImage: "bed.double.fill"
                )
                .font(.footnote).foregroundStyle(.secondary)
                .padding(.top, 2)
            }
        }
        .padding(.vertical, 4)
    }
}

/// The full comparison.
struct SleepInsightsView: View {
    @EnvironmentObject var model: AppModel
    let report: SleepReport

    var body: some View {
        List {
            Section {
                VStack(spacing: 12) {
                    Image((report.minutesGained ?? 0) >= 5 ? "LupitaProud" : "LupitaAsleep")
                        .resizable().scaledToFit().frame(width: 140)
                    if let gained = report.minutesGained {
                        Text(SleepReport.headline(gained))
                            .font(.system(.largeTitle, design: .rounded).bold())
                        Text(summary(gained))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .listRowBackground(Color.clear)

            Section("Average time asleep") {
                if let g = report.guardedSleep, let o = report.otherSleep {
                    let top = max(g, o)
                    bar("Guarded", count: report.guarded.count, value: g, top: top, color: .accentColor)
                    bar("Other nights", count: report.other.count, value: o, top: top, color: .secondary)
                }
            }

            Section("Usually asleep by") {
                if let g = report.guardedBedtime, let o = report.otherBedtime {
                    row("Guarded nights", SleepReport.clock(g), icon: "moon.fill")
                    row("Other nights", SleepReport.clock(o), icon: "moon")
                }
            }

            Section {
                Chart(report.nights.suffix(14)) { night in
                    BarMark(
                        x: .value("Night", night.evening, unit: .day),
                        y: .value("Hours", night.asleep / 3600)
                    )
                    .foregroundStyle(by: .value("Night", night.guarded ? "Guarded" : "Other"))
                    .cornerRadius(4)
                }
                .chartForegroundStyleScale(["Guarded": Color.accentColor, "Other": Color.secondary.opacity(0.5)])
                .chartYAxisLabel("hours")
                .frame(height: 180)
                .padding(.vertical, 6)
            } header: {
                Text("Last 14 nights")
            } footer: {
                Text(
                    "From Apple Health, last \(SleepReport.windowDays) days. A night is guarded when a lock of 3 hours or more ran to the end. Your sleep data stays on your iPhone. This is a simple comparison, not medical advice."
                )
            }
        }
        .navigationTitle("Sleep")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func summary(_ gained: Int) -> String {
        let earlier = report.minutesEarlier ?? 0
        let bed = earlier >= 5 ? " and you fall asleep about \(earlier) min earlier" : ""
        if gained >= 5 { return "When Lupita guards your phone, you sleep longer\(bed)." }
        if gained <= -5 { return "So far, guarded nights aren't giving you more sleep. Try locking a little earlier." }
        return "So far your sleep is about the same either way\(bed)."
    }

    private func bar(_ title: String, count: Int, value: TimeInterval, top: TimeInterval, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Text("\(count) nights").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text(SleepReport.duration(value)).font(.subheadline.monospacedDigit())
            }
            GeometryReader { g in
                Capsule().fill(color).frame(width: g.size.width * value / max(top, 1))
            }
            .frame(height: 10)
        }
        .padding(.vertical, 4)
    }

    private func row(_ title: String, _ value: String, icon: String) -> some View {
        HStack {
            Label(title, systemImage: icon)
            Spacer()
            Text(value).foregroundStyle(.secondary).monospacedDigit()
        }
    }
}
