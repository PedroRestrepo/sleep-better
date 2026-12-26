import SwiftUI

/// "Tomorrow" on the home screen, like iOS Clock's "Change next alarm": change one morning's
/// wake-up (and so the lock's end, the morning scan and the alarm) or skip its alarm, without
/// touching the weekly schedule.
struct TomorrowRow: View {
    @EnvironmentObject var model: AppModel
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Label("Tomorrow", systemImage: "alarm")
                Spacer()
                Text(summary).foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
            }
        }
        .foregroundStyle(.primary)
        .accessibilityHint("Change tomorrow's wake-up or skip the alarm")
    }

    private var summary: String {
        let time = model.tomorrowWake.formatted(date: .omitted, time: .shortened)
        var parts = ["Wake \(time)"]
        if model.tomorrowChange?.wake != nil { parts.append("changed") }
        if model.wakeAlarm, WakeAlarm.isAvailable {
            parts.append(model.tomorrowChange?.skipAlarm == true ? "no alarm" : "alarm on")
        }
        return parts.joined(separator: " · ")
    }
}

struct TomorrowSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var wake: Date
    @State private var alarmOn: Bool
    let onEditSchedule: () -> Void

    init(model: AppModel, onEditSchedule: @escaping () -> Void) {
        _wake = State(initialValue: model.tomorrowWake)
        _alarmOn = State(initialValue: model.tomorrowChange?.skipAlarm != true)
        self.onEditSchedule = onEditSchedule
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Wake up", selection: $wake, displayedComponents: .hourAndMinute)
                    if model.wakeAlarm, WakeAlarm.isAvailable {
                        Toggle("Alarm", isOn: $alarmOn)
                    }
                } header: {
                    Text(morningName)
                } footer: {
                    Text(
                        "Only changes \(morningName). A lock tonight lasts until then; your weekly schedule stays the same."
                    )
                }
                if model.tomorrowChange != nil {
                    Section {
                        Button("Back to usual (\(usualTime))") {
                            model.resetTomorrow()
                            dismiss()
                        }
                    }
                }
                Section {
                    Button("Edit schedule") {
                        dismiss()
                        onEditSchedule()
                    }
                }
            }
            .navigationTitle("Tomorrow")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        model.setTomorrow(wake: wake, skipAlarm: !alarmOn)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// "Saturday morning".
    private var morningName: String {
        let morning =
            Calendar.current.date(byAdding: .day, value: 1, to: model.tomorrowEvening) ?? model.tomorrowEvening
        return morning.formatted(.dateTime.weekday(.wide)) + " morning"
    }

    private var usualTime: String {
        AppModel.clockTime(model.usualTomorrowWake).formatted(date: .omitted, time: .shortened)
    }
}
