import SwiftUI

struct SettingsPageView: View {
    @Environment(\.fluent) private var fluent
    @Environment(\.colorScheme) private var systemScheme
    @Bindable var viewModel: AppViewModel

    var body: some View {
        let isDarkBinding = Binding<Bool>(
            get: { viewModel.resolveIsDark(systemScheme: systemScheme) },
            set: { viewModel.setDarkTheme($0) }
        )

        VStack(alignment: .leading, spacing: 0) {
            Text("Settings")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(fluent.textPrimary)
            Text("Customize FilterCheck appearance and macOS integration")
                .font(.system(size: 13))
                .foregroundStyle(fluent.textSecondary)
                .padding(.top, 3)
                .padding(.bottom, 22)

            VStack(spacing: 10) {
                // Dark / Light Theme SettingsCard
                FluentCard(cornerRadius: 8, padding: EdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18)) {
                    HStack(spacing: 16) {
                        Image(systemName: "circle.lefthalf.filled")
                            .font(.system(size: 19))
                            .foregroundStyle(fluent.textSecondary)
                            .frame(width: 24)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Dark / Light Theme")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(fluent.textPrimary)
                            Text("Switch between Light and Dark Fluent appearance")
                                .font(.system(size: 12))
                                .foregroundStyle(fluent.textSecondary)
                        }

                        Spacer()

                        FluentToggleSwitch(
                            isOn: isDarkBinding,
                            label: isDarkBinding.wrappedValue ? "Dark" : "Light"
                        )
                    }
                }

                // Native macOS Menu Bar Camel Companion Card
                FluentCard(cornerRadius: 8, padding: EdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18)) {
                    HStack(spacing: 16) {
                        CamelSilhouetteShape()
                            .fill(fluent.textSecondary)
                            .frame(width: 22, height: 17)
                            .frame(width: 24)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Menu Bar Camel Status")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(fluent.textPrimary)
                            Text("Show an at-a-glance camel health indicator in the macOS menu bar")
                                .font(.system(size: 12))
                                .foregroundStyle(fluent.textSecondary)
                        }

                        Spacer()

                        FluentToggleSwitch(
                            isOn: $viewModel.showMenuBarIcon,
                            label: viewModel.showMenuBarIcon ? "On" : "Off"
                        )
                    }
                }
            }
        }
    }
}
