import Domain
import SolaKit
import Stats
import SwiftUI

/// Places, cities, countries and people, with visit counts.
struct PlacesView: View {
    let model: AppModel
    @State private var segment: Segment = .places
    @State private var places: [PlaceSummary] = []
    @State private var people: [PersonInfo] = []
    @State private var search = ""

    enum Segment: Hashable { case places, cities, countries, people }

    var body: some View {
        List {
            Picker(L("Show"), selection: $segment) {
                Text(L("Places")).tag(Segment.places)
                Text(L("Cities")).tag(Segment.cities)
                Text(L("Countries")).tag(Segment.countries)
                Text(L("People")).tag(Segment.people)
            }
            .pickerStyle(.segmented).listRowBackground(Color.clear)
            switch segment {
            case .places:
                ForEach(filteredPlaces) { s in
                    NavigationLink { PlaceDetailView(model: model, placeID: s.place.id) } label: {
                        CountRow(symbol: Sola.symbol(for: s.place.kind), title: s.place.displayName,
                                 subtitle: s.place.subtitle, count: s.visits)
                    }
                }
            case .cities:
                ForEach(cities, id: \.0.id) { city, count, places in
                    CountRow(symbol: "building.2", title: city.displayName,
                             subtitle: Locale.current.localizedString(forRegionCode: city.countryCode),
                             count: count, detail: L("%lld places", places))
                }
            case .countries:
                ForEach(countries, id: \.0) { code, count in
                    CountRow(symbol: "flag", title: Locale.current.localizedString(forRegionCode: code) ?? code,
                             subtitle: nil, count: count)
                }
            case .people:
                ForEach(people) { person in
                    NavigationLink { PersonView(model: model, person: person) } label: {
                        Label(person.displayName, systemImage: "person.crop.circle")
                    }
                }
            }
        }
        .searchable(text: $search)
        .navigationTitle(L("Places"))
        .task(id: model.changeTick) {
            places = (try? await model.stats.placeSummaries()) ?? []
            people = (try? await model.reader.people()) ?? []
        }
    }

    var filteredPlaces: [PlaceSummary] {
        search.isEmpty ? places : places.filter { $0.place.displayName.localizedCaseInsensitiveContains(search) }
    }

    var cities: [(CityInfo, Int, Int)] {
        var byCity: [UUID: (CityInfo, Int, Int)] = [:]
        for s in places {
            guard let c = s.place.city else { continue }
            var entry = byCity[c.id] ?? (c, 0, 0)
            entry.1 += s.visits
            entry.2 += 1
            byCity[c.id] = entry
        }
        return byCity.values.filter { search.isEmpty || $0.0.displayName.localizedCaseInsensitiveContains(search) }
            .sorted { $0.1 > $1.1 }
    }

    var countries: [(String, Int)] {
        var byCountry: [String: Int] = [:]
        for s in places { if let cc = s.place.countryCode { byCountry[cc, default: 0] += s.visits } }
        return byCountry.sorted { $0.value > $1.value }.map { ($0.key, $0.value) }
    }
}

struct CountRow: View {
    let symbol: String
    let title: String
    let subtitle: String?
    let count: Int
    var detail: String?

    var body: some View {
        HStack {
            Image(systemName: symbol).foregroundStyle(Sola.brand).frame(width: 28)
            VStack(alignment: .leading) {
                Text(title)
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text(L("%lld visits", count)).font(.caption).foregroundStyle(.secondary)
                if let detail { Text(detail).font(.caption2).foregroundStyle(.tertiary) }
            }
        }
    }
}

/// Rename a place, set it as Home or Work, or merge it into another place.
struct PlaceDetailView: View {
    let model: AppModel
    let placeID: UUID
    @State private var place: PlaceInfo?
    @State private var name = ""
    @State private var visits: [VisitItem] = []
    @State private var showMerge = false

    var body: some View {
        Form {
            if let place {
                Section(L("Name")) {
                    TextField(L("Name"), text: $name, prompt: Text(place.systemName ?? L("Unnamed place")))
                        .onSubmit { let n = name; Task { try? await model.writer.renamePlace(placeID, name: n) } }
                    if let sub = place.subtitle { LabeledContent(L("City"), value: sub) }
                }
                Section(L("Kind")) {
                    Picker(L("Kind"), selection: Binding(get: { place.kind }, set: { kind in
                        Task { try? await model.writer.setPlaceKind(placeID, kind: kind) }
                    })) {
                        Label(L("Home"), systemImage: Sola.symbol(for: PlaceKind.home)).tag(PlaceKind.home)
                        Label(L("Work"), systemImage: Sola.symbol(for: PlaceKind.work)).tag(PlaceKind.work)
                        Label(L("Other"), systemImage: Sola.symbol(for: PlaceKind.other)).tag(PlaceKind.other)
                    }
                    .pickerStyle(.segmented)
                }
                if !place.residents.isEmpty {
                    Section(L("Friend's place")) {
                        ForEach(place.residents) { Label($0.displayName, systemImage: "person.crop.circle") }
                    }
                }
                Section(L("Visits")) {
                    ForEach(visits.suffix(30).reversed()) { v in
                        LabeledContent(Fmt.shortDay(v.start), value: Fmt.duration(v.range(now: Date()).duration))
                    }
                }
                Section {
                    Button(L("Merge into another place…")) { showMerge = true }
                } footer: {
                    Text(L("Use this when the same place shows up twice. Its visits move to the other place."))
                }
            }
        }
        .navigationTitle(place?.displayName ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: model.changeTick) {
            place = try? await model.reader.place(placeID)
            name = place?.userName ?? ""
            visits = ((try? await model.reader.visits(in: nil)) ?? []).filter { $0.place?.id == placeID }
        }
        .sheet(isPresented: $showMerge) {
            if let place {
                PlaceChooser(model: model, near: place.centre) { target in
                    showMerge = false
                    guard target != placeID else { return }
                    Task { try? await model.writer.mergePlace(placeID, into: target) }
                }
            }
        }
    }
}

struct PersonView: View {
    let model: AppModel
    let person: PersonInfo
    @State private var name = ""
    @State private var visits: [VisitItem] = []

    var body: some View {
        Form {
            Section(L("Name")) {
                TextField(L("Name"), text: $name)
                    .onSubmit { let n = name; Task { try? await model.writer.renamePerson(person.id, name: n) } }
            }
            Section(L("Seen")) {
                LabeledContent(L("Visits together"), value: "\(visits.count)")
                if let last = visits.last { LabeledContent(L("Last time"), value: Fmt.shortDay(last.start)) }
                ForEach(visits.suffix(20).reversed()) { v in
                    LabeledContent(v.place?.displayName ?? L("Unnamed place"), value: Fmt.shortDay(v.start))
                }
            }
        }
        .navigationTitle(person.displayName)
        .task(id: model.changeTick) {
            name = person.displayName
            visits = ((try? await model.reader.visits(in: nil)) ?? []).filter { $0.people.contains(person) }
        }
    }
}
