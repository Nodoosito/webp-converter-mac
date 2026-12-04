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
    @Binding var longEdgeInput: String
    @Binding var isQualityHelpPresented: Bool
    @Binding var isMetadataHelpPresented: Bool
    @Binding var isSuffixHelpPresented: Bool
    @Binding var isResizeHelpPresented: Bool

    let commitAllResizeInputs: () -> Void
    let commitPercentageInput: () -> Void
    let commitWidthInput: () -> Void
    let commitHeightInput: () -> Void
    let commitLongEdgeInput: () -> Void

    @State private var isAddingPreset = false
    @State private var isColorHelpPresented = false
    @State private var isSharpeningHelpPresented = false
    @State private var isWatermarkHelpPresented = false

    var body: some View {
        LiquidGlassCard(cornerRadius: 18, padding: 0) {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        presetField

                        section(L10n.text("sidebar.section.export", language: currentLanguage)) {
                            qualityField
                            resizeField
                        }

                        section(L10n.text("sidebar.section.color_metadata", language: currentLanguage)) {
                            colorField
                            metadataField
                        }

                        section(L10n.text("sidebar.section.finishing", language: currentLanguage)) {
                            sharpeningField
                            watermarkField
                        }

                        section(L10n.text("sidebar.section.naming", language: currentLanguage)) {
                            suffixField
                        }
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .scrollIndicators(.automatic)

                Rectangle().fill(OrloColors.line).frame(height: 1)

                outputButton
                    .padding(14)
            }
        }
    }

    /// A titled group of settings, separated from the previous group by a hairline.
    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Rectangle().fill(OrloColors.line).frame(height: 1)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(OrloColors.text)
            content()
        }
    }

    // MARK: Préréglage

    private var presetOptions: [(value: UUID?, title: String)] {
        [(nil, L10n.text("settings.preset.current", language: currentLanguage))]
            + viewModel.presets.map { (Optional($0.id), viewModel.displayName(for: $0)) }
    }

    private var presetField: some View {
        VStack(alignment: .leading, spacing: 9) {
            fieldLabel(L10n.text("settings.preset.label", language: currentLanguage))

            HStack(spacing: 8) {
                OrloDropdown(selection: viewModel.selectedPresetID, options: presetOptions) {
                    viewModel.applyPreset(id: $0)
                }

                if let selected = viewModel.selectedPreset, viewModel.canDeleteSelectedPreset {
                    squareButton(system: "trash", tint: OrloColors.bad) {
                        presetPendingDeletion = selected
                    }
                    .help(L10n.text("settings.preset.delete_help", language: currentLanguage))
                }

                squareButton(system: isAddingPreset ? "xmark" : "plus", tint: OrloColors.accent) {
                    withAnimation(.easeInOut(duration: 0.15)) { isAddingPreset.toggle() }
                }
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
                    .buttonStyle(.borderless)
                    .foregroundStyle(OrloColors.accent)
                    .disabled(presetNameInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    // MARK: Qualité

    private var qualityField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                fieldLabel(
                    L10n.text("settings.quality.label", language: currentLanguage),
                    help: L10n.text("settings.quality.help", language: currentLanguage),
                    isPresented: $isQualityHelpPresented
                )
                Spacer()
                Text("\(Int(viewModel.settings.quality * 100))%")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(OrloColors.accent)
                    .monospacedDigit()
            }

            OrloSlider(
                value: Binding(
                    get: { viewModel.settings.quality },
                    set: { viewModel.updateQuality($0) }
                ),
                range: 0.1...1.0,
                step: 0.05
            )
        }
    }

    // MARK: Profil couleur

    private var colorField: some View {
        VStack(alignment: .leading, spacing: 9) {
            fieldLabel(
                L10n.text("settings.color.label", language: currentLanguage),
                help: L10n.text("settings.color.help", language: currentLanguage),
                isPresented: $isColorHelpPresented
            )
            OrloDropdown(
                selection: viewModel.settings.colorProfile,
                options: ColorProfile.allCases.map { ($0, $0.localizedTitle) }
            ) {
                viewModel.updateColorProfile($0)
            }
        }
    }

    // MARK: Accentuation

    private var sharpeningField: some View {
        VStack(alignment: .leading, spacing: 9) {
            fieldLabel(
                L10n.text("settings.sharpening.label", language: currentLanguage),
                help: L10n.text("settings.sharpening.help", language: currentLanguage),
                isPresented: $isSharpeningHelpPresented
            )
            OrloDropdown(
                selection: viewModel.settings.sharpening,
                options: SharpeningLevel.allCases.map { ($0, $0.localizedTitle) }
            ) {
                viewModel.updateSharpening($0)
            }
        }
    }

    // MARK: Filigrane

    private var watermark: WatermarkSettings { viewModel.settings.watermark }

    /// Binding to one property of the watermark, saved on every change.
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

    private var watermarkField: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                fieldLabel(
                    L10n.text("settings.watermark.label", language: currentLanguage),
                    help: L10n.text("settings.watermark.help", language: currentLanguage),
                    isPresented: $isWatermarkHelpPresented
                )
                Spacer()
                Toggle("", isOn: watermarkBinding(\.isEnabled))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(OrloColors.accentDeep)
            }

            if watermark.isEnabled {
                Picker("", selection: watermarkBinding(\.kind)) {
                    Text(L10n.text("watermark.text", language: currentLanguage)).tag(WatermarkSettings.Kind.text)
                    Text(L10n.text("watermark.logo", language: currentLanguage)).tag(WatermarkSettings.Kind.logo)
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                switch watermark.kind {
                case .text:
                    TextField(
                        L10n.text("watermark.text.placeholder", language: currentLanguage),
                        text: watermarkBinding(\.text)
                    )
                    .textFieldStyle(.roundedBorder)
                case .logo:
                    logoButton
                }

                HStack(alignment: .top, spacing: 14) {
                    positionGrid
                    VStack(alignment: .leading, spacing: 10) {
                        percentSlider(L10n.text("watermark.opacity", language: currentLanguage),
                                      value: watermarkBinding(\.opacity), range: 0.1...1)
                        percentSlider(L10n.text("watermark.size", language: currentLanguage),
                                      value: watermarkBinding(\.relativeSize), range: 0.05...0.5)
                    }
                }
            }
        }
    }

    private var logoButton: some View {
        Button {
            viewModel.chooseWatermarkLogo()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "photo.badge.plus")
                    .foregroundStyle(OrloColors.accent)
                Text(watermark.logoName ?? L10n.text("watermark.logo.choose", language: currentLanguage))
                    .foregroundStyle(watermark.logoName == nil ? OrloColors.text2 : OrloColors.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .font(.system(size: 12))
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(OrloColors.surface2, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(OrloColors.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    /// 3×3 grid mirroring where the watermark lands on the photo.
    private var positionGrid: some View {
        let positions = WatermarkSettings.Position.allCases
        return VStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { column in
                        let position = positions[row * 3 + column]
                        let isSelected = watermark.position == position
                        Button {
                            watermarkBinding(\.position).wrappedValue = position
                        } label: {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(isSelected ? OrloColors.accent : OrloColors.surface3)
                                .frame(width: 16, height: 12)
                                .orloGlow(6, opacity: isSelected ? 0.5 : 0)
                        }
                        .buttonStyle(.plain)
                        .help(L10n.text("watermark.position.\(position.rawValue)", language: currentLanguage))
                        .accessibilityLabel(L10n.text("watermark.position.\(position.rawValue)", language: currentLanguage))
                    }
                }
            }
        }
        .padding(6)
        .background(OrloColors.surface2, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(OrloColors.line, lineWidth: 1))
    }

    private func percentSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int((value.wrappedValue * 100).rounded())) %")
                    .monospacedDigit()
                    .foregroundStyle(OrloColors.accent)
            }
            .font(.system(size: 11))
            .foregroundStyle(OrloColors.text2)
            OrloSlider(value: value, range: range, step: 0.05)
        }
    }

    // MARK: Métadonnées

    private var metadataField: some View {
        VStack(alignment: .leading, spacing: 9) {
            fieldLabel(
                L10n.text("settings.metadata.label", language: currentLanguage),
                help: L10n.text("settings.metadata.help", language: currentLanguage),
                isPresented: $isMetadataHelpPresented
            )
            OrloDropdown(
                selection: viewModel.settings.metadataPolicy,
                options: MetadataPolicy.allCases.map { ($0, $0.localizedTitle) }
            ) {
                viewModel.updateMetadataPolicy($0)
            }
        }
    }

    // MARK: Suffixe

    private var suffixField: some View {
        VStack(alignment: .leading, spacing: 9) {
            fieldLabel(
                L10n.text("settings.suffix.label", language: currentLanguage),
                help: L10n.text("settings.suffix.help", language: currentLanguage),
                isPresented: $isSuffixHelpPresented
            )
            OrloDropdown(
                selection: viewModel.settings.suffixMode,
                options: SuffixMode.allCases.map { ($0, $0.localizedTitle) }
            ) {
                viewModel.updateSuffixMode($0)
            }

            if viewModel.settings.suffixMode == .custom {
                TextField(
                    ConversionSettings.defaultNamingPattern,
                    text: Binding(
                        get: { viewModel.settings.namingPattern },
                        set: { viewModel.updateNamingPattern($0) }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: .monospaced))

                tokenChips
            }

            HStack(spacing: 4) {
                Text(L10n.text("settings.naming.example", language: currentLanguage))
                    .foregroundStyle(OrloColors.text3)
                Text(verbatim: viewModel.namingExample)
                    .foregroundStyle(OrloColors.text2)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .font(.system(size: 11))
        }
    }

    /// Clickable tokens appended to the custom pattern.
    private var tokenChips: some View {
        let columns = [GridItem(.adaptive(minimum: 74), spacing: 6)]
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
            ForEach(OutputNamer.tokens, id: \.hint) { token in
                Button {
                    viewModel.updateNamingPattern(viewModel.settings.namingPattern + token.hint)
                } label: {
                    Text(verbatim: token.hint)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(OrloColors.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .frame(maxWidth: .infinity)
                        .background(OrloColors.surface2, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(OrloColors.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Redimensionnement

    private var resizeField: some View {
        VStack(alignment: .leading, spacing: 9) {
            fieldLabel(
                L10n.text("settings.resize.label", language: currentLanguage),
                help: L10n.text("settings.resize.help", language: currentLanguage),
                isPresented: $isResizeHelpPresented
            )
            OrloDropdown(
                selection: viewModel.settings.resizeSettings.mode,
                options: ResizeMode.allCases.map { ($0, $0.localizedTitle) }
            ) {
                viewModel.updateResizeMode($0)
            }

            resizeDetailField

            if viewModel.settings.resizeSettings.mode == .width ||
                viewModel.settings.resizeSettings.mode == .height {
                Toggle(L10n.text("settings.keep_aspect_ratio", language: currentLanguage), isOn: Binding(
                    get: { viewModel.settings.resizeSettings.keepAspectRatio },
                    set: { viewModel.updateKeepAspectRatio($0) }
                ))
                .toggleStyle(.checkbox)
                .tint(OrloColors.accentDeep)
                .font(.system(size: 12))
                .foregroundStyle(OrloColors.text2)
            }
        }
    }

    @ViewBuilder
    private var resizeDetailField: some View {
        switch viewModel.settings.resizeSettings.mode {
        case .longEdge:
            unitField(unit: "px", placeholder: "2048", text: $longEdgeInput, commit: commitLongEdgeInput)
        case .percentage:
            unitField(unit: "%", placeholder: "100", text: $percentageInput, commit: commitPercentageInput)
        case .width:
            unitField(unit: "px", placeholder: "1920", text: $widthInput, commit: commitWidthInput)
        case .height:
            unitField(unit: "px", placeholder: "1080", text: $heightInput, commit: commitHeightInput)
        case .original:
            EmptyView()
        }
    }

    private func unitField(unit: String, placeholder: String, text: Binding<String>, commit: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Text(unit)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(OrloColors.text3)
            AppKitCommitTextField(placeholder: placeholder, text: text, onCommit: commit)
        }
    }

    // MARK: Dossier de sortie

    private var outputButton: some View {
        Button {
            viewModel.selectOutputFolder()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "folder")
                    .font(.system(size: 15))
                    .foregroundStyle(OrloColors.accent)
                Text(outputFolderLabel)
                    .font(.system(size: 13))
                    .foregroundStyle(OrloColors.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(OrloColors.surface2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(OrloColors.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help(L10n.text("button.choose", language: currentLanguage))
    }

    private var outputFolderLabel: String {
        viewModel.settings.outputFolder?.lastPathComponent
            ?? L10n.text("settings.output.none", language: currentLanguage)
    }

    // MARK: Helpers

    private func fieldLabel(_ title: String, help: String? = nil, isPresented: Binding<Bool>? = nil) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .textCase(.uppercase)
                .kerning(0.5)
                .foregroundStyle(OrloColors.text3)
                .fixedSize(horizontal: false, vertical: true)

            if let help, let isPresented {
                Button {
                    isPresented.wrappedValue.toggle()
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 11))
                        .foregroundStyle(OrloColors.text3)
                }
                .buttonStyle(.plain)
                .popover(isPresented: isPresented, arrowEdge: .bottom) {
                    Text(help)
                        .font(.callout)
                        .padding(12)
                        .frame(maxWidth: 280, alignment: .leading)
                }
            }
        }
    }

    private func squareButton(system: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(OrloColors.surface2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(OrloColors.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
