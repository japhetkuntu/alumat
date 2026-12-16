import SwiftUI
import WidgetKit

/// What the app last saved for the widget. See lib/core/home_widget/home_widget.dart.
struct MemberCard: Decodable {
  struct Event: Decodable {
    let title: String
    let at: Double
    var date: Date { Date(timeIntervalSince1970: at / 1000) }
  }

  let community: String
  var color: String?
  var name: String?
  var number: String?
  var status: String?
  var event: Event?

  static func load() -> MemberCard? {
    guard
      let json = UserDefaults(suiteName: "group.com.alumunion.app")?.string(forKey: "home_widget"),
      let data = json.data(using: .utf8)
    else { return nil }
    return try? JSONDecoder().decode(MemberCard.self, from: data)
  }
}

struct Entry: TimelineEntry {
  let date: Date
  let card: MemberCard?
}

struct Provider: TimelineProvider {
  static let sample = MemberCard(
    community: "Your community", color: nil, name: "Ama Mensah", number: "M-0042",
    status: "Active member",
    event: .init(title: "Homecoming dinner", at: (Date().timeIntervalSince1970 + 86400 * 6) * 1000))

  func placeholder(in context: Context) -> Entry { Entry(date: .now, card: Self.sample) }

  func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
    completion(Entry(date: .now, card: MemberCard.load() ?? (context.isPreview ? Self.sample : nil)))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
    let card = MemberCard.load()
    var entries = [Entry(date: .now, card: card)]
    // Redraw once the event has started, so it leaves the widget without the app being opened.
    if let at = card?.event?.date, at > .now { entries.append(Entry(date: at, card: card)) }
    completion(Timeline(entries: entries, policy: .never))
  }
}

private func rgb(_ hex: String?) -> (Double, Double, Double) {
  var text = (hex ?? "").trimmingCharacters(in: .whitespaces)
  if text.hasPrefix("#") { text.removeFirst() }
  guard text.count == 6, let value = Int(text, radix: 16) else {
    return (0x25 / 255.0, 0x63 / 255.0, 0xEB / 255.0)
  }
  return (Double(value >> 16 & 0xFF) / 255, Double(value >> 8 & 0xFF) / 255, Double(value & 0xFF) / 255)
}

struct MemberWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: Entry

  var body: some View {
    let (r, g, b) = rgb(entry.card?.color)
    let ink: Color = 0.299 * r + 0.587 * g + 0.114 * b > 0.65 ? Color(white: 0.1) : .white
    content
      .foregroundStyle(ink)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .containerBackground(Color(red: r, green: g, blue: b), for: .widget)
  }

  @ViewBuilder private var content: some View {
    if let card = entry.card {
      let event = card.event.flatMap { $0.date > entry.date ? $0 : nil }
      if family == .systemMedium {
        HStack(alignment: .top, spacing: 14) {
          member(card).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          eventBlock(event).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
      } else {
        member(card)
      }
    } else {
      VStack(alignment: .leading, spacing: 4) {
        Image(systemName: "person.2.fill").font(.title2)
        Spacer(minLength: 0)
        Text("AlumUnion").font(.headline)
        Text("Open the app to sign in").font(.caption).opacity(0.8)
      }
    }
  }

  private func member(_ card: MemberCard) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(card.community).font(.caption.weight(.semibold)).opacity(0.8).lineLimit(2)
      Spacer(minLength: 0)
      if let name = card.name {
        Text(name).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
      }
      if let number = card.number {
        Text(number).font(.caption.monospacedDigit()).opacity(0.85).lineLimit(2)
          .minimumScaleFactor(0.6)
      }
      if let status = card.status {
        Text(status)
          .font(.caption2.weight(.semibold))
          .padding(.horizontal, 8).padding(.vertical, 4)
          .background(.primary.opacity(0.16), in: RoundedRectangle(cornerRadius: 7))
          .padding(.top, 3)
      }
    }
  }

  private func eventBlock(_ event: MemberCard.Event?) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      if let event {
        Text("NEXT EVENT").font(.caption2.weight(.semibold)).opacity(0.75)
        Text(event.date, format: .dateTime.day()).font(.system(size: 28, weight: .semibold))
        Text(event.date, format: .dateTime.weekday(.abbreviated).month(.abbreviated))
          .font(.caption.weight(.semibold)).opacity(0.85)
        Spacer(minLength: 0)
        Text(event.title).font(.footnote.weight(.semibold)).lineLimit(2)
          .fixedSize(horizontal: false, vertical: true)
      } else {
        Image(systemName: "calendar").font(.title2).opacity(0.75)
        Spacer(minLength: 0)
        Text("No events coming up").font(.footnote).opacity(0.8)
      }
    }
    .padding(12)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(.primary.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
  }
}

@main
struct MemberWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "MemberWidget", provider: Provider()) { entry in
      MemberWidgetView(entry: entry)
    }
    .configurationDisplayName("Member card")
    .description("Your membership and your community's next event.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}
