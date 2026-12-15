import WidgetKit
import SwiftUI

struct BmwEntry: TimelineEntry { let date: Date }

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> BmwEntry { BmwEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (BmwEntry) -> Void) { completion(BmwEntry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<BmwEntry>) -> Void) {
        let next = Calendar.current.date(byAdding: .hour, value: 1, to: .now)!
        completion(Timeline(entries: [BmwEntry(date: .now)], policy: .after(next)))
    }
}

let mLight = Color(red: 0.43, green: 0.70, blue: 0.89)
let mBlue = Color(red: 0.0, green: 0.16, blue: 0.52)
let mRed = Color(red: 0.89, green: 0.0, blue: 0.11)

struct Stripe: View {
    var body: some View {
        HStack(spacing: 0) { mLight; mBlue; mRed }.frame(height: 5).clipShape(Capsule())
    }
}

struct Slot: View {
    let label: String
    var body: some View {
        VStack(spacing: 2) {
            Text("--").font(.system(size: 22, weight: .bold, design: .rounded)).foregroundColor(.white)
            Text(label).font(.system(size: 10, weight: .semibold)).foregroundColor(mLight)
        }.frame(maxWidth: .infinity)
    }
}

struct BmwView: View {
    @Environment(\.widgetFamily) var family
    let entry: BmwEntry
    var body: some View {
        VStack(spacing: 6) {
            Stripe()
            HStack {
                Text("BMW").font(.system(size: 14, weight: .black)).foregroundColor(.white)
                Spacer()
                Text(entry.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                    .font(.system(size: 12, weight: .semibold)).foregroundColor(.white.opacity(0.7))
            }
            Text(entry.date, style: .time)
                .font(.system(size: family == .systemSmall ? 34 : 44, weight: .heavy, design: .rounded))
                .foregroundColor(.white).minimumScaleFactor(0.6)
            if family != .systemSmall {
                HStack { Slot(label: "km/h"); Slot(label: "°C apă"); Slot(label: "°C ulei") }
            }
        }
        .padding(8)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(white: 0.16), Color(white: 0.03)], startPoint: .top, endPoint: .bottom)
        }
    }
}

struct BmwWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BmwWidget", provider: Provider()) { BmwView(entry: $0) }
            .configurationDisplayName("BMW M")
            .description("Ceas și date în stil BMW M.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

func fmt(_ v: Int) -> String { v == -2 ? "n/a" : (v < 0 ? "--" : "\(v)°") }

struct LiveCol: View {
    let title: String
    let value: Int
    let target: Int
    var progress: Double { value < 0 ? 0 : min(1, Double(value) / Double(max(target, 1))) }
    var body: some View {
        VStack(spacing: 3) {
            Text(fmt(value)).font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundColor(.white)
            ProgressView(value: progress).tint(value >= 0 && value >= target ? .green : .orange)
            Text("\(title) · \(target)°").font(.system(size: 10, weight: .semibold)).foregroundColor(mLight)
        }.frame(maxWidth: .infinity)
    }
}

struct LiveRow: View {
    let state: OBDAttributes.ContentState
    var body: some View {
        HStack(spacing: 10) {
            LiveCol(title: "ulei", value: state.oil, target: state.oilTarget)
            LiveCol(title: "apă", value: state.coolant, target: state.coolantTarget)
            LiveCol(title: "cutie", value: state.trans, target: state.transTarget)
        }
    }
}

struct BmwLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: OBDAttributes.self) { context in
            VStack(spacing: 6) { Stripe(); LiveRow(state: context.state) }
                .padding(12).activityBackgroundTint(.black)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) { LiveRow(state: context.state) }
            } compactLeading: {
                Text(fmt(context.state.oil)).foregroundColor(.white)
            } compactTrailing: {
                Text(fmt(context.state.coolant)).foregroundColor(mLight)
            } minimal: {
                Text("M").foregroundColor(mRed)
            }
        }
    }
}

@main
struct BmwBundle: WidgetBundle {
    var body: some Widget {
        BmwWidget()
        BmwLiveActivity()
    }
}
