import SwiftUI

/// A titled horizontal row of curated options.
struct AIStudioOptionSection: View {
    let kind: AIStudioOption.Kind
    let selectedID: String
    let onSelect: (AIStudioOption) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("ai.section.\(kind.rawValue)"))
                .font(.title3.weight(.semibold)).foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, Design.padding)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(AIStudioCatalog.options(kind)) { option in
                        AIStudioOptionTile(option: option, selected: option.id == selectedID) { onSelect(option) }
                    }
                }
                .padding(.horizontal, Design.padding)
            }
            .scrollIndicators(.hidden)
        }
    }
}

struct AIStudioOptionTile: View {
    let option: AIStudioOption
    let selected: Bool
    let action: () -> Void
    @ScaledMetric(relativeTo: .caption) private var width: CGFloat = 84

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 18)
                    .fill(LinearGradient(colors: option.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: width, height: width * 1.15)
                    .overlay {
                        Image(systemName: option.symbol)
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.35), radius: 4, y: 1)
                    }
                    .overlay(alignment: .topTrailing) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.title3).symbolRenderingMode(.palette)
                                .foregroundStyle(.black, Design.accent)
                                .padding(6)
                        }
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 18)
                            .strokeBorder(selected ? Design.accent : .white.opacity(0.08), lineWidth: selected ? 3 : 1)
                    }
                Text(option.title)
                    .font(.footnote.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? .white : Design.muted)
                    .lineLimit(2).multilineTextAlignment(.center)
                    .frame(width: width)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(option.title))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// One clear state with an optional next step.
struct AIStudioFailureCard: View {
    let failure: AIStudioFailure
    let quota: AIStudioQuota?
    var onRetry: (() -> Void)?
    /// Nil when a nearby primary button already offers Pro.
    var onUpgrade: (() -> Void)?
    /// Offered when the server does not recognise a Pro user.
    var onRestore: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.title2).foregroundStyle(tint)
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(L(copy.title)).font(.headline).foregroundStyle(.white)
                Text(detail).font(.subheadline).foregroundStyle(Design.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if let action = actionTitle {
                    Button(L(action)) { isRestore ? onRestore?() : isUpgrade ? onUpgrade?() : onRetry?() }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Design.accent)
                        .padding(.top, 4)
                        .frame(minHeight: 44)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Design.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(tint.opacity(0.35), lineWidth: 1) }
        .accessibilityElement(children: .combine)
    }

    private var isUpgrade: Bool { failure == .proRequired && onUpgrade != nil }
    private var isRestore: Bool { failure == .proNotRecognized && onRestore != nil }

    private var copy: (title: String, detail: String) {
        switch failure {
        case .offline: ("ai.error.offline.title", "ai.error.offline.detail")
        case .busy, .inProgress: ("ai.error.busy.title", "ai.error.busy.detail")
        case .unavailable: ("ai.error.unavailable.title", "ai.error.unavailable.detail")
        case .proRequired: ("ai.error.pro.title", "ai.pro.note")
        case .proNotRecognized: ("ai.error.proMismatch.title", "ai.error.proMismatch.detail")
        case .quotaReached: ("ai.error.limit.title", "ai.error.limit.detail")
        case .generationFailed, .invalidResponse, .unauthorized: ("ai.error.failed.title", "ai.error.failed.detail")
        }
    }

    private var detail: String {
        if case .quotaReached(let latest) = failure {
            return AIStudioRules.renewalText(latest ?? quota) ?? L("ai.error.busy.detail")
        }
        return L(copy.detail)
    }

    private var actionTitle: String? {
        if isRestore { return "purchase.restore" }
        if isUpgrade { return "ai.goPro" }
        return onRetry == nil ? nil : "ai.retry"
    }

    private var symbol: String {
        switch failure {
        case .offline: "wifi.slash"
        case .busy, .inProgress: "hourglass"
        case .unavailable: "clock.badge.exclamationmark"
        case .proRequired, .proNotRecognized: "crown.fill"
        case .quotaReached: "calendar"
        case .generationFailed, .invalidResponse, .unauthorized: "exclamationmark.triangle.fill"
        }
    }

    private var tint: Color {
        switch failure {
        case .quotaReached, .proRequired, .proNotRecognized: Design.accent
        case .offline, .busy, .inProgress, .unavailable: .orange
        case .generationFailed, .invalidResponse, .unauthorized: .red
        }
    }
}

/// Full-screen progress while the Worker paints.
struct AIStudioGeneratingView: View {
    let selection: AIStudioSelection
    var onCancel: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var colors: [Color] {
        let subject = AIStudioCatalog.subjects.first { $0.id == selection.subject }?.colors ?? []
        let mood = AIStudioCatalog.moods.first { $0.id == selection.mood }?.colors ?? []
        return (mood.prefix(1) + subject + mood.suffix(1)).map { $0 }
    }

    var body: some View {
        ZStack {
            Design.background.opacity(0.94).ignoresSafeArea()
            TimelineView(.animation(paused: reduceMotion)) { context in
                let phase = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 8) / 8
                Circle()
                    .fill(AngularGradient(colors: colors + colors.prefix(1), center: .center, angle: .degrees(phase * 360)))
                    .frame(width: 220, height: 220)
                    .blur(radius: 50)
                    .opacity(0.85)
            }
            .accessibilityHidden(true)
            VStack(spacing: 16) {
                ProgressView().controlSize(.large).tint(.white)
                Text(L("ai.generating")).font(.title3.weight(.semibold)).foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text(L("ai.generating.detail")).font(.subheadline).foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
            }
            .padding(Design.padding)
            .accessibilityElement(children: .combine)
            Button(action: onCancel) {
                Text(L("action.cancel")).font(.headline).foregroundStyle(.white)
                    .padding(.horizontal, 28).frame(minHeight: 48)
                    .background(Design.surface, in: Capsule())
            }
            .buttonStyle(.plain)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, Design.padding)
            .accessibilityIdentifier("ai.cancel")
        }
    }
}
