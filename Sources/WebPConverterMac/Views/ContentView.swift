import SwiftUI
import UniformTypeIdentifiers

/// Main window: the queue table above the before/after comparator, export
/// settings in the trailing inspector, actions and status in the toolbar.
@MainActor
struct ContentView: View {
    @ObservedObject var viewModel: ConversionViewModel
    @AppStorage(AppLanguage.storageKey) private var selectedLanguage = AppLanguage.fallback.rawValue

    @State private var isInspectorPresented = true
    @State private var isDropTargeted = false
    @State private var presetPendingDeletion: ConversionPreset?

    private var currentLanguage: AppLanguage {
        AppLanguage(rawValue: selectedLanguage) ?? .fallback
    }

    private func t(_ key: String) -> String { L10n.text(key, language: currentLanguage) }

    var body: some View {
        mainArea
        .background(OrloBackground())
        .inspector(isPresented: $isInspectorPresented) {
            InspectorView(
                viewModel: viewModel,
                currentLanguage: currentLanguage,
                presetPendingDeletion: $presetPendingDeletion
            )
            .inspectorColumnWidth(min: 300, ideal: 330, max: 420)
        }
        .toolbar { toolbarContent }
        .navigationTitle("Orlo")
        .overlay {
            if isDropTargeted { dropOverlay }
        }
        .animation(.smooth(duration: 0.2), value: isDropTargeted)
        .onDrop(of: [UTType.fileURL], isTargeted: $isDropTargeted) { providers in
            viewModel.handleDrop(providers: providers)
            return true
        }
        .alert(
            t("alert.preset.delete.title"),
            isPresented: Binding(
                get: { presetPendingDeletion != nil },
                set: { if !$0 { presetPendingDeletion = nil } }
            )
        ) {
            Button(t("alert.cancel"), role: .cancel) { presetPendingDeletion = nil }
            Button(t("alert.delete"), role: .destructive) {
                if let preset = presetPendingDeletion { viewModel.deletePreset(id: preset.id) }
                presetPendingDeletion = nil
            }
        } message: {
            if let preset = presetPendingDeletion {
                Text(L10n.format("alert.preset.delete.message", language: currentLanguage, preset.localizedDisplayName))
            }
        }
    }

    /// Queue above the comparator; with an empty queue, a single full-height
    /// invitation instead of two empty panes.
    @ViewBuilder
    private var mainArea: some View {
        if viewModel.items.isEmpty {
            QueueTable(viewModel: viewModel, currentLanguage: currentLanguage)
        } else {
            VSplitView {
                QueueTable(viewModel: viewModel, currentLanguage: currentLanguage)
                    .frame(minHeight: 200)
                ComparatorPane(viewModel: viewModel, currentLanguage: currentLanguage)
                    .frame(minHeight: 360)
            }
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            ActivityView(viewModel: viewModel, currentLanguage: currentLanguage)
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                viewModel.addFilesFromPanel()
            } label: {
                Label(t("button.add_files"), systemImage: "plus")
            }
            .help(t("button.add_files"))
        }

        ToolbarItem(placement: .primaryAction) {
            if viewModel.isConverting {
                Button {
                    viewModel.stopConversion()
                } label: {
                    Label(t("toolbar.stop"), systemImage: "stop.fill")
                        .labelStyle(.titleAndIcon)
                }
                .keyboardShortcut(".", modifiers: .command)
            } else {
                Button(action: convert) {
                    Label(t("toolbar.convert"), systemImage: "arrow.down.circle.fill")
                        .labelStyle(.titleAndIcon)
                }
                .orloProminentButton()
                .tint(OrloColors.primary)
                .disabled(viewModel.items.isEmpty)
                .keyboardShortcut(.return, modifiers: .command)
                .help(t("button.convert_all"))
            }
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                isInspectorPresented.toggle()
            } label: {
                Label(t("toolbar.inspector"), systemImage: "sidebar.right")
            }
            .help(t("toolbar.inspector"))
        }
    }

    /// Converts the queue, first asking where to save if no folder is set.
    private func convert() {
        if viewModel.settings.outputFolder == nil {
            viewModel.selectOutputFolder()
        }
        guard viewModel.settings.outputFolder != nil else { return }
        viewModel.convertAll()
    }

    // MARK: - Drop target

    private var dropOverlay: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(OrloColors.tint, style: StrokeStyle(lineWidth: 2, dash: [9, 7]))
            .background(OrloColors.tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                VStack(spacing: 10) {
                    Image(systemName: "square.and.arrow.down.on.square")
                        .font(.system(size: 40, weight: .light))
                        .foregroundStyle(OrloColors.tint)
                    Text(t("drop.title"))
                        .font(.title3.weight(.semibold))
                }
                .padding(.horizontal, 34)
                .padding(.vertical, 26)
                .orloGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .padding(14)
            .allowsHitTesting(false)
            .transition(.opacity)
    }
}
