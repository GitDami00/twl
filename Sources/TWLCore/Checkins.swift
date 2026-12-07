import Foundation

/// Session check-ins, in the same format the Time Well Spent page wrote and focus sessions write:
/// a JSON list of objects with id, opened, aim, leaving, reached, load, defend, mine, calm,
/// understood, closed, setAside. Kept as plain dictionaries so fields this code does not know
/// survive a save untouched. A skipped question is an absent field.
public enum Checkins {
    public typealias Row = [String: Any]

    public static func decode(_ data: Data) -> [Row]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [Row]
    }

    public static func encode(_ rows: [Row]) -> Data? {
        try? JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }

    /// Merges `fields` into the row with the same id, or adds it; sorted by opened (as save_checkin).
    public static func merge(_ rows: [Row], fields: Row) -> [Row] {
        guard let id = fields["id"] as? String else { return rows }
        var out = rows
        if let i = out.firstIndex(where: { ($0["id"] as? String) == id }) {
            out[i].merge(fields) { _, new in new }
        } else {
            out.append(fields)
        }
        return out.sorted { (($0["opened"] as? String) ?? "") < (($1["opened"] as? String) ?? "") }
    }

    /// The latest session still open (not closed, not set aside).
    public static func openOne(_ rows: [Row]) -> Row? {
        rows.last { $0["closed"] == nil && ($0["setAside"] as? Bool) != true }
    }

    /// Closed sessions, most recent first.
    public static func closed(_ rows: [Row]) -> [Row] {
        rows.filter { $0["closed"] != nil }.reversed()
    }

    /// "2026-11-04T17:58", local time, as the page wrote it.
    public static func stamp(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return f.string(from: date)
    }

    /// The id the page used: the opened stamp without separators ("202611041758").
    public static func id(for date: Date) -> String {
        stamp(date).filter(\.isNumber)
    }
}
