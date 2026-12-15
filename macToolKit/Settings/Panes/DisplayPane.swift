import SwiftUI

struct DisplayPane: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject private var controller = AppState.shared.colorTemperature

    var body: some View {
        HeroCard(tab: .display) {
            StatusColumn(title: "Status", isOn: appState.colorTemperatureEnabled) {
                appState.colorTemperatureEnabled.toggle()
            }
        }

        Card {
            CardRow(title: "Mode",
                    caption: controller.mode == .manual
                        ? "The display stays at the temperature you set below."
                        : "The display warms automatically in the evening and returns to normal in the morning.") {
                Picker("", selection: $controller.mode) {
                    Text("Manual").tag(ColorTemperatureMode.manual)
                    Text("Automatic").tag(ColorTemperatureMode.auto)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 220, alignment: .trailing)
            }
        }

        Card {
            CardRow(title: controller.mode == .manual ? "Temperature" : "Night temperature",
                    caption: "Lower is warmer. Daylight is 6500 K.") {
                ValueBadge(text: "\(Int(controller.kelvin)) K")
            }
            HStack(spacing: 12) {
                Text("Warm")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Slider(value: $controller.kelvin,
                       in: ColorTemperatureController.minKelvin...ColorTemperatureController.maxKelvin,
                       step: 50)
                Text("Daylight")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }

        if controller.mode == .auto {
            Card {
                CardRow(title: "Use location",
                        caption: "Computes sunrise and sunset for your location.") {
                    Toggle("", isOn: $controller.useLocation)
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .labelsHidden()
                }
                if !controller.useLocation {
                    RowDivider()
                    CardRow(title: "Evening starts", caption: nil) {
                        MinutePicker(label: "", minutes: $controller.fallbackSunsetMinutes)
                            .labelsHidden()
                            .frame(width: 110, alignment: .trailing)
                    }
                    RowDivider()
                    CardRow(title: "Morning starts", caption: nil) {
                        MinutePicker(label: "", minutes: $controller.fallbackSunriseMinutes)
                            .labelsHidden()
                            .frame(width: 110, alignment: .trailing)
                    }
                }
                Text("Nights use the temperature above, fading over 30 minutes.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
    }
}
