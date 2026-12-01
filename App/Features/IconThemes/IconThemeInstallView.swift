import SwiftUI

/// Root of the icon theme module: installs one pack's icons through a configuration profile.
/// Works pushed on a navigation stack or presented in a sheet.
struct IconThemeInstallView: View {
    @Environment(PurchasesService.self) private var purchases
    @State private var model: IconThemeInstallViewModel
    @State private var showPro = false

    init(collection: ThemeCollection) {
        _model = State(initialValue: IconThemeInstallViewModel(
            collection: collection, probe: SystemAppAvailabilityProbe(), system: LiveIconThemeSystem()))
    }

    var body: some View {
        ScrollView {
            IconThemeInstallSections(model: model) {
                InstallView(kind: .icons)
            }
            .padding(Design.padding)
        }
        .background(Design.background)
        .safeAreaInset(edge: .bottom) {
            IconThemeActionBar(model: model) {
                guard purchases.isPro else { showPro = true; return }
                Task { await model.install() }
            }
        }
        .navigationTitle(LocalizedStringKey("icontheme.title"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPro) { ProPaywallView(source: .discover) }
        .onAppear { model.viewed() }
        .onDisappear { if model.phase != .downloaded { model.reset() } }
    }
}

/// Everything above the action bar. Separate so tests can render it without a scroll view.
struct IconThemeInstallSections<Fallback: View>: View {
    let model: IconThemeInstallViewModel
    /// `false` draws rows without their menus (menus cannot be rendered off screen).
    var interactive = true
    @ViewBuilder let fallback: () -> Fallback

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            IconThemePackPreview(collection: model.collection, thumbnails: model.thumbnails)
            intro
            apps
            settingsSteps
            removal
            fallbackCard
        }
        .foregroundStyle(.white)
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("icontheme.intro.title").font(.title2.bold())
            Text("icontheme.intro.body").foregroundStyle(Design.muted)
            Label("icontheme.intro.safe", systemImage: "lock.shield")
                .font(.subheadline)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Design.surface, in: RoundedRectangle(cornerRadius: 18))
        }
    }

    private var apps: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("icontheme.apps.title").font(.title3.bold())
                Spacer()
                Text(String(format: L("icontheme.apps.count"), model.selectedCount, model.slots.count))
                    .font(.subheadline.monospacedDigit()).foregroundStyle(Design.accent)
            }
            Text("icontheme.apps.hint").font(.subheadline).foregroundStyle(Design.muted)
            VStack(spacing: 0) {
                ForEach(model.slots) { slot in
                    IconThemeSlotRow(slot: slot, thumbnail: model.thumbnails[slot.index], interactive: interactive) { model.choose($0, for: slot.index) }
                    if slot.index < model.slots.count - 1 { Divider().overlay(Color.white.opacity(0.08)).padding(.leading, 70) }
                }
            }
            .background(Design.surface, in: RoundedRectangle(cornerRadius: 22))
        }
    }

    private var settingsSteps: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("icontheme.steps.title").font(.title3.bold())
            ForEach(1...3, id: \.self) { step in
                HStack(alignment: .top, spacing: 14) {
                    Text(step, format: .number)
                        .font(.headline).foregroundStyle(.black)
                        .frame(width: 30, height: 30)
                        .background(Design.accent, in: Circle())
                        .accessibilityHidden(true)
                    Text(LocalizedStringKey(String("icontheme.steps.\(step)"))).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
            Text("icontheme.steps.note").font(.footnote).foregroundStyle(Design.muted)
            Text("icontheme.steps.stolen").font(.footnote).foregroundStyle(Design.muted)
        }
    }

    private var removal: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("icontheme.remove.title", systemImage: "trash").font(.headline)
            Text("icontheme.remove.body").font(.subheadline).foregroundStyle(Design.muted)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Design.surface, in: RoundedRectangle(cornerRadius: 22))
    }

    private var fallbackCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("icontheme.fallback.title").font(.headline)
            Text("icontheme.fallback.body").font(.subheadline).foregroundStyle(Design.muted)
            NavigationLink(destination: fallback) {
                Label("icontheme.fallback.link", systemImage: "square.on.square")
                    .font(.subheadline.bold())
                    .foregroundStyle(Design.accent)
                    .frame(minHeight: 44)
            }
            .simultaneousGesture(TapGesture().onEnded { model.fallbackOpened() })
        }
    }
}

struct IconThemePackPreview: View {
    let collection: ThemeCollection
    let thumbnails: [UIImage]
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
            ForEach(thumbnails.indices, id: \.self) { index in
                Image(uiImage: thumbnails[index])
                    .resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(16)
        .background(Design.tint(collection).opacity(0.14), in: RoundedRectangle(cornerRadius: Design.radius))
        .accessibilityElement()
        .accessibilityLabel(Text(LocalizedStringKey(collection.titleKey)))
    }
}

struct IconThemeSlotRow: View {
    let slot: IconThemeInstallViewModel.Slot
    let thumbnail: UIImage
    var interactive = true
    let choose: (IconThemeApp?) -> Void

    var body: some View {
        if interactive { menu } else { label }
    }

    private var menu: some View {
        Menu {
            ForEach(slot.options, id: \.app) { option in
                Button { choose(option.app) } label: {
                    if slot.choice == option.app { Label(option.app.label, systemImage: "checkmark") }
                    else { Text(menuTitle(option.app, option.availability)) }
                }
                .disabled(!option.availability.isSelectable)
            }
            Divider()
            Button(role: .destructive) { choose(nil) } label: { Label("icontheme.app.leaveOut", systemImage: "minus.circle") }
        } label: {
            label
        }
        .buttonStyle(.plain)
        .disabled(slot.selectableOptions.isEmpty)
        .accessibilityHint(Text("icontheme.app.choose"))
    }

    private var label: some View {
        HStack(spacing: 14) {
            Image(uiImage: thumbnail)
                .resizable().frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .opacity(slot.choice == nil ? 0.4 : 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(slot.choice?.label ?? L("icon.\(slot.index)"))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(slot.choice == nil ? Design.muted : .white)
                Text(LocalizedStringKey(statusKey)).font(.caption).foregroundStyle(statusColor)
            }
            Spacer(minLength: 8)
            Image(systemName: slot.choice == nil ? "plus.circle" : "checkmark.circle.fill")
                .font(.title3)
                .foregroundStyle(slot.choice == nil ? Design.muted : Design.accent)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
    }

    private var statusKey: String {
        if let choice = slot.choice {
            return slot.availability(of: choice) == .installed ? "icontheme.app.installed" : "icontheme.app.unknown"
        }
        if slot.selectableOptions.isEmpty {
            return slot.options.contains { $0.availability == .needsShortcuts } ? "icontheme.app.needsShortcuts" : "icontheme.app.missing"
        }
        return "icontheme.app.excluded"
    }

    private var statusColor: Color { slot.choice == nil ? Design.muted : Design.accent.opacity(0.85) }

    private func menuTitle(_ app: IconThemeApp, _ availability: IconThemeAvailability) -> String {
        switch availability {
        case .missing: "\(app.label) · \(L("icontheme.app.missing"))"
        case .needsShortcuts: "\(app.label) · \(L("icontheme.app.needsShortcuts"))"
        case .installed, .unknown: app.label
        }
    }
}

/// Status and the one primary action, pinned above the home indicator.
struct IconThemeActionBar: View {
    let model: IconThemeInstallViewModel
    let install: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            status
            switch model.phase {
            case .choosing, .preparing:
                PrimaryButton(title: model.isBusy ? L("icontheme.cta.working") : String(format: L("icontheme.cta"), model.selectedCount),
                              symbol: "square.grid.3x3.square", action: install)
                    .disabled(model.isBusy || model.selectedCount == 0)
                    .opacity(model.selectedCount == 0 ? 0.5 : 1)
            case .waiting:
                Button { model.copyLink() } label: {
                    Label("icontheme.copy", systemImage: "doc.on.doc").frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.bordered).tint(Design.accent)
            case .downloaded, .failed:
                PrimaryButton(title: "icontheme.retry", symbol: "arrow.clockwise") { model.reset() }
            }
        }
        .padding(.horizontal, Design.padding).padding(.top, 14).padding(.bottom, 8)
        .background(Design.background.opacity(0.96))
        .foregroundStyle(.white)
    }

    @ViewBuilder private var status: some View {
        switch model.phase {
        case .choosing, .preparing:
            EmptyView()
        case .waiting:
            statusCard("safari", "icontheme.waiting.title", "icontheme.waiting.body", tint: Design.accent)
        case .downloaded:
            statusCard("checkmark.seal.fill", "icontheme.downloaded.title", "icontheme.downloaded.body", tint: Design.accent)
        case .failed(let message):
            statusCard("exclamationmark.triangle.fill", nil, message, tint: .orange)
        }
    }

    private func statusCard(_ symbol: String, _ title: String?, _ body: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                if let title { Text(LocalizedStringKey(title)).font(.headline) }
                Text(LocalizedStringKey(body)).font(.subheadline).foregroundStyle(Design.muted)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Design.surface, in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}
