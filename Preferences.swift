import Darwin
import Foundation

let group = "group.com.apple.controlcenter"
let target = "com.apple.accessibility.AXVisualSupportAgent"
let key = "trackedApplications"
let container = URL(fileURLWithPath: String(cString: getpwuid(getuid()).pointee.pw_dir))
  .appendingPathComponent("Library/Group Containers/\(group)", isDirectory: true)
let folder = container.appendingPathComponent("Library/Preferences", isDirectory: true)
let file = folder.appendingPathComponent(group + ".plist")

struct Problem: LocalizedError {
  let message: String

  init(_ text: String) {
    message = text
  }

  var errorDescription: String? { message }
}

struct Icons {
  typealias Record = [String: Any]
  private static let item = ["bundle": ["_0": target]]
  private(set) var rows: [Record]
  private var offset: Int?

  init(_ data: Data) throws {
    let content = try PropertyListSerialization.propertyList(from: data, format: nil)

    guard let rows = content as? [Record], !rows.isEmpty, rows.count.isMultiple(of: 2) else {
      throw Problem("Unrecognized menu bar list format. No changes were made.")
    }

    self.rows = rows
    for index in stride(from: 0, to: rows.count, by: 2) {
      guard NSDictionary(dictionary: rows[index]).isEqual(to: Self.item) else { continue }

      guard offset == nil, let flag = rows[index + 1]["isAllowed"] as? NSNumber,
        CFGetTypeID(flag) == CFBooleanGetTypeID()
      else {
        throw Problem("The badge entry is invalid or duplicated.")
      }

      offset = index + 1
    }
  }

  var allowed: Bool? {
    offset.flatMap { rows[$0]["isAllowed"] as? Bool }
  }

  func encoded(allow: Bool) throws -> Data {
    var next = rows
    if let offset {
      next[offset]["isAllowed"] = allow
    } else {
      let item = Self.item
      let value: Record = ["location": item, "menuItemLocations": [item], "isAllowed": allow]
      next.insert(contentsOf: [item, value], at: 0)
    }

    return try PropertyListSerialization.data(fromPropertyList: next, format: .binary, options: 0)
  }
}

protocol PreferenceStore {
  func read() throws -> Data
  func save(_ new: Data, replacing previous: Data) throws
}

struct SystemPreferences: PreferenceStore {
  // This private API notifies MenuBarAgent of the change without restarting it.
  private typealias Writer =
    @convention(c) (CFString, CFPropertyList, CFString, CFString, CFString, CFString) -> Void
  private typealias Flush = @convention(c) (CFString, CFString, CFString, CFString) -> Bool

  func read() throws -> Data {
    let raw: Data
    do {
      raw = try Data(contentsOf: file)
    } catch {
      throw Problem(
        "Couldn’t read Control Center preferences (\((error as NSError).code)). Choose the folder again."
      )
    }

    let prefs = try PropertyListSerialization.propertyList(from: raw, format: nil) as? [String: Any]
    guard let data = prefs?[key] as? Data else {
      throw Problem("The preferences file has no menu bar list.")
    }

    return data
  }

  func save(_ new: Data, replacing previous: Data) throws {
    let os = ProcessInfo.processInfo.operatingSystemVersion
    guard os.majorVersion == 27, os.minorVersion == 3 else {
      throw Problem("QuietBadge can only change settings on macOS 27.3.x.")
    }

    guard let lib = dlopen(nil, RTLD_NOW) else { throw Problem("CoreFoundation is unavailable.") }
    defer { dlclose(lib) }

    guard let writer = dlsym(lib, "_CFPreferencesSetValueWithContainer"),
      let flush = dlsym(lib, "_CFPreferencesSynchronizeWithContainer")
    else {
      throw Problem("The required preferences API is unavailable on this version of macOS.")
    }

    let write = unsafeBitCast(writer, to: Writer.self)
    let sync = unsafeBitCast(flush, to: Flush.self)
    let domain = group as CFString
    let path = container.path as CFString

    guard try read() == previous else {
      throw Problem("The menu bar list changed. Try again.")
    }

    write(
      key as CFString, new as CFData, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost, path
    )
    guard sync(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost, path) else {
      throw Problem("Control Center couldn’t save the change.")
    }

    for _ in 0..<12 {
      if try read() == new { return }
      Thread.sleep(forTimeInterval: 0.05)
    }

    throw Problem("Couldn’t verify the change on disk.")
  }
}

struct IconControl {
  let store: PreferenceStore

  func change(to flag: Bool) throws {
    let data = try store.read()
    let icons = try Icons(data)

    guard icons.allowed != flag else { return }

    try store.save(icons.encoded(allow: flag), replacing: data)
  }

  func hide(pause: () -> Void = { Thread.sleep(forTimeInterval: 0.4) }) throws {
    let icons = try Icons(store.read())

    if icons.allowed != true {
      try change(to: true)
      pause()
    }

    // Read the list again after the delay to preserve changes from other apps.
    try change(to: false)
    guard try Icons(store.read()).allowed == false else {
      throw Problem("Couldn’t verify the badge preference.")
    }
  }
}
