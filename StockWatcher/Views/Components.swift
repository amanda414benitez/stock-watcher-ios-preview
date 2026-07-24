import SwiftUI

struct SectionHeading: View {
    let title: String
    let detail: String?
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.title3.weight(.bold)).foregroundStyle(AppTheme.ink)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(AppTheme.muted) }
            }
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.teal)
            }
        }
    }
}

struct MetricCard: View {
    let title: String
    let value: String
    var detail: String?
    var tint: Color = AppTheme.forest

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(.caption.weight(.bold)).tracking(1).foregroundStyle(AppTheme.muted)
            Text(value).font(.title2.weight(.bold).monospacedDigit()).foregroundStyle(tint)
            if let detail { Text(detail).font(.caption).foregroundStyle(AppTheme.muted) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .stockWatcherCard()
    }
}

struct EmptyState: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.largeTitle).foregroundStyle(AppTheme.teal)
            Text(title).font(.headline)
            Text(message).multilineTextAlignment(.center).font(.subheadline).foregroundStyle(AppTheme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
        .stockWatcherCard()
    }
}

struct ErrorBanner: View {
    let message: String
    var body: some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .font(.subheadline)
            .foregroundStyle(AppTheme.red)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.red.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .accessibilityLabel("Error: \(message)")
    }
}

struct PositiveNegativeText: View {
    let value: Decimal
    let currency: String

    var body: some View {
        let isPositive = value >= 0
        Text("\(isPositive ? "+" : "")\(value.formatted(.currency(code: currency)))")
            .foregroundStyle(isPositive ? AppTheme.green : AppTheme.red)
            .monospacedDigit()
    }
}

struct LoadingState: View {
    var body: some View {
        VStack(spacing: 12) {
            ProgressView().tint(AppTheme.teal)
            Text("Loading your portfolio…").font(.subheadline).foregroundStyle(AppTheme.muted)
        }
        .frame(maxWidth: .infinity, minHeight: 180)
    }
}
