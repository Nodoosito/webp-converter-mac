import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct ContentView: View {
    @ObservedObject var viewModel: ConversionViewModel
    @AppStorage(AppLanguage.storageKey) private var selectedLanguage = AppLanguage.fallback.rawValue
    @AppStorage("appTheme") private var appTheme: Int = 0

    @State private var presetPendingDeletion: ConversionPreset?
    @State private var presetNameInput = ""
    @State private var percentageInput = "100"
    @State private var widthInput = "1920"
    @State private var heightInput = "1080"
    @State private var longEdgeInput = "2048"
    @State private var isQualityHelpPresented = false
    @State private var isMetadataHelpPresented = false
    @State private var isSuffixHelpPresented = false
    @State private var isResizeHelpPresented = false
    @State private var showSettings = false
    private let sectionSpacing: CGFloat = 16

    private var currentLanguage: AppLanguage {
        AppLanguage(rawValue: selectedLanguage) ?? .fallback
    }

    var body: some View {
        VStack(spacing: sectionSpacing) {

            HeaderView(
                currentLanguage: currentLanguage,
                onAddFiles: {
                    viewModel.addFilesFromPanel()
                },
                onSettings: {
                    showSettings = true
                },
                appTheme: $appTheme
            )

            GeometryReader { proxy in
                let sidebarWidth = max(260, min(300, proxy.size.width * 0.24))

                HStack(alignment: .top, spacing: sectionSpacing) {
                    SidebarSettings(
                        viewModel: viewModel,
                        currentLanguage: currentLanguage,
                        presetPendingDeletion: $presetPendingDeletion,
                        presetNameInput: $presetNameInput,
                        percentageInput: $percentageInput,
                        widthInput: $widthInput,
                        heightInput: $heightInput,
                        longEdgeInput: $longEdgeInput,
                        isQualityHelpPresented: $isQualityHelpPresented,
                        isMetadataHelpPresented: $isMetadataHelpPresented,
                        isSuffixHelpPresented: $isSuffixHelpPresented,
                        isResizeHelpPresented: $isResizeHelpPresented,
                        commitAllResizeInputs: commitAllResizeInputs,
                        commitPercentageInput: commitPercentageInput,
                        commitWidthInput: commitWidthInput,
                        commitHeightInput: commitHeightInput,
                        commitLongEdgeInput: commitLongEdgeInput
                    )
                    .frame(width: sidebarWidth)

                    VStack(spacing: sectionSpacing) {
                        FileQueueView(viewModel: viewModel, currentLanguage: currentLanguage)
                        PreviewComparatorView(viewModel: viewModel, currentLanguage: currentLanguage)
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            footer
                .frame(maxWidth: .infinity)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OrloBackground())

        .onAppear {
            syncInputsFromSettings()
            ensureLanguageFallback()
        }
        .onChange(of: viewModel.settings.resizeSettings.percentage) {
            syncInputsFromSettings()
        }
        .onChange(of: viewModel.settings.resizeSettings.width) {
            syncInputsFromSettings()
        }
        .onChange(of: viewModel.settings.resizeSettings.height) {
            syncInputsFromSettings()
        }
        .onChange(of: viewModel.settings.resizeSettings.longEdge) {
            syncInputsFromSettings()
        }
        .onChange(of: viewModel.settings.resizeSettings.mode) {
            syncInputsFromSettings()
        }
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: nil) { providers in
            viewModel.handleDrop(providers: providers)
            return true
        }
        .alert(
            L10n.text("alert.preset.delete.title", language: currentLanguage),
            isPresented: Binding(
                get: { presetPendingDeletion != nil },
                set: { if !$0 { presetPendingDeletion = nil } }
            )
        ) {
            Button(L10n.text("alert.cancel", language: currentLanguage), role: .cancel) {
                presetPendingDeletion = nil
            }
            Button(L10n.text("alert.delete", language: currentLanguage), role: .destructive) {
                guard let presetPendingDeletion else { return }
                viewModel.deletePreset(id: presetPendingDeletion.id)
                self.presetPendingDeletion = nil
            }
        } message: {
            if let presetPendingDeletion {
                Text(
                    L10n.format(
                        "alert.preset.delete.message",
                        language: currentLanguage,
                        presetPendingDeletion.localizedDisplayName
                    )
                )
            }
        }
        .alert(
            L10n.text("alert.conversion.complete.title", language: currentLanguage),
            isPresented: $viewModel.showCompletionAlert
        ) {
            Button(L10n.text("alert.ok", language: currentLanguage), role: .cancel) {}
        } message: {
            Text(
                L10n.format(
                    "alert.conversion.complete.message",
                    language: currentLanguage,
                    viewModel.formattedTotalGain
                )
            )
        }
        .sheet(isPresented: $showSettings) {
            settingsSheet
        }
    }

    private var settingsSheet: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text(L10n.text("settings.title", language: currentLanguage))
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(OrloColors.text)

            VStack(alignment: .leading, spacing: 9) {
                settingsSectionLabel(L10n.text("settings.language.title", language: currentLanguage))
                Picker("", selection: $selectedLanguage) {
                    Text(L10n.text("settings.language.french", language: currentLanguage)).tag(AppLanguage.fr.rawValue)
                    Text(L10n.text("settings.language.english", language: currentLanguage)).tag(AppLanguage.en.rawValue)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            Divider().overlay(OrloColors.line)

            VStack(alignment: .leading, spacing: 12) {
                settingsSectionLabel(L10n.text("settings.about", language: currentLanguage))

                HStack {
                    Text(L10n.text("settings.version", language: currentLanguage))
                        .foregroundStyle(OrloColors.text2)
                    Spacer()
                    Text(verbatim: "\(AppInfo.version) (\(AppInfo.build))")
                        .foregroundStyle(OrloColors.text)
                        .monospacedDigit()
                }
                .font(.system(size: 13))

                Button {
                    NSWorkspace.shared.open(AppInfo.privacyPolicyURL)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "lock.shield")
                        Text(L10n.text("settings.privacy_policy", language: currentLanguage))
                    }
                    .font(.system(size: 13))
                    .foregroundStyle(OrloColors.accent)
                }
                .buttonStyle(.plain)

                Text(L10n.text("settings.copyright", language: currentLanguage))
                    .font(.system(size: 11))
                    .foregroundStyle(OrloColors.text3)

                DisclosureGroup(L10n.text("settings.licenses", language: currentLanguage)) {
                    ScrollView {
                        Text(verbatim: Acknowledgements.libwebp)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(OrloColors.text2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(height: 150)
                }
                .font(.system(size: 13))
                .foregroundStyle(OrloColors.text2)
                .tint(OrloColors.accent)
            }

            HStack {
                Spacer()
                Button(L10n.text("button.close", language: currentLanguage)) {
                    showSettings = false
                }
                .buttonStyle(OrloGhostButtonStyle())
            }
        }
        .padding(24)
        .frame(width: 380)
        .background(OrloColors.surface)
    }

    private func settingsSectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .textCase(.uppercase)
            .kerning(0.5)
            .foregroundStyle(OrloColors.text3)
    }

    private var footer: some View {
        LiquidGlassCard(padding: 14) {
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(progressText)
                            .font(.system(size: 12))
                            .monospacedDigit()
                            .foregroundStyle(OrloColors.text2)
                        Spacer()
                        if viewModel.totalGainInMegabytes > 0 {
                            Label(
                                L10n.format("footer.total_gain", language: currentLanguage, viewModel.formattedTotalGain),
                                systemImage: "arrow.down.circle.fill"
                            )
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(OrloColors.good)
                        }
                    }

                    OrloProgressBar(value: viewModel.progress)
                }
                .frame(maxWidth: .infinity)

                HStack(spacing: 10) {
                    Button(L10n.text("button.cancel", language: currentLanguage)) {
                        viewModel.stopConversion()
                    }
                    .buttonStyle(OrloGhostButtonStyle())
                    .disabled(!viewModel.isConverting)

                    Button(L10n.text("button.convert_all", language: currentLanguage)) {
                        commitAllResizeInputs()
                        viewModel.convertAll()
                    }
                    .buttonStyle(OrloPrimaryButtonStyle())
                    .disabled(viewModel.items.isEmpty || viewModel.isConverting)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var progressText: String {
        L10n.format(
            "progress.detail",
            language: currentLanguage,
            Int(viewModel.progress * 100),
            viewModel.processedCount,
            viewModel.totalCount
        )
    }

    private func ensureLanguageFallback() {
        if AppLanguage(rawValue: selectedLanguage) == nil {
            selectedLanguage = AppLanguage.fallback.rawValue
        }
    }

    private func digitsOnly(_ text: String) -> String {
        text.filter { $0.isNumber }
    }

    private func commitAllResizeInputs() {
        commitPercentageInput()
        commitWidthInput()
        commitHeightInput()
        commitLongEdgeInput()
    }

    private func commitLongEdgeInput() {
        let sanitized = digitsOnly(longEdgeInput)
        let source = sanitized.isEmpty ? "2048" : sanitized
        let value = Double(source) ?? viewModel.settings.resizeSettings.longEdge
        viewModel.updateLongEdge(value)
        longEdgeInput = String(Int(viewModel.settings.resizeSettings.longEdge.rounded()))
    }

    private func commitPercentageInput() {
        let sanitized = digitsOnly(percentageInput)
        let source = sanitized.isEmpty ? "100" : sanitized
        let value = Double(source) ?? viewModel.settings.resizeSettings.percentage
        viewModel.updatePercentage(value)
        percentageInput = String(Int(viewModel.settings.resizeSettings.percentage.rounded()))
    }

    private func commitWidthInput() {
        let sanitized = digitsOnly(widthInput)
        let source = sanitized.isEmpty ? "1" : sanitized
        let value = Double(source) ?? viewModel.settings.resizeSettings.width
        viewModel.updateWidth(value)
        widthInput = String(Int(viewModel.settings.resizeSettings.width.rounded()))
    }

    private func commitHeightInput() {
        let sanitized = digitsOnly(heightInput)
        let source = sanitized.isEmpty ? "1" : sanitized
        let value = Double(source) ?? viewModel.settings.resizeSettings.height
        viewModel.updateHeight(value)
        heightInput = String(Int(viewModel.settings.resizeSettings.height.rounded()))
    }

    private func syncInputsFromSettings() {
        percentageInput = String(Int(viewModel.settings.resizeSettings.percentage.rounded()))
        widthInput = String(Int(viewModel.settings.resizeSettings.width.rounded()))
        heightInput = String(Int(viewModel.settings.resizeSettings.height.rounded()))
        longEdgeInput = String(Int(viewModel.settings.resizeSettings.longEdge.rounded()))
    }

}
