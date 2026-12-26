import ClearLensCore
import SwiftUI

/// Dual macOS Storage-style horizontal capacity visualization:
/// 1) Overall boot disk capacity (Used / Purgeable / Strictly Free)
/// 2) Detailed color-coded breakdown of what macOS hides inside "系統資料 / 其他"
struct StorageBarView: View {
    let overview: DiskOverview
    let categoryTotals: [StorageCategory: Int64]
    let onSelectCategory: (StorageCategory) -> Void

    private var physicalCategories: [(category: StorageCategory, bytes: Int64)] {
        StorageCategory.allCases
            .filter { !$0.isVirtualCategory }
            .map { ($0, categoryTotals[$0] ?? 0) }
            .filter { $0.bytes > 0 }
            .sorted { $0.bytes > $1.bytes }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // 1. Boot Disk Overview Bar
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Label(overview.volumeName, systemImage: "internaldrive.fill")
                        .font(.headline)
                    Spacer()
                    Text("可用 \(ByteFormatter.string(from: overview.importantAvailableBytes)) / 總計 \(ByteFormatter.string(from: overview.totalCapacityBytes))")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                GeometryReader { geo in
                    let total = max(1, Double(overview.totalCapacityBytes))
                    let effectiveUsedWidth = geo.size.width * min(1, Double(overview.effectiveUsedBytes) / total)
                    let purgeableWidth = geo.size.width * min(1, Double(overview.purgeableBytes) / total)

                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.08))

                        HStack(spacing: 1) {
                            if effectiveUsedWidth > 0 {
                                Rectangle()
                                    .fill(Color.accentColor.opacity(0.85))
                                    .frame(width: max(2, effectiveUsedWidth))
                            }
                            if purgeableWidth > 0 {
                                Rectangle()
                                    .fill(StorageCategory.snapshotsAndPurgeable.color.opacity(0.75))
                                    .frame(width: max(2, purgeableWidth))
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }
                .frame(height: 14)

                HStack(spacing: 16) {
                    legendDot(color: .accentColor.opacity(0.85), label: "實際使用", value: overview.effectiveUsedBytes)
                    if overview.purgeableBytes > 0 {
                        legendDot(color: StorageCategory.snapshotsAndPurgeable.color.opacity(0.75), label: "APFS 可清除空間", value: overview.purgeableBytes)
                    }
                    legendDot(color: .primary.opacity(0.15), label: "純剩餘空間", value: overview.availableBytes)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Divider()

            // 2. "System Data / Other" Segmented Breakdown Bar
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("「系統資料 / 其他」拆解佔比")
                        .font(.headline)
                    Spacer()
                    Text("已剖析 \(ByteFormatter.string(from: overview.scannedSystemDataBytes))")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                }

                GeometryReader { geo in
                    let total = max(1, Double(overview.scannedSystemDataBytes))
                    HStack(spacing: 2) {
                        ForEach(physicalCategories, id: \.category) { entry in
                            let ratio = Double(entry.bytes) / total
                            let width = max(4, (geo.size.width - CGFloat(max(0, physicalCategories.count - 1) * 2)) * ratio)
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(entry.category.color)
                                .frame(width: width)
                                .help("\(entry.category.title)：\(ByteFormatter.string(from: entry.bytes))")
                                .onTapGesture {
                                    onSelectCategory(entry.category)
                                }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .frame(height: 22)

                // Interactive category chips legend
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 185), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(physicalCategories, id: \.category) { entry in
                        Button {
                            onSelectCategory(entry.category)
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(entry.category.color)
                                    .frame(width: 9, height: 9)
                                Text(entry.category.title)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Text(ByteFormatter.string(from: entry.bytes))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private func legendDot(color: Color, label: String, value: Int64) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text("\(label)：\(ByteFormatter.string(from: value))")
                .monospacedDigit()
        }
    }
}
