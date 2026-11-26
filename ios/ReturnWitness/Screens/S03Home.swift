import ReturnWitnessLogic
import SwiftUI

struct HomeScreen: SwiftUI.View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  let workspace: Workspace

  var body: some SwiftUI.View {
    #if DEBUG
    if ShellTestScenario.launched == .tabLayout { layoutForm } else { screen.id(nav.rental) }
    #else
    screen.id(nav.rental)
    #endif
  }

  #if DEBUG
  /// The kit's 320 point layout test form in place of the desk.
  private var layoutForm: some SwiftUI.View {
    ScrollView {
      VStack(alignment: .leading, spacing: T.gap) {
        Text(workspace.name).font(T.title).foregroundStyle(T.p.text).accessibilityAddTraits(.isHeader)
        TabLayoutForm()
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding([.horizontal, .bottom], T.edge)
      // The tab shell provides the first part of the top inset.
      .padding(.top, T.edge - T.gap)
    }
    .scrollDismissesKeyboard(.never)
    .accessibilityIdentifier("test.tabs.form")
  }
  #endif

  @ViewBuilder private var screen: some SwiftUI.View {
    switch nav.rental {
    case .desk: DeskScreen(workspace: workspace)
    case .kits: KitsScreen()
    case let .kit(id):
      if let id, let kit = app.currentKits.first(where: { $0.id == id }) {
        KitScreen(kit: kit)
      } else if id == nil {
        KitScreen(kit: nil)
      } else {
        unavailable
      }
    case let .out(id): rental(id) { CaptureScreen(view: $0, phase: .out) }
    case let .back(id): rental(id) { CaptureScreen(view: $0, phase: .back) }
    case let .typeBack(id, part, angle):
      rental(id) { CaptureScreen(view: $0, phase: .back, typing: true, typedPart: part, typedAngle: angle) }
    case let .pair(id): rental(id) { PairScreen(view: $0) }
    case let .missing(id): rental(id) { MissingScreen(view: $0) }
    case let .marks(id): rental(id) { MarksScreen(view: $0) }
    case let .sign(id): rental(id) { SignScreen(view: $0).id($0.rental.state) }
    case let .packet(id): rental(id) { PacketScreen(view: $0) }
    case .history: HistoryScreen()
    }
  }

  @ViewBuilder private func rental<Content: SwiftUI.View>(
    _ id: String, @ViewBuilder content: (RentalView) -> Content
  ) -> some SwiftUI.View {
    if let view = app.rentalView(id) { content(view) } else { unavailable }
  }

  private var unavailable: some SwiftUI.View {
    ScreenFrame(title: S.t("home.title")) {
      ErrorLine(text: S.t("err.load"))
      RentalButton(key: "common.back") { nav.rental = .desk }
    }
  }
}

struct DeskScreen: SwiftUI.View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  let workspace: Workspace
  @State private var adding = false
  @State private var kitID = ""
  @State private var due = Date.now
  @State private var failed = false

  var body: some SwiftUI.View {
    let now = Dates.stamp()
    let rentals = app.rentals
    let kits = app.currentKits
    let kit = kits.first { $0.id == kitID } ?? kits.first
    ScreenFrame(title: workspace.name) {
      SectionTitle(S.t("desk.title")).accessibilityIdentifier("desk.title")
      if rentals.isEmpty { Text(S.t("desk.empty")).font(T.body) }
      if adding {
        CardBox {
          VStack(alignment: .leading, spacing: T.gap) {
            FieldBox(label: S.t("rental.kit")) {
              KitMenu(label: S.t("rental.kit"), kits: kits, selection: Binding(get: { kit?.id ?? "" }, set: { kitID = $0 }))
            }
            FieldBox(label: S.t("rental.due_at")) {
              DatePicker(S.t("rental.due_at"), selection: $due, displayedComponents: .date).labelsHidden()
                .accessibilityLabel(S.t("rental.due_at"))
            }
            RentalButton(key: "rental.open", main: true) {
              if let kit, let id = app.openRental(kit.id, due: due) { nav.rental = .out(id) } else { failed = true }
            }
            .disabled(kit == nil)
            RentalButton(key: "common.cancel") { adding = false; failed = false }
            if failed { ErrorLine(text: S.t("err.save")) }
          }
        }
      }
      RentalButton(key: "desk.new_rental", main: true) {
        if kits.isEmpty { nav.rental = .kit(nil) } else { adding = true }
      }
      RentalButtonRow {
        RentalButton(key: "kits.title", id: "desk.kits") { nav.rental = .kits }
        RentalButton(key: "history.title", id: "desk.history") { nav.rental = .history }
      }
      group("out", rows: rentals.filter { $0.state == .out && $0.dueAt >= now })
      group("due_back", rows: rentals.filter { $0.state == .back || $0.state == .out && $0.dueAt < now })
      group("closed", rows: app.closedRentals)
    }
    .foregroundStyle(T.p.text)
  }

  private func group(_ key: String, rows: [Rental]) -> some SwiftUI.View {
    CardBox {
      VStack(alignment: .leading, spacing: T.gap) {
        SectionTitle(S.t("desk.\(key)"))
        if rows.isEmpty { Text(S.t("desk.\(key)_empty")).font(T.body) }
        ForEach(rows, id: \.id) { rental in
          let kit = kitForRental(app.allKits, rental: rental)
          Button {
            nav.rental = rental.route
          } label: {
            VStack(alignment: .leading, spacing: T.space.tight) {
              Text(kit?.name ?? S.t("rental.kit")).font(T.bodyBold)
              Text("\(S.t("rental.out_at")) \(Dates.saved(rental.outAt))").font(T.small)
              Text("\(S.t("rental.due_at")) \(Dates.saved(rental.dueAt))").font(T.small)
            }
            .frame(maxWidth: .infinity, minHeight: T.size.touch, alignment: .leading)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .disabled(kit == nil)
        }
      }
    }
  }
}

extension Rental {
  var route: Nav.RentalRoute {
    switch state {
    case .out: .out(id)
    case .back: .back(id)
    case .closed: .packet(id)
    }
  }
}
