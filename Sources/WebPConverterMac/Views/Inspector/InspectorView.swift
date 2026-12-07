import SwiftUI

/// Export settings in the trailing inspector, as a native grouped form.
@MainActor
struct InspectorView: View {
    @ObservedObject var viewModel: ConversionViewModel
    let currentLanguage: AppLanguage
    @Binding var presetPendingDeletion: ConversionPreset?

    @State private var isNamingPreset = false
    @State private var newPresetName = ""

    private var settings: ConversionSettings { viewModel.settings }
    private func t(_ key: String) -> String { L10n.text(key, language: currentLanguage) }

    var body: some View {
        Form {
            presetSection
            exportSection
            colorSection
            finishingSection
            namingSection
            outputSection
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(OrloBackground())
        .alert(t("preset.new.title"), isPresented: $isNamingPreset) {
            TextField(t("settings.preset.new_name.placeholder"), text: $newPresetName)
            Button(t("button.save")) {
                viewModel.saveCurrentPreset(named: newPresetName)
                newPresetName = ""
            }
            Button(t("alert.cancel"), role: .cancel) { newPresetName = "" }
        } message: {
            Text(t("preset.new.message"))
        }
    }

    // MARK: - Preset

    private var presetSection: some View {
        Section {
            Picker(t("settings.preset.label"), selection: Binding(
                get: { viewModel.selectedPresetID },
                set: { viewModel.applyPreset(id: $0) }
            )) {
                Text(t("settings.preset.current")).tag(UUID?.none)
                Divider()
                ForEach(viewModel.presets) { preset in
                    Text(viewModel.displayName(for: preset)).tag(Optional(preset.id))
                }
            }

            HStack {
                Button(t("preset.save")) { isNamingPreset = true }
                Spacer()
                if let selected = viewModel.selectedPreset, viewModel.canDeleteSelectedPreset {
                    Button(t("preset.delete"), role: .destructive) { presetPendingDeletion = selected }
                }
            }
            .controlSize(.small)
        }
    }

    // MARK: - Export

    private var exportSection: some View {
        Section(t("sidebar.section.export")) {
            LabeledContent(t("settings.quality.label")) {
                HStack(spacing: 10) {
                    Slider(value: binding(\.quality) { viewModel.updateQuality($0) }, in: 0.1...1, step: 0.05)
                        .labelsHidden()
                    Text("\(Int((settings.quality * 100).rounded())) %")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 42, alignment: .trailing)
                }
            }
            .help(t("settings.quality.help"))

            Picker(t("settings.resize.label"), selection: binding(\.resizeSettings.mode) { viewModel.updateResizeMode($0) }) {
                ForEach(ResizeMode.allCases) { Text($0.localizedTitle).tag($0) }
            }
            .help(t("settings.resize.help"))

            switch settings.resizeSettings.mode {
            case .original:
                EmptyView()
            case .longEdge:
                numberField(t("inspector.resize.long_edge"), binding(\.resizeSettings.longEdge) { viewModel.updateLongEdge($0) }, unit: "px")
            case .percentage:
                numberField(t("inspector.resize.scale"), binding(\.resizeSettings.percentage) { viewModel.updatePercentage($0) }, unit: "%")
            case .width:
                numberField(t("resize.width"), binding(\.resizeSettings.width) { viewModel.updateWidth($0) }, unit: "px")
                Toggle(t("settings.keep_aspect_ratio"), isOn: binding(\.resizeSettings.keepAspectRatio) { viewModel.updateKeepAspectRatio($0) })
            case .height:
                numberField(t("resize.height"), binding(\.resizeSettings.height) { viewModel.updateHeight($0) }, unit: "px")
                Toggle(t("settings.keep_aspect_ratio"), isOn: binding(\.resizeSettings.keepAspectRatio) { viewModel.updateKeepAspectRatio($0) })
            }
        }
    }

    // MARK: - Colour & metadata

    private var colorSection: some View {
        Section {
            Picker(t("settings.color.label"), selection: binding(\.colorProfile) { viewModel.updateColorProfile($0) }) {
                ForEach(ColorProfile.allCases) { Text($0.localizedTitle).tag($0) }
            }
            .help(t("settings.color.help"))

            Picker(t("settings.metadata.label"), selection: binding(\.metadataPolicy) { viewModel.updateMetadataPolicy($0) }) {
                ForEach(MetadataPolicy.allCases) { Text($0.localizedTitle).tag($0) }
            }
        } header: {
            Text(t("sidebar.section.color_metadata"))
        } footer: {
            Text(t("metadata.hint.\(settings.metadataPolicy.rawValue)"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Finishing

    private var watermark: WatermarkSettings { settings.watermark }

    private func watermarkBinding<Value>(_ keyPath: WritableKeyPath<WatermarkSettings, Value>) -> Binding<Value> {
        Binding(
            get: { viewModel.settings.watermark[keyPath: keyPath] },
            set: { newValue in
                var updated = viewModel.settings.watermark
                updated[keyPath: keyPath] = newValue
                viewModel.updateWatermark(updated)
            }
        )
    }

    private var finishingSection: some View {
        Section(t("sidebar.section.finishing")) {
            Picker(t("settings.sharpening.label"), selection: binding(\.sharpening) { viewModel.updateSharpening($0) }) {
                ForEach(SharpeningLevel.allCases) { Text($0.localizedTitle).tag($0) }
            }
            .help(t("settings.sharpening.help"))

            Toggle(t("settings.watermark.label"), isOn: watermarkBinding(\.isEnabled))
                .help(t("settings.watermark.help"))

            if watermark.isEnabled {
                Picker(t("watermark.kind"), selection: watermarkBinding(\.kind)) {
                    Text(t("watermark.text")).tag(WatermarkSettings.Kind.text)
                    Text(t("watermark.logo")).tag(WatermarkSettings.Kind.logo)
                }
                .pickerStyle(.segmented)

                switch watermark.kind {
                case .text:
                    TextField(t("watermark.text"), text: watermarkBinding(\.text),
                              prompt: Text(t("watermark.text.placeholder")))
                case .logo:
                    LabeledContent(t("watermark.logo")) {
                        Button(watermark.logoName ?? t("watermark.logo.choose")) { viewModel.chooseWatermarkLogo() }
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }

                LabeledContent(t("watermark.position")) { positionGrid }
                percentRow(t("watermark.opacity"), watermarkBinding(\.opacity), range: 0.1...1)
                percentRow(t("watermark.size"), watermarkBinding(\.relativeSize), range: 0.05...0.5)
            }
        }
    }

    /// 3×3 grid mirroring where the watermark lands on the photo.
    private var positionGrid: some View {
        let positions = WatermarkSettings.Position.allCases
        return Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            ForEach(0..<3, id: \.self) { row in
                GridRow {
                    ForEach(0..<3, id: \.self) { column in
                        let position = positions[row * 3 + column]
                        let isSelected = watermark.position == position
                        let name = t("watermark.position.\(position.rawValue)")
                        Button {
                            watermarkBinding(\.position).wrappedValue = position
                        } label: {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(isSelected ? OrloColors.tint : Color.secondary.opacity(0.22))
                                .frame(width: 18, height: 13)
                        }
                        .buttonStyle(.plain)
                        .help(name)
                        .accessibilityLabel(name)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
        }
    }

    // MARK: - Naming

    private var namingSection: some View {
        Section {
            Picker(t("settings.suffix.label"), selection: binding(\.suffixMode) { viewModel.updateSuffixMode($0) }) {
                ForEach(SuffixMode.allCases) { Text($0.localizedTitle).tag($0) }
            }
            .help(t("settings.suffix.help"))

            if settings.suffixMode == .custom {
                TextField(t("naming.pattern"), text: binding(\.namingPattern) { viewModel.updateNamingPattern($0) },
                          prompt: Text(ConversionSettings.defaultNamingPattern))
                    .font(.system(.body, design: .monospaced))
                tokenChips
            }
        } header: {
            Text(t("sidebar.section.naming"))
        } footer: {
            HStack(spacing: 4) {
                Text(t("settings.naming.example"))
                Text(verbatim: viewModel.namingExample)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    /// Clickable tokens appended to the custom pattern.
    private var tokenChips: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 82), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(OutputNamer.tokens, id: \.hint) { token in
                Button(token.hint) {
                    viewModel.updateNamingPattern(viewModel.settings.namingPattern + token.hint)
                }
                .font(.system(size: 11, design: .monospaced))
                .controlSize(.small)
            }
        }
    }

    // MARK: - Output folder

    private var outputSection: some View {
        Section(t("inspector.output")) {
            LabeledContent {
                HStack(spacing: 6) {
                    if settings.outputFolder != nil {
                        Button {
                            viewModel.openOutputFolder()
                        } label: {
                            Image(systemName: "arrow.up.forward.app")
                        }
                        .buttonStyle(.borderless)
                        .help(t("inspector.output.open"))
                    }
                    Button(t("button.choose")) { viewModel.selectOutputFolder() }
                }
            } label: {
                Label(settings.outputFolder?.lastPathComponent ?? t("settings.output.none"), systemImage: "folder")
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }

    // MARK: - Helpers

    /// Two-way binding to a setting, written back through the view model's
    /// update method (which clamps values and refreshes the matching preset).
    private func binding<Value>(
        _ keyPath: KeyPath<ConversionSettings, Value>,
        _ update: @escaping @MainActor @Sendable (Value) -> Void
    ) -> Binding<Value> {
        Binding(get: { viewModel.settings[keyPath: keyPath] }, set: update)
    }

    private func numberField(_ title: String, _ value: Binding<Double>, unit: String) -> some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                TextField(title, value: value, format: .number.grouping(.never))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 72)
                Text(unit).foregroundStyle(.secondary)
            }
        }
    }

    private func percentRow(_ title: String, _ value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        LabeledContent(title) {
            HStack(spacing: 10) {
                Slider(value: value, in: range, step: 0.05).labelsHidden()
                Text("\(Int((value.wrappedValue * 100).rounded())) %")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 42, alignment: .trailing)
            }
        }
    }
}
