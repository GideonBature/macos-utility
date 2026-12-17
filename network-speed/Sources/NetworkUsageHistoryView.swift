import SwiftUI
import Charts

struct NetworkUsageHistoryView: View {
    @ObservedObject var history: NetworkUsageHistory
    @State private var range: Int = 30

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Network Speed — Usage History").font(.largeTitle.bold())
                Text("This Mac · all non-loopback interfaces counted by Network Speed")
                    .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    HistoryMetricCard(title: "Today",
                                      value: networkBytesString(history.todayBytes),
                                      subtitle: "since your first sample today")
                    HistoryMetricCard(title: "This week",
                                      value: networkBytesString(history.thisWeekBytes),
                                      subtitle: "ISO week · tracked days")
                    HistoryMetricCard(title: "This month",
                                      value: networkBytesString(history.thisMonthBytes),
                                      subtitle: "calendar month · tracked days")
                    HistoryMetricCard(title: "This year",
                                      value: networkBytesString(history.thisYearBytes),
                                      subtitle: "calendar year · tracked days")
                }

                GroupBox {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Daily traffic").font(.headline)
                            Spacer()
                            Picker("Range", selection: $range) {
                                Text("7 days").tag(7)
                                Text("30 days").tag(30)
                                Text("90 days").tag(90)
                                Text("180 days").tag(180)
                                Text("365 days").tag(365)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 420)
                            .labelsHidden()
                        }

                        Chart(history.points(daysBack: range)) { point in
                            BarMark(
                                x: .value("Day", point.date, unit: .day),
                                y: .value("GB", point.bytes / 1_000_000_000)
                            )
                            .foregroundStyle(Color.accentColor)
                        }
                        .frame(height: 240)
                        .chartYAxisLabel("GB")

                        Text("History begins \(history.firstTrackedText) and covers \(history.trackedDays) tracked day(s) — total \(networkBytesString(history.trackedTotalBytes)). Only days while Network Speed was running appear here. Interface counters reset on reboot, so history is accumulated forward from the first sample.")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    .padding(10)
                }
            }
            .padding(24)
        }
        .frame(minWidth: 760, minHeight: 560)
    }
}

struct HistoryMetricCard: View {
    let title: String
    let value: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.callout).foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 25, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.65)
                .lineLimit(1)
            Text(subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.accentColor.opacity(0.09)))
    }
}
