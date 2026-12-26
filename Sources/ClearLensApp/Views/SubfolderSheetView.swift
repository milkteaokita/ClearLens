import AppKit
import ClearLensCore
import SwiftUI

struct SubfolderSheetView: View {
    @Bindable var viewModel: ScannerViewModel

    private var maxEntryBytes: Int64 {
        max(1, viewModel.subfolderEntries.map(\.sizeBytes).max() ?? 1)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if let root = viewModel.subfolderRootItem {
                    ItemIconView(item: root, size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewModel.f("subfolder.title", root.name))
                            .font(.headline)
                        Text(viewModel.t("subfolder.subtitle"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let currentURL = viewModel.subfolderBreadcrumbs.last {
                    Button {
                        viewModel.revealInFinder(currentURL)
                    } label: {
                        Label(viewModel.t("subfolder.open_current"), systemImage: "folder")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                Button(viewModel.t("subfolder.close")) {
                    viewModel.closeSubfolderInspector()
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding(16)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Array(viewModel.subfolderBreadcrumbs.enumerated()), id: \.offset) { idx, url in
                        if idx > 0 {
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        Button(url.lastPathComponent) {
                            viewModel.navigateSubfolder(to: url)
                        }
                        .buttonStyle(.plain)
                        .font(.caption.weight(idx == viewModel.subfolderBreadcrumbs.count - 1 ? .semibold : .regular))
                        .foregroundStyle(idx == viewModel.subfolderBreadcrumbs.count - 1 ? .primary : .secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(
                            idx == viewModel.subfolderBreadcrumbs.count - 1
                                ? Color.accentColor.opacity(0.14)
                                : Color.primary.opacity(0.05),
                            in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }

            Divider()

            if viewModel.isLoadingSubfolders {
                VStack(spacing: 12) {
                    ProgressView()
                    Text(viewModel.t("subfolder.loading"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.subfolderEntries.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "folder")
                        .font(.system(size: 32))
                        .foregroundStyle(.secondary)
                    Text(viewModel.t("subfolder.empty"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(viewModel.subfolderEntries) { entry in
                    HStack(spacing: 10) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: entry.url.path))
                            .resizable()
                            .frame(width: 22, height: 22)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(entry.name)
                                    .font(.body)
                                    .lineLimit(1)
                                if entry.accessDeniedCount > 0 {
                                    Image(systemName: "lock.trianglebadge.exclamationmark.fill")
                                        .font(.caption2)
                                        .foregroundStyle(.orange)
                                        .help(viewModel.f("subfolder.denied_help", Int64(entry.accessDeniedCount)))
                                }
                            }
                            if entry.isDirectory {
                                Text(viewModel.f("subfolder.file_count", entry.fileCount.formatted()))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer()

                        GeometryReader { geo in
                            let ratio = min(1.0, max(0.02, Double(entry.sizeBytes) / Double(maxEntryBytes)))
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.primary.opacity(0.08))
                                Capsule().fill(Color.accentColor.opacity(0.75))
                                    .frame(width: geo.size.width * ratio)
                            }
                        }
                        .frame(width: 90, height: 5)

                        Text(ByteFormatter.string(from: entry.sizeBytes))
                            .font(.body.monospacedDigit().weight(.medium))
                            .frame(width: 78, alignment: .trailing)

                        Button {
                            viewModel.revealInFinder(entry.url)
                        } label: {
                            Image(systemName: "arrow.up.forward.square")
                        }
                        .buttonStyle(.borderless)
                        .help(viewModel.t("row.reveal_finder_help"))

                        if entry.isDirectory {
                            Button {
                                viewModel.navigateSubfolder(to: entry.url)
                            } label: {
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.borderless)
                            .help(viewModel.t("subfolder.enter_help"))
                        } else {
                            Spacer().frame(width: 16)
                        }
                    }
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        if entry.isDirectory {
                            viewModel.navigateSubfolder(to: entry.url)
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .frame(width: 720, height: 520)
    }
}
