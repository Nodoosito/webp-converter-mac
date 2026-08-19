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
                        isQualityHelpPresented: $isQualityHelpPresented,
                        isMetadataHelpPresented: $isMetadataHelpPresented,
                        isSuffixHelpPresented: $isSuffixHelpPresented,
                        isResizeHelpPresented: $isResizeHelpPresented,
                        commitAllResizeInputs: commitAllResizeInputs,
                        commitPercentageInput: commitPercentageInput,
                        commitWidthInput: commitWidthInput,
                        commitHeightInput: commitHeightInput
                    )
                    .frame(width: sidebarWidth)
                    .clipShape(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )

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
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OrloColors.backgroundGradient)

        .onAppear {
            syncInputsFromSettings()
            ensureLanguageFallback()
        }
        .onChange(of: viewModel.settings.resizeSettings.percentage) { _ in
            syncInputsFromSettings()
        }
        .onChange(of: viewModel.settings.resizeSettings.width) { _ in
            syncInputsFromSettings()
        }
        .onChange(of: viewModel.settings.resizeSettings.height) { _ in
            syncInputsFromSettings()
        }
        .onChange(of: viewModel.settings.resizeSettings.mode) { _ in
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
            VStack(alignment: .leading, spacing: 16) {
                Text(L10n.text("settings.title", language: currentLanguage))
                    .font(.headline)

                Picker(L10n.text("settings.language.label", language: currentLanguage), selection: $selectedLanguage) {
                    Text(L10n.text("settings.language.french", language: currentLanguage)).tag(AppLanguage.fr.rawValue)
                    Text(L10n.text("settings.language.english", language: currentLanguage)).tag(AppLanguage.en.rawValue)
                }

                HStack {
                    Button(L10n.text("button.close", language: currentLanguage)) {
                        showSettings = false
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(20)
            .frame(minWidth: 320)
        }
    }

    private var footer: some View {
        LiquidGlassCard(padding: 14) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(progressText)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if viewModel.totalGainInMegabytes > 0 {
                            Text(L10n.format("footer.total_gain", language: currentLanguage, viewModel.formattedTotalGain))
                                .font(.callout.weight(.medium))
                                .foregroundStyle(.green)
                        }
                    }

                    ProgressView(value: viewModel.progress)
                        .tint(OrloColors.primary)
                }
                .frame(maxWidth: .infinity)

                HStack(spacing: 10) {
                    Button(L10n.text("button.cancel", language: currentLanguage)) {
                        viewModel.stopConversion()
                    }
                    .disabled(!viewModel.isConverting)

                    Button(L10n.text("button.convert_all", language: currentLanguage)) {
                        commitAllResizeInputs()
                        viewModel.convertAll()
                    }
                    .buttonStyle(.borderedProminent)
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
    }

}
