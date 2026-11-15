// Shared colors, typography, and stroke patterns for blog diagrams.
// Lengths and font sizes use logical pixels; multiply by px for Typst text.

#let px = 0.75pt

// Color usage:
// ink: titles, main labels, leader nodes and shared-node rings.
// slate: neutral facts, secondary labels, ordinary messages and phase transitions.
// panel-*: neutral scene backgrounds and separators; lifeline-ink: timeline guides.
// read-* (blue): read quorums, elections and phase-1 messages.
// write-* (green): write-quorum outlines, labels, annotations and log-replication arrows.
// ok-* (green): successful replies, completed operations and established guarantees.
// bad-* (red): actual errors or failures: rejected operations, failed nodes and safety violations.
// A difference from standard Raft is a neutral fact; use ink or slate.
// elect-*: dedicated election-node roles; white: page/node backgrounds and leader labels.
// Quorum groups use translucent outlines without fill; annotations have no frame or fill.
// line-ink: outlines, arrows and labels of log figures (log entries and timelines).
// light-fill: named light fills for boxes in log figures; text on them stays line-ink.
// term-prev-fill, term-cur-fill: log entries and timeline events of an earlier term
// and of the current term.
#let ink = rgb("#172b45")
#let slate = rgb("#52657a")
#let panel-fill = rgb("#f8fafc")
#let panel-line = rgb("#dbe3ec")
#let read-ink = rgb("#3068cf")
#let read-text = rgb("#2459b5")
#let write-ink = rgb("#238a55")
#let write-text = rgb("#176b40")
#let ok-ink = rgb("#277c53")
#let ok-text = rgb("#1b6a43")
#let bad-ink = rgb("#ba3b4a")
#let bad-text = rgb("#a62c3b")
#let bad-fill = rgb("#fff0f1")
#let elect-ink = rgb("#7656a0")
#let elect-fill = rgb("#f3f0fa")
#let lifeline-ink = rgb("#c6d0db")
#let line-ink = black
#let light-fill = (
  salmon: rgb("#f9d9c7"),
  yellow: rgb("#fefbca"),
  orange: rgb("#fde2b8"),
  green: rgb("#d5f0c9"),
  teal: rgb("#c9efe6"),
  blue: rgb("#d4e6fb"),
  purple: rgb("#e3d9f6"),
  pink: rgb("#fad6e6"),
  gray: rgb("#ececec"),
)
#let term-prev-fill = light-fill.salmon
#let term-cur-fill = light-fill.yellow

#let sans = ("Arial", "Helvetica Neue")
#let font-size = (
  body: 20,
  head: 22,
  small: 17,
  tiny: 15,
  subtitle: 18,
  mono: 17,
  node: 23,
  note: 18,
  badge: 15,
  display: 26,
)

#let quorum-dash = (8 * px, 5 * px)
#let reply-dash = (6 * px, 4 * px)
#let lifeline-dash = (5 * px, 5 * px)

#let note-styles = (
  info: (symbol: "ℹ️", paint: slate),
  shared: (symbol: "🔗", paint: ink),
  ok: (symbol: "✅", paint: ok-text),
  error: (symbol: "❌", paint: bad-text),
  blocked: (symbol: "⛔", paint: bad-text),
  read: (symbol: "🗳️", paint: read-text),
  write: (symbol: "📝", paint: write-text),
)

