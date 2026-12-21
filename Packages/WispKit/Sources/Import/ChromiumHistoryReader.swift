import Foundation

/// Reads a Chromium-family `History` database (`urls` table), newest visits first.
enum ChromiumHistoryReader {
    static func read(_ file: URL, limit: Int) throws -> [ImportedVisit] {
        try SQLiteSnapshot.read(file) { db in
            // `hidden` marks subframe and redirect-only pages Chrome doesn't show in its own history.
            let hiddenFilter = db.hasColumn("hidden", in: "urls") ? "AND hidden = 0" : ""
            let sql = """
            SELECT url, title, visit_count, typed_count, last_visit_time FROM urls
            WHERE last_visit_time > 0 AND (url LIKE 'http://%' OR url LIKE 'https://%') \(hiddenFilter)
            ORDER BY last_visit_time DESC LIMIT \(max(0, limit))
            """
            var visits: [ImportedVisit] = []
            try db.rows(sql) { row in
                guard let url = WebURL.make(row.text(0)) else { return }
                visits.append(ImportedVisit(url: url, title: row.text(1) ?? "", visitCount: Int(row.int(2)),
                                            typedCount: Int(row.int(3)), lastVisit: ImportDates.chromium(row.int(4))))
            }
            return visits
        } ?? []
    }
}
