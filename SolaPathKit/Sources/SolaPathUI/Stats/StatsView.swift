import Charts
import Domain
import SolaKit
import Stats
import SwiftUI

/// Totals for a week, month, year or all time, computed when the screen opens.
struct StatsView: View {
    @Bindable var model: AppModel
    @State private var kind: StatsRange.Kind = .month
    @State private var reference = Date()
    @State private var summary: StatsSummary?

    var range: StatsRange { .period(kind, containing: reference) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Sola.Space.l) {
                Picker(L("Range"), selection: $kind) {
                    Text(L("Week")).tag(StatsRange.Kind.week)
                    Text(L("Month")).tag(StatsRange.Kind.month)
                    Text(L("Year")).tag(StatsRange.Kind.year)
                    Text(L("All time")).tag(StatsRange.Kind.all)
                }
                .pickerStyle(.segmented)
                if kind != .all {
                    HStack {
                        Button { step(-1) } label: { Image(systemName: "chevron.left") }
                        Spacer()
                        Text(rangeTitle).font(.headline)
                        Spacer()
                        Button { step(1) } label: { Image(systemName: "chevron.right") }
                            .disabled(range.end.map { $0 > Date() } ?? true)
                    }
                }
                if let summary { SummaryView(summary: summary) } else { ProgressView().frame(maxWidth: .infinity) }
            }
            .padding(Sola.Space.l)
        }
        .navigationTitle(L("Stats"))
        .task(id: "\(kind)-\(reference.timeIntervalSince1970)-\(model.changeTick)") {
            summary = try? await model.stats.summary(range: range)
        }
        .navigationDestination(item: $model.openRecapWeek) { week in
            WeeklyRecapView(model: model, weekStart: week)
        }
    }

    var rangeTitle: String {
        guard let start = range.start else { return L("All time") }
        switch kind {
        case .week: return L("Week of %@", Fmt.shortDay(start))
        case .month: return start.formatted(.dateTime.month(.wide).year())
        case .year: return start.formatted(.dateTime.year())
        case .all: return L("All time")
        }
    }

    private func step(_ n: Int) {
        let comp: Calendar.Component = kind == .week ? .weekOfYear : kind == .month ? .month : .year
        reference = Calendar.current.date(byAdding: comp, value: n, to: reference) ?? reference
    }
}

struct SummaryView: View {
    let summary: StatsSummary

    var body: some View {
        VStack(alignment: .leading, spacing: Sola.Space.l) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: Sola.Space.m) {
                Tile(value: "\(summary.places)", label: L("Places"), symbol: "mappin")
                Tile(value: "\(summary.cities.count)", label: L("Cities"), symbol: "building.2")
                Tile(value: "\(summary.countries.count)", label: L("Countries"), symbol: "flag")
                Tile(value: Fmt.distance(summary.totalDistance), label: L("Travelled"), symbol: "point.topleft.down.to.point.bottomright.curvepath")
            }
            if !summary.newCities.isEmpty {
                VStack(alignment: .leading) {
                    Text(L("New cities")).font(.headline)
                    Text(summary.newCities.map(\.displayName).formatted(.list(type: .and)))
                }
                .solaCard()
            }
            if summary.totalDistance > 0 {
                VStack(alignment: .leading) {
                    Text(L("Distance by mode")).font(.headline)
                    Chart(summary.distanceByMode.filter { $0.value > 0 }.sorted { $0.value > $1.value }, id: \.key) { mode, meters in
                        BarMark(x: .value(L("Distance"), meters / 1000), y: .value(L("Mode"), mode.title))
                            .foregroundStyle(Sola.color(for: mode))
                            .annotation(position: .trailing) { Text(Fmt.distance(meters)).font(.caption2) }
                    }
                    .chartXAxisLabel("km")
                    .frame(height: CGFloat(max(1, summary.distanceByMode.filter { $0.value > 0 }.count)) * 36 + 30)
                }
                .solaCard()
            }
            if !summary.topPlaces.isEmpty {
                VStack(alignment: .leading, spacing: Sola.Space.s) {
                    Text(L("Most visited")).font(.headline)
                    ForEach(summary.topPlaces.prefix(5), id: \.0.id) { place, count in
                        HStack { Text(place.displayName); Spacer(); Text("\(count)").foregroundStyle(.secondary) }
                    }
                }
                .solaCard()
            }
            if !summary.people.isEmpty {
                VStack(alignment: .leading, spacing: Sola.Space.s) {
                    Text(L("People you saw")).font(.headline)
                    ForEach(summary.people.sorted { $0.value > $1.value }, id: \.key.id) { person, count in
                        HStack { Text(person.displayName); Spacer(); Text("\(count)").foregroundStyle(.secondary) }
                    }
                }
                .solaCard()
            }
        }
    }
}

struct Tile: View {
    let value: String
    let label: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: Sola.Space.xs) {
            Image(systemName: symbol).foregroundStyle(Sola.brand)
            Text(value).font(.title2.bold()).minimumScaleFactor(0.6).lineLimit(1)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .solaCard()
        .accessibilityElement(children: .combine)
    }
}

/// The recap for one week (opened from the Sunday notification).
struct WeeklyRecapView: View {
    let model: AppModel
    let weekStart: Date
    @State private var summary: StatsSummary?

    var body: some View {
        ScrollView {
            if let summary { SummaryView(summary: summary).padding(Sola.Space.l) } else { ProgressView() }
        }
        .navigationTitle(L("Week of %@", Fmt.shortDay(weekStart)))
        .task { summary = try? await model.stats.recap(weekContaining: weekStart.addingTimeInterval(3600)) }
    }
}
