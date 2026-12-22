import AppKit
import Carbon.HIToolbox
import OSLog
import PomodoroCore

/// A floating window with the Stand-up note, opened from any app with Hyper-K while a session runs.
///
/// Hyper is Control-Option-Shift-Command.
///
/// It never activates the app, so Escape hands the keyboard straight back to the app you were in.
@MainActor
internal final class StandupPanel: NSObject, NSWindowDelegate {
  private static let hotKeyCode = UInt32(kVK_ANSI_K)
  private static let hotKeyModifiers = UInt32(controlKey | optionKey | shiftKey | cmdKey)
  /// "STND": the four-character tag Carbon uses to tell this app's hot keys apart.
  private static let hotKeySignature: OSType = 0x5354_4E44
  private static let escapeKeyCode = UInt16(kVK_Escape)
  private static let padding: CGFloat = 16

  internal let panel: NSPanel
  internal let note: StandupNote
  private let content = NSView()
  private let log = Logger(subsystem: "local.pomodoro", category: "standup")
  private var escapeMonitor: Any?

  /// Called with the note to send when the panel closes, by Escape, the shortcut, its close button or a lock.
  internal var onRequest: (DaemonRequest) -> Void = { _ in
    // Requests before the app sets a handler go nowhere.
  }

  /// While the break lock shows the note, opening the panel would take it off the shield.
  private var isNoteOnScreenElsewhere: Bool {
    guard let window = unsafe note.view.window else {
      return false
    }
    return window !== panel && window.isVisible
  }

  internal init(note: StandupNote) {
    self.note = note
    panel = NSPanel(
      contentRect: .zero,
      styleMask: [.titled, .closable, .utilityWindow, .hudWindow, .nonactivatingPanel],
      backing: .buffered,
      defer: true
    )
    super.init()
    panel.title = "Stand-up note"
    panel.level = .floating
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.isReleasedWhenClosed = false
    panel.hidesOnDeactivate = false
    panel.becomesKeyOnlyIfNeeded = false
    panel.contentView = content
    panel.delegate = self
  }

  /// Registers Hyper-K with macOS; a global hot key needs no Accessibility permission.
  ///
  /// The shortcut lasts until the app quits, so the refs that could remove it are dropped.
  internal func registerHotKey() {
    var hotKeyHandler: EventHandlerRef?
    var hotKey: EventHotKeyRef?
    var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    // Carbon calls back on the main thread and passes `self`, which lives as long as the app.
    let handlerStatus = unsafe InstallEventHandler(
      GetApplicationEventTarget(),
      { _, _, rawOwner in
        guard let pointer = unsafe rawOwner else {
          return OSStatus(eventNotHandledErr)
        }
        let owner = unsafe Unmanaged<StandupPanel>.fromOpaque(pointer).takeUnretainedValue()
        MainActor.assumeIsolated { owner.toggle() }
        return noErr
      },
      1,
      &pressed,
      unsafe Unmanaged.passUnretained(self).toOpaque(),
      &hotKeyHandler
    )
    let keyStatus = unsafe RegisterEventHotKey(
      Self.hotKeyCode,
      Self.hotKeyModifiers,
      EventHotKeyID(signature: Self.hotKeySignature, id: 1),
      GetApplicationEventTarget(),
      0,
      &hotKey
    )
    if handlerStatus != noErr || keyStatus != noErr {
      // eventHotKeyExistsErr means another app already took Hyper-K.
      log.error("stand-up shortcut not registered: handler \(handlerStatus), key \(keyStatus)")
    }
  }

  /// Shows the shortcut beside it, so the menu teaches it.
  internal func menuItem() -> NSMenuItem {
    let item = NSMenuItem(title: "Edit stand-up note…", action: #selector(toggle), keyEquivalent: "k")
    item.keyEquivalentModifierMask = [.control, .option, .shift, .command]
    item.target = self
    return item
  }

  @objc
  internal func toggle() {
    if panel.isVisible {
      close()
    } else if !isNoteOnScreenElsewhere {
      open()
    }
  }

  /// Shows the whole note with the cursor after its last line, ready for a new bullet.
  internal func open() {
    let view = note.view
    view.removeFromSuperview()
    view.translatesAutoresizingMaskIntoConstraints = false
    content.addSubview(view)
    NSLayoutConstraint.activate([
      view.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: Self.padding),
      view.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -Self.padding),
      view.topAnchor.constraint(equalTo: content.topAnchor, constant: Self.padding),
      view.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -Self.padding),
    ])
    content.layoutSubtreeIfNeeded()
    panel.setContentSize(content.fittingSize)
    panel.center()
    let end = NSRange(location: note.textView.string.utf16.count, length: 0)
    note.textView.setSelectedRange(end)
    note.textView.scrollRangeToVisible(end)
    panel.makeKeyAndOrderFront(nil)
    panel.makeFirstResponder(note.textView)
    escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
      self?.closeOnEscape(event)
    }
  }

  internal func close() {
    if panel.isVisible { panel.close() }
  }

  /// The text view turns Escape into word completion, so the panel catches the key before it does.
  internal func closeOnEscape(_ event: NSEvent) -> NSEvent? {
    guard event.keyCode == Self.escapeKeyCode, event.window === panel else {
      return event
    }
    close()
    return nil
  }

  internal func windowWillClose(_: Notification) {
    if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor) }
    escapeMonitor = nil
    onRequest(note.request)
  }

  deinit {
    // Lives as long as the app; macOS drops the hot key when the app quits.
  }
}
