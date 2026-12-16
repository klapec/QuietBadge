import Foundation

func encode(_ records: [Icons.Record]) throws -> Data {
  try PropertyListSerialization.data(fromPropertyList: records, format: .binary, options: 0)
}

final class Fixture: PreferenceStore {
  var data: Data
  var writes: [Bool] = []

  init(_ data: Data) {
    self.data = data
  }

  func read() -> Data { data }

  func save(_ new: Data, replacing previous: Data) throws {
    precondition(previous == data)
    data = new
    writes.append(try Icons(new).allowed!)
  }
}

@main
struct Tests {
  static func main() throws {
    let other: [Icons.Record] = [["bundle": ["_0": "example"]], ["isAllowed": true, "keep": 22]]
    let item: Icons.Record = ["bundle": ["_0": target]]
    let entry: [Icons.Record] = [item, ["isAllowed": false, "keep": "ok"]]
    for original in [other, other + entry, other + [item, ["isAllowed": true]]] {
      let store = Fixture(try encode(original))
      let control = IconControl(store: store)
      let start = try Icons(store.read()).allowed

      try control.hide {
        let current = try! Icons(store.read())
        var changed = current.rows
        let index = changed.firstIndex { ($0["keep"] as? Int) == 22 }!
        changed[index]["keep"] = 33
        store.data = try! encode(changed)
      }

      let result = try Icons(store.read())
      precondition(result.allowed == false)
      precondition(store.writes == (start == true ? [false] : [true, false]))
      precondition(result.rows.contains { ($0["keep"] as? Int) == (start == true ? 22 : 33) })

      try control.change(to: true)

      let restored = try Icons(store.read())
      precondition(restored.allowed == true)
    }

    for invalid in [[], [item], entry + entry, [item, ["isAllowed": 1]]] as [[Icons.Record]] {
      let store = Fixture(try encode(invalid))

      do {
        try IconControl(store: store).hide()
        fatalError("accepted malformed data")
      } catch {
        precondition(store.writes.isEmpty)
      }
    }

    print("PASS – update, insert, reapply, restore, concurrent changes, malformed input")
  }
}
