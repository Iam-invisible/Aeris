import Foundation

/// Reads Safari's `History.db`. Each page (`history_items`) has many visits (`history_visits`); the newest
/// visit gives the last-visit date and the newest non-empty visit title gives the page title.
enum SafariHistoryReader {
    static func read(_ file: URL, limit: Int) throws -> [ImportedVisit] {
        try SQLiteSnapshot.read(file) { db in
            let sql = """
            SELECT i.url, i.visit_count, MAX(v.visit_time) AS last_visit,
                   (SELECT t.title FROM history_visits t
                    WHERE t.history_item = i.id AND t.title IS NOT NULL AND t.title != ''
                    ORDER BY t.visit_time DESC LIMIT 1)
            FROM history_items i JOIN history_visits v ON v.history_item = i.id
            WHERE i.url LIKE 'http://%' OR i.url LIKE 'https://%'
            GROUP BY i.id ORDER BY last_visit DESC LIMIT \(max(0, limit))
            """
            var visits: [ImportedVisit] = []
            try db.rows(sql) { row in
                guard let url = WebURL.make(row.text(0)) else { return }
                visits.append(ImportedVisit(url: url, title: row.text(3) ?? "", visitCount: Int(row.int(1)),
                                            lastVisit: ImportDates.safari(row.double(2))))
            }
            return visits
        } ?? []
    }
}
