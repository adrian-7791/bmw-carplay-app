import SwiftUI

let bmwLight = Color(red: 0.43, green: 0.70, blue: 0.89)
let bmwBlue = Color(red: 0.0, green: 0.16, blue: 0.52)
let bmwRed = Color(red: 0.89, green: 0.0, blue: 0.11)

@main
struct BmwApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct MStripe: View {
    var body: some View {
        HStack(spacing: 0) { bmwLight; bmwBlue; bmwRed }.frame(height: 6)
    }
}

struct TempColumn: View {
    let title: String
    let value: Int
    let target: Int
    var text: String { value == -2 ? "n/a" : (value < 0 ? "--" : "\(value)°") }
    var progress: Double { value < 0 ? 0 : min(1, Double(value) / Double(max(target, 1))) }
    var done: Bool { value >= 0 && value >= target }
    var body: some View {
        VStack(spacing: 8) {
            Text(title).font(.footnote.weight(.semibold)).foregroundColor(bmwLight)
            Text(text).font(.system(size: 32, weight: .heavy, design: .rounded))
                .foregroundColor(.white).minimumScaleFactor(0.6)
            ProgressView(value: progress).tint(done ? .green : .orange)
            Text("Țintă \(target)°").font(.caption).foregroundColor(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity).padding(10)
        .background(Color(white: 0.12)).cornerRadius(14)
    }
}

struct WarmView: View {
    @ObservedObject var obd: OBDManager
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    MStripe()
                    Text("Încălzire motor").font(.title2.bold()).foregroundColor(.white)
                    Text(obd.warm ? "Motor cald" : "Se așteaptă temperaturile…")
                        .font(.headline).foregroundColor(obd.warm ? .green : .orange)
                    Text(obd.status).font(.footnote).foregroundColor(.white.opacity(0.6))
                    HStack(spacing: 10) {
                        TempColumn(title: "Ulei", value: obd.oil, target: obd.oilTarget)
                        TempColumn(title: "Apă", value: obd.coolant, target: obd.coolantTarget)
                        TempColumn(title: "Cutie", value: obd.trans, target: obd.transTarget)
                    }
                    Text(obd.displaySpeed < 0 ? "Viteză: --" : "Viteză: \(obd.displaySpeed) km/h")
                        .font(.footnote).foregroundColor(.white.opacity(0.6))
                    VStack(spacing: 4) {
                        Stepper("Țintă ulei: \(obd.oilTarget)°", value: $obd.oilTarget, in: 30...120)
                        Stepper("Țintă apă: \(obd.coolantTarget)°", value: $obd.coolantTarget, in: 30...120)
                        Stepper("Țintă cutie: \(obd.transTarget)°", value: $obd.transTarget, in: 20...100)
                    }.foregroundColor(.white)
                    Button("Pornește Live Activity") { obd.startActivity() }
                        .buttonStyle(.borderedProminent).tint(bmwBlue)
                    Button("Caută din nou adaptorul") { obd.startScan() }
                        .foregroundColor(.white.opacity(0.7))
                }.padding()
            }
        }
    }
}

struct TerminalView: View {
    @ObservedObject var obd: OBDManager
    @State private var cmd = ""
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 10) {
                Text("Terminal OBD").font(.title2.bold()).foregroundColor(.white)
                Toggle("Oprește citirea automată", isOn: Binding(get: { obd.paused }, set: { obd.setPaused($0) }))
                    .foregroundColor(.white)
                HStack {
                    TextField("ex: ATSH6F1", text: $cmd)
                        .textInputAutocapitalization(.characters).autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder)
                    Button("Trimite") { obd.sendRaw(cmd); cmd = "" }.disabled(!obd.paused)
                }
                ScrollView {
                    Text(obd.terminalLog).font(.system(.footnote, design: .monospaced))
                        .foregroundColor(.green).frame(maxWidth: .infinity, alignment: .leading)
                }
                Button("Șterge") { obd.terminalLog = "" }.foregroundColor(.white.opacity(0.7))
            }.padding()
        }
    }
}

struct ArcGauge: View {
    let value: Double
    let maxV: Double
    let big: String
    let unit: String
    let title: String
    let color: Color
    var frac: Double { max(0, min(1, value / maxV)) }
    var body: some View {
        ZStack {
            Circle().trim(from: 0, to: 0.75)
                .stroke(Color(white: 0.2), style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(135))
            Circle().trim(from: 0, to: 0.75 * frac)
                .stroke(color, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(135))
                .animation(.easeOut(duration: 0.4), value: frac)
            VStack(spacing: 2) {
                Text(big).font(.system(size: 54, weight: .heavy, design: .rounded))
                    .foregroundColor(.white).minimumScaleFactor(0.5)
                Text(unit).font(.subheadline).foregroundColor(.white.opacity(0.6))
                Text(title).font(.footnote.weight(.semibold)).foregroundColor(bmwLight)
            }
        }
        .padding(18)
    }
}

struct SportGauge: View {
    let value: Double
    let maxV: Double
    let major: Double
    let minor: Double
    let labelScale: Double
    let redFrom: Double
    let big: String
    let unit: String
    private let needle = Color(red: 1.0, green: 0.35, blue: 0.0)
    private func frac(_ v: Double) -> Double { max(0, min(1, v / maxV)) }

    var body: some View {
        GeometryReader { g in
            let size = min(g.size.width, g.size.height)
            let r = size / 2
            let c = CGPoint(x: g.size.width / 2, y: g.size.height / 2)
            ZStack {
                Circle().fill(Color(white: 0.05)).frame(width: size, height: size)
                Circle().stroke(Color(white: 0.22), lineWidth: 3).frame(width: size, height: size)
                Circle().trim(from: 0.75 * frac(redFrom), to: 0.75)
                    .stroke(bmwRed, lineWidth: 5)
                    .frame(width: size - 18, height: size - 18)
                    .rotationEffect(.degrees(135))
                ForEach(0...Int(maxV / minor), id: \.self) { i in
                    let v = Double(i) * minor
                    let isMajor = v.truncatingRemainder(dividingBy: major) < 0.001
                    Rectangle()
                        .fill(v >= redFrom ? bmwRed : Color.white)
                        .frame(width: isMajor ? 3 : 1.5, height: isMajor ? 15 : 8)
                        .offset(y: -(r - 20))
                        .rotationEffect(.degrees(270 * frac(v) - 135))
                }
                ForEach(0...Int(maxV / major), id: \.self) { i in
                    let v = Double(i) * major
                    let a = (135 + 270 * frac(v)) * Double.pi / 180
                    Text("\(Int(v / labelScale))")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundColor(v >= redFrom ? bmwRed : Color.white)
                        .position(x: c.x + (r - 42) * cos(a), y: c.y + (r - 42) * sin(a))
                }
                Rectangle().fill(needle).frame(width: 3, height: r - 28)
                    .offset(y: -(r - 28) / 2)
                    .rotationEffect(.degrees(270 * frac(value) - 135))
                    .animation(.easeOut(duration: 0.3), value: value)
                Circle().fill(Color(white: 0.15)).frame(width: 26, height: 26)
                Circle().stroke(needle, lineWidth: 2).frame(width: 26, height: 26)
                VStack(spacing: 0) {
                    Text(big).font(.system(size: 40, weight: .heavy, design: .rounded))
                        .foregroundColor(.white).minimumScaleFactor(0.5)
                    Text(unit).font(.footnote.weight(.semibold)).foregroundColor(bmwLight)
                }.offset(y: r * 0.5)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

struct DrivePage: View {
    @ObservedObject var obd: OBDManager
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 10) {
                MStripe()
                SportGauge(value: Double(max(obd.displaySpeed, 0)), maxV: 260, major: 20, minor: 10,
                           labelScale: 1, redFrom: 1000,
                           big: obd.displaySpeed < 0 ? "--" : "\(obd.displaySpeed)", unit: "km/h")
                    .frame(maxWidth: 280)
                SportGauge(value: Double(max(obd.rpm, 0)), maxV: 6000, major: 1000, minor: 500,
                           labelScale: 1000, redFrom: 5000,
                           big: obd.rpm < 0 ? "--" : "\(obd.rpm)", unit: "rpm")
                    .frame(maxWidth: 280)
                Button(obd.useGPS ? "Viteză: GPS (apasă pentru OBD)" : "Viteză: OBD (apasă pentru GPS)") {
                    obd.useGPS.toggle()
                }
                .font(.footnote).foregroundColor(.white.opacity(0.6))
            }
            .padding(.horizontal, 20).padding(.bottom, 34)
        }
    }
}

struct ValueCard: View {
    let title: String
    let value: String
    let unit: String
    let progress: Double
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.footnote.weight(.semibold)).foregroundColor(bmwLight)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value).font(.system(size: 44, weight: .heavy, design: .rounded)).foregroundColor(.white)
                Text(unit).foregroundColor(.white.opacity(0.6))
            }
            ProgressView(value: max(0, min(1, progress))).tint(bmwLight)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
        .background(Color(white: 0.12)).cornerRadius(14)
    }
}

struct ExtraPage: View {
    @ObservedObject var obd: OBDManager
    var volt: String { obd.voltage.map { String(format: "%.1f", $0) } ?? "--" }
    var turbo: String {
        if obd.boostNA { return "n/a" }
        return obd.boost.map { String(format: "%.2f", max(0, $0)) } ?? "--"
    }
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 12) {
                MStripe()
                Text("Baterie și presiuni").font(.title2.bold()).foregroundColor(.white)
                ValueCard(title: "Tensiune baterie", value: volt, unit: "V",
                          progress: ((obd.voltage ?? 10) - 10) / 5)
                ValueCard(title: "Presiune ulei", value: "n/a", unit: "bar", progress: 0)
                ValueCard(title: "Presiune turbo (boost)", value: turbo, unit: "bar",
                          progress: max(0, obd.boost ?? 0) / 2)
                Text("Presiunea uleiului nu e o valoare standard OBD. O căutăm din tabul Terminal.")
                    .font(.footnote).foregroundColor(.white.opacity(0.5)).multilineTextAlignment(.center)
                Spacer()
            }
            .padding().padding(.bottom, 30)
        }
    }
}

struct ContentView: View {
    @StateObject private var obd = OBDManager()
    var body: some View {
        TabView {
            TabView {
                DrivePage(obd: obd)
                WarmView(obd: obd).padding(.bottom, 30)
                ExtraPage(obd: obd)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .tabItem { Label("Cadrane", systemImage: "gauge") }
            TerminalView(obd: obd).tabItem { Label("Terminal", systemImage: "terminal") }
        }.preferredColorScheme(.dark)
    }
}
