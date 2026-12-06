import Domain
import MapKit
import SolaKit
import SwiftUI

/// Visit actions (CUJ 3, CUJ 5): rename the place, change times or place, merge with a neighbour,
/// tag people, mark a friend's place. There is no delete in v1.
struct VisitDetailView: View {
    let model: AppModel
    let visitID: UUID
    @State private var visit: VisitItem?
    @State private var neighbours: (previous: VisitItem?, next: VisitItem?) = (nil, nil)
    @State private var start = Date()
    @State private var end = Date()
    @State private var placeName = ""
    @State private var showContacts = false
    @State private var showPlaces = false
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            if let visit {
                Section {
                    Map(initialPosition: .region(MKCoordinateRegion(center: visit.centre.cl, latitudinalMeters: 600,
                                                                     longitudinalMeters: 600))) {
                        Marker(visit.place?.displayName ?? "", coordinate: visit.centre.cl).tint(Sola.brand)
                    }
                    .frame(height: 180).listRowInsets(EdgeInsets())
                }
                placeSection(visit)
                timeSection(visit)
                peopleSection(visit)
                mergeSection
            } else {
                ProgressView()
            }
        }
        .navigationTitle(visit?.place?.displayName ?? L("Visit"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: model.changeTick) { await load() }
        .sheet(isPresented: $showContacts) {
            ContactPickerView { name, identifier in
                showContacts = false
                guard let name else { return }
                Task { await tag(name: name, contactID: identifier) }
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showPlaces) {
            if let visit { PlaceChooser(model: model, near: visit.centre) { choose($0) } }
        }
        .alert(L("Couldn't save"), isPresented: .constant(error != nil)) {
            Button(L("OK")) { error = nil }
        } message: { Text(error ?? "") }
    }

    @ViewBuilder func placeSection(_ visit: VisitItem) -> some View {
        Section(L("Place")) {
            if let place = visit.place {
                TextField(L("Name"), text: $placeName, prompt: Text(place.systemName ?? L("Unnamed place")))
                    .onSubmit { rename(place) }
                if let sub = place.subtitle { LabeledContent(L("City"), value: sub) }
                if place.systemName != nil, place.userName != nil {
                    LabeledContent(L("Apple Maps name"), value: place.systemName ?? "")
                }
            }
            Button(L("Change place…")) { showPlaces = true }
        }
    }

    @ViewBuilder func timeSection(_ visit: VisitItem) -> some View {
        Section(L("Time")) {
            DatePicker(L("Arrived"), selection: $start)
            if visit.end != nil {
                DatePicker(L("Left"), selection: $end, in: start...)
            } else {
                LabeledContent(L("Left"), value: L("Still here"))
            }
            if start != visit.start || (visit.end != nil && end != visit.end) {
                Button(L("Save times")) {
                    save { try await model.writer.setVisitTimes(visit.id, start: start, end: visit.end == nil ? nil : end) }
                }
            }
        }
    }

    @ViewBuilder func peopleSection(_ visit: VisitItem) -> some View {
        Section {
            ForEach(visit.people) { person in
                VStack(alignment: .leading) {
                    HStack {
                        Label(person.displayName, systemImage: "person.crop.circle")
                        Spacer()
                        Button(L("Remove")) {
                            save { try await model.writer.untag(visit: visit.id, person: person.id) }
                        }
                        .buttonStyle(.borderless).foregroundStyle(.red)
                    }
                    if let place = visit.place {
                        Toggle(L("Mark as %@'s place", person.displayName), isOn: Binding(
                            get: { place.residents.contains(person) },
                            set: { on in
                                save { try await model.writer.setFriendPlace(place: place.id, person: person.id, isFriendPlace: on) }
                            }))
                        .font(.footnote)
                    }
                }
            }
            Button { showContacts = true } label: { Label(L("Add person…"), systemImage: "person.badge.plus") }
        } header: {
            Text(L("People"))
        } footer: {
            Text(L("People are picked from Contacts. Sola Path keeps only the name."))
        }
    }

    @ViewBuilder var mergeSection: some View {
        Section {
            if let previous = neighbours.previous {
                Button(L("Merge with previous visit (%@)", previous.place?.displayName ?? L("Unnamed place"))) {
                    merge(with: previous)
                }
            }
            if let next = neighbours.next {
                Button(L("Merge with next visit (%@)", next.place?.displayName ?? L("Unnamed place"))) {
                    merge(with: next)
                }
            }
        } footer: {
            Text(L("Merging joins two visits into one, for example when the phone split one stay. A visit that didn't happen can be merged into its neighbour."))
        }
    }

    private func load() async {
        visit = try? await model.reader.visit(visitID)
        neighbours = (try? await model.reader.neighbours(of: visitID)) ?? (nil, nil)
        if let visit {
            start = visit.start
            end = visit.end ?? Date()
            placeName = visit.place?.userName ?? ""
        }
    }

    private func save(_ op: @escaping @Sendable () async throws -> Void) {
        Task {
            do { try await op() } catch { self.error = "\(error)" }
        }
    }

    private func rename(_ place: PlaceInfo) {
        let name = placeName
        save { try await model.writer.renamePlace(place.id, name: name) }
    }

    private func choose(_ placeID: UUID) {
        showPlaces = false
        let id = visitID
        save { try await model.writer.setVisitPlace(id, placeID: placeID) }
    }

    private func merge(with other: VisitItem) {
        guard let visit else { return }
        let mine = visit.range(now: Date()), theirs = other.range(now: Date())
        save { try await model.writer.mergeVisit(visit.id, with: other.id, effective: (mine, theirs)) }
        if other.start < visit.start { dismiss() }
    }

    private func tag(name: String, contactID: String?) async {
        do {
            var person = try await model.writer.createPerson(name: name, contactIdentifier: contactID)
            // After a restore, a person with this name may exist without a link to this phone's contact.
            if let existing = try await model.writer.unlinkedPerson(named: name), existing.id != person.id {
                person = existing
                if let contactID { try await model.writer.linkPerson(existing.id, contactIdentifier: contactID) }
            }
            try await model.writer.tag(visit: visitID, person: person.id)
        } catch {
            self.error = "\(error)"
        }
    }
}

/// Places near a coordinate, nearest first.
struct PlaceChooser: View {
    let model: AppModel
    let near: Coordinate
    var onChoose: (UUID) -> Void
    @State private var places: [PlaceInfo] = []
    @State private var search = ""

    var body: some View {
        NavigationStack {
            List(filtered) { place in
                Button { onChoose(place.id) } label: {
                    VStack(alignment: .leading) {
                        Text(place.displayName)
                        Text(Fmt.distance(place.centre.distance(to: near))).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .searchable(text: $search)
            .navigationTitle(L("Choose place"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .task {
            places = ((try? await model.reader.places()) ?? []).sorted {
                $0.centre.distance(to: near) < $1.centre.distance(to: near)
            }
        }
    }

    var filtered: [PlaceInfo] {
        search.isEmpty ? Array(places.prefix(50))
            : places.filter { $0.displayName.localizedCaseInsensitiveContains(search) }
    }
}
