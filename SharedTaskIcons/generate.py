"""Generate Swift and reviewed accepted IDs from the canonical offline catalog."""
from pathlib import Path
import json
R=Path(__file__).resolve().parents[1];S=R/'SharedTaskIcons';c=json.loads((S/'catalog.v1.json').read_text())
assert 80<=len(c['icons'])<=100 and len({i['id'] for i in c['icons']})==len(c['icons'])
assert 'checklist' in {i['id'] for i in c['icons']}
rows=[]
for i in c['icons']:
 rows.append('        .init(id: '+json.dumps(i['id'])+', label: '+json.dumps(i['label'])+', category: '+json.dumps(i['category'])+', asset: '+json.dumps(i['asset'])+', keywords: '+json.dumps(i['keywords'])+'),')
s='''// Generated from SharedTaskIcons/catalog.v1.json; do not edit individual mappings.
import Foundation
nonisolated struct TaskIcon: Identifiable, Equatable {
    let id, label, category, asset, keywords: String
}
nonisolated enum TaskIconActivation {
    static let hostedContractsVerified = true
    static func columns(_ base: String) -> String { hostedContractsVerified ? base + ",icon_key" : base }
}
nonisolated enum TaskIconCatalog {
    static let version = 1
    static let categories: [String] = CATEGORIES
    static let icons: [TaskIcon] = [
ROWS
    ]
    static let byID = Dictionary(uniqueKeysWithValues: icons.map { ($0.id, $0) })
    static let defaultIcon = byID["checklist"]!
    static func display(_ key: String?) -> TaskIcon { key.flatMap { byID[$0] } ?? defaultIcon }
    static func filtered(query: String, category: String?) -> [TaskIcon] {
        let words = query.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current).split(whereSeparator: \\.isWhitespace).map(String.init)
        return icons.filter { icon in
            (category == nil || icon.category == category) && words.allSatisfy { word in
                (icon.label + " " + icon.keywords + " " + icon.category).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current).contains(word)
            }
        }
    }
}
nonisolated struct TaskIconSaveParameters<Base: Encodable>: Encodable {
    let base: Base
    let iconKey: String?
    enum CodingKeys: String, CodingKey { case iconKey = "requested_icon_key" }
    func encode(to encoder: Encoder) throws {
        try base.encode(to: encoder)
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(iconKey, forKey: .iconKey)
    }
}
nonisolated struct SetTaskIconParameters: Encodable {
    let homeID: UUID; let recordID: UUID; let engine: String; let iconKey: String?
    enum CodingKeys: String, CodingKey { case homeID = "requested_home_id", recordID = "requested_record_id", engine = "requested_engine", iconKey = "requested_icon_key" }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(homeID, forKey: .homeID); try c.encode(recordID, forKey: .recordID)
        try c.encode(engine, forKey: .engine); try c.encode(iconKey, forKey: .iconKey)
    }
}
'''.replace('CATEGORIES',json.dumps(c['categories'])).replace('ROWS','\n'.join(rows))
(R/'Homey/Features/Chores/Icons/TaskIconCatalog.swift').write_text(s)
(R/'Homey/Resources/TaskIcons/catalog.v1.json').write_text(json.dumps(c,indent=2)+'\n')
