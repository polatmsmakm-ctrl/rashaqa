import CoreLocation
import MapKit
import SwiftUI

/// One point of a walk's route.
struct WalkPoint: Codable, Equatable {
    var lat: Double
    var lon: Double
    /// Seconds since 1970.
    var t: TimeInterval
    var alt: Double? = nil

    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
    var location: CLLocation { CLLocation(latitude: lat, longitude: lon) }
}

/// One kilometre of a recorded route.
struct WalkSplit: Identifiable {
    let km: Int
    let seconds: TimeInterval
    /// The last part, shorter than a kilometre.
    let metres: Double
    let climb: Double
    var id: Int { km }

    var kmh: Double? { seconds > 0 ? metres / seconds * 3.6 : nil }
}

enum WalkRouteMath {
    static func length(_ points: [WalkPoint]) -> Double {
        guard points.count >= 2 else { return 0 }
        var total = 0.0
        for i in 1..<points.count {
            total += points[i].location.distance(from: points[i - 1].location)
        }
        return total
    }

    /// Kilometre by kilometre: time and climb (a last, shorter part included when 100 m or more).
    /// Rests are left out: a gap of more than 2 minutes between two points does not count.
    static func splits(_ points: [WalkPoint]) -> [WalkSplit] {
        guard points.count >= 2 else { return [] }
        var out: [WalkSplit] = []
        var metres = 0.0
        var secs = 0.0
        var climb = 0.0
        for i in 1..<points.count {
            let a = points[i - 1]
            let b = points[i]
            let d = b.location.distance(from: a.location)
            let dt = b.t - a.t
            metres += d
            if dt > 0 && dt < 120 { secs += dt }
            if let x = a.alt, let y = b.alt, y > x { climb += y - x }
            if metres >= 1000 {
                out.append(WalkSplit(km: out.count + 1, seconds: secs, metres: metres, climb: climb))
                metres = 0
                secs = 0
                climb = 0
            }
        }
        if metres >= 100 {
            out.append(WalkSplit(km: out.count + 1, seconds: secs, metres: metres, climb: climb))
        }
        return out
    }

    static func climb(_ points: [WalkPoint]) -> (up: Double, down: Double) {
        var up = 0.0
        var down = 0.0
        guard points.count >= 2 else { return (0, 0) }
        for i in 1..<points.count {
            guard let x = points[i - 1].alt, let y = points[i].alt else { continue }
            if y > x { up += y - x } else { down += x - y }
        }
        return (up, down)
    }

    /// A made-up loop for the screenshots, around a park in Kuwait City.
    static func demo(start: Date, minutes: Double = 34) -> [WalkPoint] {
        let centre = (lat: 29.3685, lon: 47.9790)
        var out: [WalkPoint] = []
        let n = 140
        for i in 0...n {
            let a = Double(i) / Double(n) * 2 * Double.pi
            let r = 0.0042 + 0.0008 * sin(a * 3)
            let lat = centre.lat + r * sin(a)
            let lon = centre.lon + r * 1.25 * cos(a)
            let t = start.timeIntervalSince1970 + Double(i) / Double(n) * minutes * 60
            out.append(WalkPoint(lat: lat, lon: lon, t: t, alt: 12 + 4 * sin(a * 2)))
        }
        return out
    }
}

/// Records the route of a «مشي حر» walk with GPS, in the background too (the blue pill shows),
/// and keeps it in a file so closing the app loses nothing.
final class WalkRouteRecorder: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = WalkRouteRecorder()

    @Published private(set) var points: [WalkPoint] = []
    @Published private(set) var denied = false

    private let manager = CLLocationManager()
    private var wanted = false
    private var running = false

    private var file: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("walk-route.json")
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 5
        manager.activityType = .fitness
        manager.pausesLocationUpdatesAutomatically = false
    }

    private static func wantsRoute(_ plan: WalkPlan) -> Bool { plan.route && plan.mode == .free }

    func start(plan: WalkPlan) {
        points = []
        try? FileManager.default.removeItem(at: file)
        guard WalkRouteRecorder.wantsRoute(plan) else { return }
        wanted = true
        begin()
    }

    func resume(plan: WalkPlan) {
        guard WalkRouteRecorder.wantsRoute(plan) else { return }
        if points.isEmpty, let data = try? Data(contentsOf: file),
           let saved = try? JSONDecoder().decode([WalkPoint].self, from: data) {
            points = saved
        }
        wanted = true
        begin()
    }

    func pause() {
        wanted = false
        end()
        save()
    }

    /// Ends the recording and hands over the route.
    func stop() -> [WalkPoint] {
        wanted = false
        end()
        let out = points
        points = []
        try? FileManager.default.removeItem(at: file)
        return out
    }

    private func begin() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            denied = true
        default:
            denied = false
            guard !running else { return }
            let modes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] ?? []
            if modes.contains("location") {
                manager.allowsBackgroundLocationUpdates = true
                manager.showsBackgroundLocationIndicator = true
            }
            manager.startUpdatingLocation()
            running = true
        }
    }

    private func end() {
        guard running else { return }
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        running = false
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(points) else { return }
        try? data.write(to: file, options: .atomic)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if wanted { begin() }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard wanted else { return }
        var added = false
        for l in locations where l.horizontalAccuracy >= 0 && l.horizontalAccuracy <= 30 {
            if let last = points.last, l.distance(from: last.location) < 3 { continue }
            let alt: Double? = l.verticalAccuracy >= 0 && l.verticalAccuracy <= 20 ? l.altitude : nil
            points.append(WalkPoint(lat: l.coordinate.latitude, lon: l.coordinate.longitude,
                                    t: l.timestamp.timeIntervalSince1970, alt: alt))
            added = true
        }
        if added && points.count % 15 == 0 { save() }
    }
}

// MARK: - The map

/// The route as a line on a map, with a start and an end mark.
struct WalkRouteMap: UIViewRepresentable {
    let points: [WalkPoint]
    var interactive = true

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.isScrollEnabled = interactive
        map.isZoomEnabled = interactive
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.showsCompass = false
        map.pointOfInterestFilter = .excludingAll
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        map.removeOverlays(map.overlays)
        map.removeAnnotations(map.annotations)
        let coords = points.map { $0.coordinate }
        guard coords.count >= 2 else { return }
        let line = MKPolyline(coordinates: coords, count: coords.count)
        map.addOverlay(line)
        let a = MKPointAnnotation()
        a.coordinate = coords[0]
        a.title = "البداية"
        let b = MKPointAnnotation()
        b.coordinate = coords[coords.count - 1]
        b.title = "النهاية"
        map.addAnnotations([a, b])
        map.setVisibleMapRect(line.boundingMapRect, edgePadding: UIEdgeInsets(top: 30, left: 30, bottom: 30, right: 30),
                              animated: false)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, MKMapViewDelegate {
        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let line = overlay as? MKPolyline else { return MKOverlayRenderer(overlay: overlay) }
            let r = MKPolylineRenderer(polyline: line)
            r.strokeColor = UIColor(hex: 0xD6406E)
            r.lineWidth = 5
            r.lineCap = .round
            r.lineJoin = .round
            return r
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            let v = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: "walk")
            let name: String? = annotation.title ?? nil
            let start = name == "البداية"
            v.markerTintColor = start ? UIColor(hex: 0x1F9D55) : UIColor(hex: 0xD6406E)
            v.glyphImage = UIImage(systemName: start ? "figure.walk" : "flag.checkered")
            v.displayPriority = .required
            return v
        }
    }
}
