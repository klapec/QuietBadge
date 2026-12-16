import AppKit
import OSLog
import ServiceManagement
import SwiftUI

private let log = Logger(
  subsystem: Bundle.main.bundleIdentifier ?? "io.github.klapec.QuietBadge", category: "status")
private let bookmarkKey = "controlCenterBookmark"
private let login = SMAppService.mainApp

private func errorMessage(_ error: Error) -> String {
  if let issue = error as? Problem {
    return issue.message
  }

  let underlying = error as NSError

  return "System error (\(underlying.domain) \(underlying.code))."
}

@MainActor
final class Model: NSObject, ObservableObject {
  @Published var text = "Choose the Control Center preferences folder."
  @Published var failed = false
  @Published var working = false
  @Published var enabled = !UserDefaults.standard.bool(forKey: "paused")
  @Published var loginEnabled = login.status == .enabled
  @Published var loginNote = ""
  @Published var authorized = false
  var panelOpen = false
  var pending: DispatchWorkItem?
  private var access: URL?

  func report(_ message: String, error: Bool = false) {
    text = message
    failed = error
    log.notice("\(message, privacy: .public)")
  }

  func setLogin(_ on: Bool) {
    do {
      if on {
        try login.register()
      } else {
        try login.unregister()
      }
    } catch {
      loginNote = "Couldn’t update login items. Open System Settings."
    }

    checkLogin()
  }

  func checkLogin() {
    loginEnabled = login.status == .enabled
    if login.status == .requiresApproval {
      loginNote = "Allow QuietBadge in Login Items."
    } else if loginEnabled {
      loginNote = ""
    }

    log.notice("Login item status: \(login.status.rawValue, privacy: .public)")
  }

  func loadBookmark() throws {
    guard let bookmark = UserDefaults.standard.data(forKey: bookmarkKey) else {
      throw Problem("Choose the preferences folder.")
    }

    var stale = false
    let url = try URL(
      resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI], relativeTo: nil,
      bookmarkDataIsStale: &stale)
    guard url.standardizedFileURL.path == folder.standardizedFileURL.path,
      url.startAccessingSecurityScopedResource()
    else {
      throw Problem("Choose the preferences folder again to renew access.")
    }

    access?.stopAccessingSecurityScopedResource()
    access = url
    authorized = true

    if stale {
      try remember(url)
    }
  }

  func remember(_ url: URL) throws {
    let data = try url.bookmarkData(
      options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
    UserDefaults.standard.set(data, forKey: bookmarkKey)
  }

  func choose() {
    guard !working && !panelOpen else { return }

    pending?.cancel()
    panelOpen = true
    defer { panelOpen = false }

    let panel = NSOpenPanel()
    panel.title = "QuietBadge • Folder Access"
    panel.message =
      "Choose the Preferences folder inside group.com.apple.controlcenter. QuietBadge hides the menu bar warning for all apps that use System & App Protection Override."
    panel.prompt = "Use This Folder"
    panel.directoryURL = folder
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = false
    panel.allowsMultipleSelection = false
    NSApp.activate(ignoringOtherApps: true)

    guard panel.runModal() == .OK, let url = panel.url else {
      if !authorized { NSApp.terminate(nil) }
      return
    }

    guard url.standardizedFileURL.path == folder.standardizedFileURL.path else {
      report("Select group.com.apple.controlcenter/Library/Preferences.", error: true)
      return
    }

    do {
      try remember(url)
      try loadBookmark()
      setEnabled(true)
      perform("Folder selected", register: true)
    } catch {
      report("Couldn’t save folder access: \(errorMessage(error))", error: true)
    }
  }

  func setEnabled(_ value: Bool) {
    enabled = value
    UserDefaults.standard.set(!value, forKey: "paused")

    if !value { pending?.cancel() }
  }

  func perform(_ reason: String, show: Bool = false, register: Bool = false, retry: Bool = false) {
    guard authorized && !working else { return }

    pending?.cancel()
    working = true

    DispatchQueue.global(qos: .userInitiated).async {
      let control = IconControl(store: SystemPreferences())

      let result = Result {
        if show {
          try control.change(to: true)
        } else {
          try control.hide()
        }
      }

      DispatchQueue.main.async {
        self.working = false
        switch result {
        case .success:
          let now = Date().formatted(date: .omitted, time: .standard)
          self.report(
            "\(reason) • \(now)\n\(show ? "macOS can show the badge again." : "Verified that the badge preference is set to hidden.")"
          )
          if register && (login.status == .notRegistered || login.status == .notFound) {
            self.setLogin(true)
          }
        case .failure(let error):
          self.report("\(reason) • \(errorMessage(error))", error: true)
          if retry { self.schedule(reason, delay: 6, retry: false) }
        }
      }
    }
  }

  func schedule(_ reason: String, delay: Double = 2, retry: Bool = true) {
    guard enabled && authorized && !panelOpen else { return }

    pending?.cancel()
    let work = DispatchWorkItem { [weak self] in
      guard let self, self.enabled else { return }

      self.perform(reason, retry: retry)
    }

    pending = work
    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
  }

  @objc func wake(_ note: Notification) { schedule("Wake") }
  @objc func unlock(_ note: Notification) { schedule("Unlock") }
  @objc func active(_ note: Notification) { schedule("Session resumed") }

  func start() {
    let center = NSWorkspace.shared.notificationCenter
    center.addObserver(
      self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
    center.addObserver(
      self, selector: #selector(active), name: NSWorkspace.sessionDidBecomeActiveNotification,
      object: nil)
    DistributedNotificationCenter.default().addObserver(
      self, selector: #selector(unlock), name: Notification.Name("com.apple.screenIsUnlocked"),
      object: nil, suspensionBehavior: .deliverImmediately)

    guard UserDefaults.standard.data(forKey: bookmarkKey) != nil else {
      choose()
      return
    }

    do {
      try loadBookmark()
      checkLogin()
      report(enabled ? "Waiting for the menu bar…" : "Automatic hiding is off.")
      schedule("Start", delay: 4)
    } catch {
      report("Renew folder access. \(errorMessage(error))", error: true)
    }
  }
}

struct SettingsView: View {
  @ObservedObject var model: Model

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(spacing: 12) {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
        VStack(alignment: .leading, spacing: 2) {
          Text("QuietBadge").font(.title.bold())
          Text("System & App Protection Override").foregroundStyle(.secondary)
        }
        Spacer()
        if model.working { ProgressView().controlSize(.small) }
      }

      Label(model.text, systemImage: model.failed ? "exclamationmark.triangle.fill" : "info.circle")
        .foregroundStyle(model.failed ? Color.orange : Color.primary)
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)

      Divider()
      Toggle(
        "Hide the badge on launch, wake, and unlock",
        isOn: Binding(
          get: { model.enabled },
          set: {
            model.setEnabled($0)
            model.perform($0 ? "Enabled" : "Paused", show: !$0)
          })
      ).disabled(!model.authorized)

      Toggle(
        "Start at login", isOn: Binding(get: { model.loginEnabled }, set: model.setLogin)
      )
      .disabled(!model.authorized)
      if !model.loginNote.isEmpty {
        Button(model.loginNote) { SMAppService.openSystemSettingsLoginItems() }
      }

      Text(
        "Hiding the badge removes this warning for all apps. Turn off automatic hiding to let macOS show it again. QuietBadge keeps running when you close this window. Reopen the app to change settings."
      )
      .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      HStack {
        Button("Quit") { NSApp.terminate(nil) }
        Spacer()
        Button("Choose Folder…") { model.choose() }
        Button("Hide Now") {
          model.setEnabled(true)
          model.perform("Manual")
        }.disabled(!model.authorized).buttonStyle(.borderedProminent)
      }
    }.padding(24).frame(width: 472).disabled(model.working)
  }
}

@main
@MainActor
final class Delegate: NSObject, NSApplicationDelegate {
  let model = Model()
  var window: NSWindow?

  static func main() {
    let app = NSApplication.shared
    let delegate = Delegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
  }

  func applicationDidFinishLaunching(_ note: Notification) {
    DispatchQueue.main.async { [self] in
      let first = UserDefaults.standard.data(forKey: bookmarkKey) == nil
      model.start()
      if first || model.failed { show() }
    }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if !model.panelOpen { show() }
    return true
  }

  func show() {
    model.checkLogin()
    if window == nil {
      let controller = NSHostingController(rootView: SettingsView(model: model))
      controller.sizingOptions = [.preferredContentSize]
      let panel = NSWindow(contentViewController: controller)
      panel.styleMask = [.titled, .closable, .miniaturizable]
      panel.title = "QuietBadge"
      panel.isReleasedWhenClosed = false
      panel.center()
      window = panel
    }

    NSApp.activate(ignoringOtherApps: true)
    window?.makeKeyAndOrderFront(nil)
  }
}
