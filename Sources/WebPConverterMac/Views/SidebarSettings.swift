import SwiftUI

@MainActor
struct SidebarSettings: View {
    @ObservedObject var viewModel: ConversionViewModel
    let currentLanguage: AppLanguage

    @Binding var presetPendingDeletion: ConversionPreset?
    @Binding var presetNameInput: String
    @Binding var percentageInput: String
    @Binding var widthInput: String
    @Binding var heightInput: String
    @Binding var isQualityHelpPresented: Bool
    @Binding var isMetadataHelpPresented: Bool
    @Binding var isSuffixHelpPresented: Bool
    @Binding var isResizeHelpPresented: Bool

    let commitAllResizeInputs: () -> Void
    let commitPercentageInput: () -> Void
    let commitWidthInput: () -> Void
    let commitHeightInput: () -> Void

    @State private var isAddingPreset = false

    var body: some View {
        LiquidGlassCard(cornerRadius: 18, padding: 20) {
            VStack(alignment: .leading, spacing: 22) {
                presetSection
                qualitySection
                metadataSection
                suffixSection
                resizeSection

                Spacer(minLength: 12)

                outputSection
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    // MARK: Préréglage

    private var presetSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(L10n.text("settings.preset.label", language: currentLanguage))

                Picker("", selection: Binding<UUID?>(
                    get: { viewModel.selectedPresetID },
                    set: { viewModel.applyPreset(id: $0) }
                )) {
                    Text(L10n.text("settings.preset.current", language: currentLanguage)).tag(UUID?.none)
                    ForEach(viewModel.presets) { preset in
                        Text(viewModel.displayName(for: preset)).tag(Optional(preset.id))
                    }
                }
                .labelsHidden()
                .fixedSize()

                if let selectedPreset = viewModel.selectedPreset, viewModel.canDeleteSelectedPreset {
                    Button(role: .destructive) {
                        presetPendingDeletion = selectedPreset
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.plain)
                    .help(L10n.text("settings.preset.delete_help", language: currentLanguage))
                }

                Spacer(minLength: 0)

                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        isAddingPreset.toggle()
                    }
                } label: {
                    Image(systemName: isAddingPreset ? "xmark" : "plus")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help(L10n.text("settings.preset.new_name.placeholder", language: currentLanguage))
            }

            if isAddingPreset {
                HStack(spacing: 8) {
                    TextField(
                        L10n.text("settings.preset.new_name.placeholder", language: currentLanguage),
                        text: $presetNameInput
                    )
                    .textFieldStyle(.roundedBorder)

                    Button(L10n.text("button.save", language: currentLanguage)) {
                        commitAllResizeInputs()
                        viewModel.saveCurrentPreset(named: presetNameInput)
                        if viewModel.globalError == nil {
                            presetNameInput = ""
                            withAnimation(.easeInOut(duration: 0.15)) { isAddingPreset = false }
                        }
                    }
                    .disabled(presetNameInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    // MARK: Qualité

    private var qualitySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                labelWithInfo(
                    L10n.text("settings.quality.label", language: currentLanguage),
                    help: L10n.text("settings.quality.help", language: currentLanguage),
                    isPresented: $isQualityHelpPresented
                )
                Spacer()
                Text("\(Int(viewModel.settings.quality * 100))%")
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            Slider(
                value: Binding(
                    get: { viewModel.settings.quality },
                    set: { viewModel.updateQuality($0) }
                ),
                in: 0.1...1.0,
                step: 0.05
            )
            .tint(OrloColors.primary)
        }
    }

    // MARK: Métadonnées

    private var metadataSection: some View {
        HStack {
            labelWithInfo(
                L10n.text("settings.metadata.label", language: currentLanguage),
                help: L10n.text("settings.metadata.help", language: currentLanguage),
                isPresented: $isMetadataHelpPresented
            )
            Spacer()
            Toggle("", isOn: Binding(
                get: { viewModel.settings.removeMetadata },
                set: { viewModel.updateRemoveMetadata($0) }
            ))
            .labelsHidden()
            .toggleStyle(.checkbox)
        }
    }

    // MARK: Suffixe

    private var suffixSection: some View {
        HStack {
            labelWithInfo(
                L10n.text("settings.suffix.label", language: currentLanguage),
                help: L10n.text("settings.suffix.help", language: currentLanguage),
                isPresented: $isSuffixHelpPresented
            )
            Spacer()
            Picker("", selection: Binding(
                get: { viewModel.settings.suffixMode },
                set: { viewModel.updateSuffixMode($0) }
            )) {
                ForEach(SuffixMode.allCases) { mode in
                    Text(mode.localizedTitle).tag(mode)
                }
            }
            .labelsHidden()
            .fixedSize()
        }
    }

    // MARK: Redimensionnement

    private var resizeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                labelWithInfo(
                    L10n.text("settings.resize.label", language: currentLanguage),
                    help: L10n.text("settings.resize.help", language: currentLanguage),
                    isPresented: $isResizeHelpPresented
                )
                Spacer()
                Picker("", selection: Binding(
                    get: { viewModel.settings.resizeSettings.mode },
                    set: { viewModel.updateResizeMode($0) }
                )) {
                    ForEach(ResizeMode.allCases) { mode in
                        Text(mode.localizedTitle).tag(mode)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }

            resizeDetailField

            if viewModel.settings.resizeSettings.mode == .width ||
                viewModel.settings.resizeSettings.mode == .height {
                Toggle(L10n.text("settings.keep_aspect_ratio", language: currentLanguage), isOn: Binding(
                    get: { viewModel.settings.resizeSettings.keepAspectRatio },
                    set: { viewModel.updateKeepAspectRatio($0) }
                ))
                .toggleStyle(.checkbox)
            }
        }
    }

    @ViewBuilder
    private var resizeDetailField: some View {
        switch viewModel.settings.resizeSettings.mode {
        case .percentage:
            HStack(spacing: 8) {
                Text("%")
                AppKitCommitTextField(placeholder: "100", text: $percentageInput, onCommit: commitPercentageInput)
            }
        case .width:
            HStack(spacing: 8) {
                Text("px")
                AppKitCommitTextField(placeholder: "1920", text: $widthInput, onCommit: commitWidthInput)
            }
        case .height:
            HStack(spacing: 8) {
                Text("px")
                AppKitCommitTextField(placeholder: "1080", text: $heightInput, onCommit: commitHeightInput)
            }
        case .original:
            EmptyView()
        }
    }

    // MARK: Dossier de sortie

    private var outputSection: some View {
        Button {
            viewModel.selectOutputFolder()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "folder")
                Text(outputFolderLabel)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(OrloColors.controlBackground.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(L10n.text("button.choose", language: currentLanguage))
    }

    private var outputFolderLabel: String {
        viewModel.settings.outputFolder?.lastPathComponent
            ?? L10n.text("settings.output.none", language: currentLanguage)
    }

    // MARK: Helpers

    private func labelWithInfo(_ title: String, help: String, isPresented: Binding<Bool>) -> some View {
        HStack(spacing: 4) {
            Text(title)
            Button {
                isPresented.wrappedValue.toggle()
            } label: {
                Image(systemName: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .popover(isPresented: isPresented, arrowEdge: .bottom) {
                Text(help)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .padding(12)
                    .frame(maxWidth: 280, alignment: .leading)
            }
        }
    }
}
