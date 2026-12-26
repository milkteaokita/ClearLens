import ClearLensCore
import SwiftUI

/// Native macOS Settings window (`⌘,`) allowing instant in-app language switching
/// and direct navigation to macOS per-app Language & Region settings.
struct SettingsView: View {
    @Bindable var viewModel: ScannerViewModel

    var body: some View {
        Form {
            Section(viewModel.t("settings.section.language")) {
                Picker(viewModel.t("settings.language.picker_label"), selection: $viewModel.selectedLanguage) {
                    Text(viewModel.labelForLanguageOption(.system))
                        .tag(AppLanguage.system)
                    Divider()
                    ForEach(AppLanguage.concreteLanguages) { language in
                        Text(language.nativeDisplayName)
                            .tag(language)
                    }
                }
                .pickerStyle(.menu)

                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(viewModel.f("settings.language.current_effective", viewModel.effectiveLanguage.nativeDisplayName))
                        .font(.caption.weight(.medium))
                }

                Text(viewModel.t("settings.language.in_app_help"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section(viewModel.t("settings.language.macos_title")) {
                Text(viewModel.t("settings.language.macos_desc"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    viewModel.openSystemLanguageSettings()
                } label: {
                    Label(viewModel.t("settings.language.open_macos_button"), systemImage: "gear")
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 290)
        .navigationTitle(viewModel.t("settings.title"))
    }
}
