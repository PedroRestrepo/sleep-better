import SwiftUI

/// The morning gate: apps stay locked until you get up and scan the tag. Same idea as the
/// locked screen (D35): Lupita, one line, one button, on the sky just before sunrise.
struct MorningScreen: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            LupitaView(pose: "LupitaMorning")
                .frame(maxWidth: 300)
            Text("Good morning")
                .font(Theme.display)
                .foregroundStyle(Theme.Night.cream)
            Text("Scan your tag to start the day")
                .font(.subheadline)
                .foregroundStyle(Theme.Night.cream.opacity(0.7))
                .padding(.top, 6)
            Spacer()
            Button {
                Task { await model.unlockWithTag() }
            } label: {
                Label("Scan tag", systemImage: "wave.3.right")
                    .font(.headline)
                    .foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Theme.accent, in: Capsule())
            }
            Group {
                if model.morningHoldUnlock {
                    HoldToUnlockButton(title: "Hold to start the day", caption: nil, compact: true) {
                        model.unlockByHolding()
                    }
                    .fixedSize()
                } else {
                    EmergencyUnlockLink()
                }
            }
            .font(.subheadline)
            .foregroundStyle(Theme.Night.cream.opacity(0.55))
            .frame(height: 44)
            .padding(.top, 8)
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            LinearGradient(colors: [Theme.Dawn.top, Theme.Dawn.bottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}
