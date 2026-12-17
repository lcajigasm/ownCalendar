// SPDX-License-Identifier: MPL-2.0
import Domain
import MapKit
import Providers
import SwiftUI

struct LocationPanel: View {
  @Binding var row: Item
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  @LocalState var input: String
  @LocalState var results: [MKMapItem] = []
  @LocalState var latitude = 0.0
  @LocalState var longitude = 0.0
  @LocalState var selected = false
  @LocalState var camera = MapCameraPosition.automatic
  @LocalState var source = ""
  @LocalState var traffic = false
  @LocalState var mode = "Coche"
  @LocalState var issue = ""
  @LocalState var forecast: Forecast?
  @LocalState var stamp: Date?
  @AppStorage("weatherEnabled") var weather = false
  @LocalState var searchEnabled = false
  @AppStorage("favoriteAddresses") var favorites = ""
  @LocalState var origin = 0
  var point: CLLocationCoordinate2D {
    CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text("Lugar y viaje").font(.title)
        Text(
          "Al buscar se comunica el texto a Mapas de Apple. Para calcular una ruta también se envían el origen, el destino y la hora."
        ).foregroundStyle(.secondary)
        HStack {
          TextField("Dirección", text: $input).onSubmit { Task { await search(input) } }
          Button("Buscar") { Task { await search(input) } }
          Menu("Favoritos") {
            ForEach(favorites.split(separator: "\n").map(String.init), id: \.self) { name in
              Button(name) {
                input = name
                Task { await search(name) }
              }
            }
            Button("Añadir dirección") {
              favorites = Array(Set(favorites.split(separator: "\n").map(String.init) + [input]))
                .sorted().joined(separator: "\n")
            }
            Button("Borrar favoritos") { favorites = "" }
          }
        }
        Toggle("Autocompletar con Mapas", isOn: $searchEnabled)
        ForEach(results.prefix(4), id: \.self) { item in
          Button(item.name ?? "Lugar") {
            input = item.name ?? input
            searchEnabled = false
            setPoint(item.placemark.coordinate)
            results = []
          }
        }
        HStack {
          TextField("Latitud", value: $latitude, format: .number)
          TextField("Longitud", value: $longitude, format: .number)
          Button("Situar") { setPoint(point) }
        }
        if selected {
          Map(position: $camera) { Marker(input, coordinate: point) }.frame(height: 175)
          HStack {
            Picker("Desde", selection: $origin) {
              Text("Dirección").tag(0)
              Text("Cita previa").tag(1)
              Text("Ubicación actual").tag(2)
            }
            if origin == 0 { TextField("Origen", text: $source) }
            Picker("Ruta", selection: $mode) {
              ForEach(["Coche", "A pie", "Transporte"], id: \.self) { Text($0) }
            }
          }
          HStack {
            Button("Calcular viaje") { Task { await travel(open: false) } }
            Button("Abrir ruta") { Task { await travel(open: true) } }
            Text("\(row.travel) min")
          }
          Toggle("Actualizar viaje desde la ubicación actual cada 5 min con Mapas", isOn: $traffic)
          Text(
            "Durante las 3 horas anteriores, con la app abierta. Mapas recibirá la ubicación actual, destino y hora. La duración manual sirve de respaldo."
          ).font(.caption)
          Toggle("Permitir consultar Open-Meteo con las coordenadas", isOn: $weather)
          HStack {
            Button("Consultar previsión") { Task { await loadWeather() } }.disabled(!weather)
            if let stamp { Text("Caché " + stamp.formatted()) }
            Link("Datos de Open-Meteo", destination: URL(string: "https://open-meteo.com/")!)
          }
          Button("Borrar caché meteorológica") {
            for key in UserDefaults.standard.dictionaryRepresentation().keys
            where key.hasPrefix("forecast/") { UserDefaults.standard.removeObject(forKey: key) }
            stamp = nil
            forecast = nil
          }
          if let forecast {
            ForEach(forecast.daily.time.indices, id: \.self) { i in
              Text(forecast.description(i)).font(.callout.monospacedDigit())
            }
            Text("Fase lunar aproximada · Horas locales del destino").font(.caption)
          }
        }
        Text(issue).foregroundStyle(.orange)
        HStack {
          Button("Cancelar") { dismiss() }
          Spacer()
          Button("Usar lugar") {
            row.local.route =
              traffic ? RoutePlan(latitude: latitude, longitude: longitude, mode: mode) : nil
            row.place = input
            row.latitude = latitude
            row.longitude = longitude
            dismiss()
          }.disabled(!selected || !CLLocationCoordinate2DIsValid(point))
        }
      }.padding(24)
    }.frame(width: 610, height: 590)
      .onAppear {
        if let route = row.activeRoute {
          traffic = true
          mode = route.mode
        }
        if let lat = row.latitude, let lon = row.longitude {
          setPoint(.init(latitude: lat, longitude: lon))
        }
      }
      .task(id: input) {
        guard searchEnabled, input.count >= 3 else { return }
        do {
          try await Task.sleep(for: .milliseconds(500))
          await search(input)
        } catch {}
      }
  }
  func setPoint(_ location: CLLocationCoordinate2D) {
    guard CLLocationCoordinate2DIsValid(location) else {
      issue = "Coordenadas incorrectas"
      return
    }
    latitude = location.latitude
    longitude = location.longitude
    selected = true
    camera = .region(.init(center: location, latitudinalMeters: 1200, longitudinalMeters: 1200))
    forecast = nil
    stamp = nil
    if let data = UserDefaults.standard.data(forKey: cacheKey) {
      forecast = try? JSONDecoder().decode(Forecast.self, from: data)
      stamp = UserDefaults.standard.object(forKey: cacheKey + ".time") as? Date
    }
  }
  var cacheKey: String { "forecast/\(latitude)/\(longitude)" }
  func lookup(_ address: String) async throws -> [MKMapItem] {
    let request = MKLocalSearch.Request()
    request.naturalLanguageQuery = address
    return try await MKLocalSearch(request: request).start().mapItems
  }
  func search(_ address: String) async {
    do {
      let items = try await lookup(address)
      guard !Task.isCancelled, address == input else { return }
      results = items
      issue = ""
    } catch { issue = error.localizedDescription }
  }
  func travel(open: Bool) async {
    do {
      let request = MKDirections.Request()
      if origin == 2 {
        request.source = MKMapItem.forCurrentLocation()
      } else {
        let previous = state.rows(row.start.addingTimeInterval(-86400)..<row.start).last {
          $0.end <= row.start && !$0.place.isEmpty && $0.id != row.id
        }
        let address = origin == 1 ? previous?.place ?? "" : source
        guard !address.isEmpty, let place = try await lookup(address).first else {
          throw Failure("No se encontró el origen")
        }
        request.source = place
      }
      let destination = MKMapItem(placemark: MKPlacemark(coordinate: point))
      destination.name = input
      request.destination = destination
      request.arrivalDate = row.start
      request.transportType = mode == "Coche" ? .automobile : mode == "A pie" ? .walking : .transit
      if open, let start = request.source {
        MKMapItem.openMaps(
          with: [start, destination],
          launchOptions: [
            MKLaunchOptionsDirectionsModeKey: mode == "Coche"
              ? MKLaunchOptionsDirectionsModeDriving
              : mode == "A pie"
                ? MKLaunchOptionsDirectionsModeWalking : MKLaunchOptionsDirectionsModeTransit
          ])
        return
      }
      let eta = try await MKDirections(request: request).calculateETA()
      row.travel = min(1440, Int(ceil(eta.expectedTravelTime / 60)))
      issue = ""
    } catch { issue = error.localizedDescription }
  }
  func loadWeather() async {
    guard weather, CLLocationCoordinate2DIsValid(point) else { return }
    do {
      let key = cacheKey
      guard
        let url = URL(
          string:
            "https://api.open-meteo.com/v1/forecast?latitude=\(latitude)&longitude=\(longitude)&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max,sunrise,sunset&timezone=auto"
        )
      else { return }
      let (data, response) = try await URLSession.shared.data(from: url)
      guard weather, key == cacheKey, (response as? HTTPURLResponse)?.statusCode == 200 else {
        return
      }
      forecast = try JSONDecoder().decode(Forecast.self, from: data)
      stamp = Date()
      UserDefaults.standard.set(data, forKey: key)
      UserDefaults.standard.set(stamp, forKey: key + ".time")
      issue = ""
    } catch { issue = error.localizedDescription }
  }
}

extension AgendaState {
  func refreshTravel() async {
    let now = Date()
    guard !smoke, !recovering, !refreshingTravel, now >= nextTravel else { return }
    nextTravel = now.addingTimeInterval(300)
    refreshingTravel = true
    defer { refreshingTravel = false }
    let range = now..<now.addingTimeInterval(10800)
    let upcoming = agenda.items.filter { $0.activeRoute != nil }.flatMap {
      $0.displayed(in: .current).occurrences(range)
    }.filter { $0.start > now }.sorted { $0.start < $1.start }
    let keys = Set(upcoming.map(\.key))
    var updated = estimates.filter { keys.contains($0.key) }
    for row in upcoming.prefix(6) {
      guard let route = row.activeRoute,
        agenda.items.contains(where: { $0.id == row.id && $0.activeRoute == route })
      else { continue }
      let request = MKDirections.Request()
      request.source = MKMapItem.forCurrentLocation()
      request.destination = MKMapItem(
        placemark: MKPlacemark(
          coordinate: .init(latitude: route.latitude, longitude: route.longitude)))
      request.transportType =
        route.mode == "Coche" ? .automobile : route.mode == "A pie" ? .walking : .transit
      request.arrivalDate = row.start
      do {
        let eta = try await MKDirections(request: request).calculateETA()
        guard eta.expectedTravelTime.isFinite, (0...86400).contains(eta.expectedTravelTime) else {
          continue
        }
        updated[row.key] = RouteEstimate(
          plan: route, minutes: Int(ceil(eta.expectedTravelTime / 60)), date: Date()
        ).comparing(estimates[row.key], for: row)
      } catch {
        updated[row.key] = nil
      }
    }
    if updated != estimates {
      estimates = updated
      schedule()
    }
  }
}
