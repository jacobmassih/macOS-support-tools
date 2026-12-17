import SwiftUI

struct ThermalSettingsView: View {
    @Environment(ThermalManager.self) private var thermalManager

    var body: some View {
        @Bindable var thermalManager = thermalManager

        SettingsHeader(
            title: "System Monitor",
            subtitle: "Show live CPU, GPU, and memory usage and best-effort chip temperatures in the menu bar."
        )

        SettingsCard {
            SettingToggleRow(
                title: "Show system stats in menu bar",
                subtitle: "Display live system metrics alongside the menu bar icon.",
                systemImage: "cpu",
                isOn: $thermalManager.showSystemStatsInMenuBar
            )

            Divider()

            SettingToggleRow(
                title: "Show CPU, GPU & memory usage",
                subtitle: "Include CPU %, GPU %, and memory utilization.",
                systemImage: "gauge.with.dots.needle.33percent",
                isOn: $thermalManager.showUsagePercentages
            )
            .padding(.leading, 18)
            .disabled(!thermalManager.showSystemStatsInMenuBar)

            Divider()

            SettingToggleRow(
                title: "Include CPU & GPU temperatures",
                subtitle: "Append best-effort native chip temperatures (°C) when SMC sensors are available.",
                systemImage: "thermometer.medium",
                isOn: $thermalManager.showTemperatures
            )
            .padding(.leading, 18)
            .disabled(!thermalManager.showSystemStatsInMenuBar)
        }

        SettingsCard {
            VStack(alignment: .leading, spacing: 8) {
                Label(thermalManager.cpuDetailDescription, systemImage: "cpu")
                Label(thermalManager.gpuDetailDescription, systemImage: "display")
                Label(thermalManager.memoryDetailDescription, systemImage: "memorychip")
                Label(thermalManager.statusDescription, systemImage: "info.circle")
                Label("Last updated: \(thermalManager.lastUpdatedDescription)", systemImage: "clock")

                if let lastError = thermalManager.reading.lastError {
                    Label(lastError, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }
}
