import ClearLensCore
import SwiftUI

struct CleanConfirmationSheet: View {
    @Bindable var viewModel: ScannerViewModel

    private var lang: AppLanguage { viewModel.effectiveLanguage }

    private var safeItems: [ScannedItem] {
        viewModel.selectedItems.filter { $0.safetyLevel == .safe }
    }

    private var cautionItems: [ScannedItem] {
        viewModel.selectedItems.filter { $0.safetyLevel == .caution }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "trash.circle.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(cautionItems.isEmpty ? .green : .orange)

                VStack(alignment: .leading, spacing: 3) {
                    Text(viewModel.t("confirm.title"))
                        .font(.title2.bold())
                    Text(viewModel.f(
                        "confirm.subtitle",
                        Int64(viewModel.selectedItems.count),
                        ByteFormatter.string(from: viewModel.selectedTotalBytes)
                    ))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
            }

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "checkmark.shield.fill")
                    .foregroundStyle(.green)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.t("confirm.guarantee.title"))
                        .font(.subheadline.weight(.semibold))
                    Text(viewModel.t("confirm.guarantee.body"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.green.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            if !cautionItems.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .padding(.top, 1)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewModel.f("confirm.caution.title", Int64(cautionItems.count)))
                            .font(.subheadline.weight(.semibold))
                        Text(viewModel.t("confirm.caution.body"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            List {
                if !cautionItems.isEmpty {
                    Section(viewModel.f("confirm.section.caution", Int64(cautionItems.count))) {
                        ForEach(cautionItems) { item in
                            previewRow(item)
                        }
                    }
                }
                if !safeItems.isEmpty {
                    Section(viewModel.f("confirm.section.safe", Int64(safeItems.count))) {
                        ForEach(safeItems) { item in
                            previewRow(item)
                        }
                    }
                }
            }
            .listStyle(.inset)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
            )

            HStack {
                Button(viewModel.t("confirm.cancel")) {
                    viewModel.showingConfirmationSheet = false
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button {
                    viewModel.confirmAndMoveSelectedToTrash()
                } label: {
                    Label(
                        viewModel.f("confirm.action", ByteFormatter.string(from: viewModel.selectedTotalBytes)),
                        systemImage: "trash"
                    )
                }
                .buttonStyle(.borderedProminent)
                .tint(cautionItems.isEmpty ? .accentColor : .orange)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 620, height: 500)
    }

    private func previewRow(_ item: ScannedItem) -> some View {
        HStack(spacing: 10) {
            ItemIconView(item: item, size: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text(item.displayPath(in: lang))
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            SafetyBadge(level: item.safetyLevel, language: lang, compact: true)
            Text(ByteFormatter.string(from: item.sizeBytes))
                .font(.subheadline.monospacedDigit().weight(.medium))
                .frame(width: 72, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }
}
