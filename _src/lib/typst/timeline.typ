// Shared CeTZ helpers for timeline diagrams: actors with lifelines, events
// on the lifelines, and messages between them. They draw in the style of
// the log figures: black outlines and labels, rounded boxes, and fills that
// show the term an event belongs to.
//
// One canvas unit is one pixel, as in diagram.typ. Every `y` argument is a
// distance below the top edge; the helpers turn it into CeTZ's `-y`.

#import "@preview/cetz:0.5.2"
#import cetz.draw: *
#import "theme.typ": *
#import "diagram.typ": pen, card

#let outline-pen = pen(line-ink, 1.5)

// A timeline figure: page setup and a white background, without a title.
#let timeline(w, h, body) = {
  set page(width: auto, height: auto, margin: 0pt)
  set text(font: sans, size: font-size.small * px, fill: line-ink)
  set par(leading: 6 * px, spacing: 0pt)
  cetz.canvas(length: px, {
    rect((0, 0), (w, -h), fill: white, stroke: none)
    body
  })
}

// An actor: its name in a box centered at `x`, `y`, and its lifeline from
// the box down to `bottom`.
#let actor(x, y, bottom, label, w: 150, h: 44) = {
  line((x, -y), (x, -bottom), stroke: pen(lifeline-ink, 1.5, dash: lifeline-dash))
  let name = text(size: font-size.body * px, label)
  card((x - w / 2, -(y - h / 2)), w, h, radius: 8, fill: white, stroke: outline-pen, name)
}

// An event on a lifeline: a box centered at `x`, `y`, filled with the color
// of the term the event belongs to. Arrows can end at the anchors of `name`.
#let event(x, y, w, h, fill: white, name: none, body) = {
  card((x - w / 2, -(y - h / 2)), w, h, radius: 8, fill: fill, stroke: outline-pen, name: name, align(center, body))
}

// A message from `a` to `b`; a reply is dashed. `above` and `below` label
// the arrow at the fraction `at` of the way from `a` to `b`.
#let message(a, b, above: none, below: none, at: 50%, reply: false, paint: line-ink) = {
  let dash = if reply { reply-dash } else { none }
  let mark = (end: "stealth", fill: paint, stroke: pen(paint, 1), length: 12, width: 9)
  line(a, b, stroke: pen(paint, 1.5, dash: dash), mark: mark)
  if above != none { content((a, at, b), above, anchor: "south", padding: 6) }
  if below != none { content((a, at, b), below, anchor: "north", padding: 6) }
}

// A time label at `x`, level with the events at `y`.
#let moment(x, y, label) = content((x, -y), text(fill: slate, label), anchor: "west")

// A legend entry at `x`, `y`: a swatch filled with `fill`, then its label.
#let swatch(x, y, fill, label) = {
  rect((x, -y), (rel: (22, -22)), radius: 5, fill: fill, stroke: outline-pen)
  content((x + 32, -(y + 11)), label, anchor: "west")
}
