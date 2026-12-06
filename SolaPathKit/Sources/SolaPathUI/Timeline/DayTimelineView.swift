import Domain
import SolaKit
import SwiftUI

/// Visits, legs and gaps for one day, plus a map (CUJ 2). Pull down to process new data.
struct DayTimelineView: View {
    let model: AppModel
    @State private var day = Calendar.current.startOfDay(for: Date())
    @State private var items: [TimelineItem] = []
    @State private var showPicker = false
    @State private var loaded = false

    var dayRange: TimeRange {
        TimeRange(start: day, end: Calendar.current.date(byAdding: .day, value: 1, to: day)!)
    }

    var body: some View {
        List {
            Section {
                DayMapView(items: items).frame(height: 220).listRowInsets(EdgeInsets())
            }
            if items.isEmpty && loaded {
                ContentUnavailableView(L("Nothing recorded"), systemImage: "map",
                                       description: Text(L("Visits and trips appear here as they're recorded.")))
            }
            ForEach(items) { item in
                switch item {
                case .visit(let v):
                    NavigationLink(value: v.id) { VisitRow(visit: v) }
                case .leg(let l):
                    LegRow(leg: l, model: model)
                case .gap(let g):
                    GapRow(gap: g)
                }
            }
        }
        .navigationTitle(Fmt.day(day))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: UUID.self) { id in VisitDetailView(model: model, visitID: id) }
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                Button { move(-1) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel(L("Previous day"))
                Button { move(1) } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel(L("Next day"))
                    .disabled(Calendar.current.isDateInToday(day))
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showPicker = true } label: { Image(systemName: "calendar") }
                    .accessibilityLabel(L("Choose day"))
            }
        }
        .sheet(isPresented: $showPicker) {
            NavigationStack {
                DatePicker(L("Day"), selection: $day, in: ...Date(), displayedComponents: .date)
                    .datePickerStyle(.graphical).padding()
                    .toolbar { Button(L("Done")) { showPicker = false } }
            }
            .presentationDetents([.medium])
        }
        .refreshable { await model.refresh() }
        .task(id: "\(day.timeIntervalSince1970)-\(model.changeTick)") { await load() }
        .onChange(of: day) { _, new in day = Calendar.current.startOfDay(for: new) }
    }

    private func move(_ days: Int) {
        day = Calendar.current.date(byAdding: .day, value: days, to: day) ?? day
    }

    private func load() async {
        items = (try? await model.reader.items(in: dayRange)) ?? []
        loaded = true
    }
}

struct VisitRow: View {
    let visit: VisitItem

    var body: some View {
        HStack(alignment: .top, spacing: Sola.Space.m) {
            Image(systemName: Sola.symbol(for: visit.place?.kind ?? .other))
                .foregroundStyle(Sola.brand).font(.title3).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(visit.place?.displayName ?? L("Unnamed place")).font(.headline)
                if let sub = visit.place?.subtitle { Text(sub).font(.subheadline).foregroundStyle(.secondary) }
                Text(timeText).font(.caption).foregroundStyle(.secondary)
                if !visit.people.isEmpty {
                    Label(visit.people.map(\.displayName).formatted(.list(type: .and)), systemImage: "person.2")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if visit.source == .imported {
                Image(systemName: "square.and.arrow.down").font(.caption).foregroundStyle(.tertiary)
                    .accessibilityLabel(L("Imported"))
            }
        }
        .accessibilityElement(children: .combine)
    }

    var timeText: String {
        let tz = visit.timeZone
        if let end = visit.end {
            return "\(Fmt.time(visit.start, tz)) – \(Fmt.time(end, tz)) · \(Fmt.duration(end.timeIntervalSince(visit.start)))"
        }
        return L("Since %@", Fmt.time(visit.start, tz))
    }
}

/// A leg: tap the mode button and pick a mode (two taps, CUJ 3). Tap the row for details.
struct LegRow: View {
    let leg: LegItem
    let model: AppModel

    var body: some View {
        HStack(spacing: Sola.Space.m) {
            Menu {
                ForEach(TransportMode.userChoices, id: \.self) { mode in
                    Button { relabel(mode) } label: { Label(mode.title, systemImage: Sola.symbol(for: mode)) }
                }
            } label: {
                Image(systemName: Sola.symbol(for: leg.mode))
                    .foregroundStyle(.white).frame(width: 28, height: 28)
                    .background(Sola.color(for: leg.mode), in: Circle())
            }
            .buttonStyle(.borderless)  // keeps the tap on the menu, not the row's navigation link
            .accessibilityLabel(L("Change mode, now %@", leg.mode.title))
            NavigationLink {
                LegDetailView(model: model, legID: leg.id)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(leg.mode.title).font(.subheadline.weight(.semibold))
                    Text("\(Fmt.duration(leg.end.timeIntervalSince(leg.start))) · \(Fmt.distance(leg.distance))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.leading, Sola.Space.s)
    }

    private func relabel(_ mode: TransportMode) {
        Task {
            try? await model.writer.relabelLeg(leg.id, mode: mode)
            await model.pipeline.requestRun(reason: .userRefresh)
        }
    }
}

struct GapRow: View {
    let gap: GapItem

    var body: some View {
        Label {
            VStack(alignment: .leading) {
                Text(gap.reason.title).font(.subheadline)
                Text(Fmt.duration(gap.end.timeIntervalSince(gap.start))).font(.caption)
            }
        } icon: {
            Image(systemName: Sola.symbol(for: gap.reason))
        }
        .foregroundStyle(.secondary)
    }
}
