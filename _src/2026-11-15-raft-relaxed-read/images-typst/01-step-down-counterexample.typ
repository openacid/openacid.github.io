#import "style.typ": *

// The lifelines of the client, node A and node B.
#let client = 110
#let a = 460
#let b = 870
#let box-w = 280

#timeline(1040, 735, {
  actor(client, 50, 668, [Client])
  actor(a, 50, 668, [node A])
  actor(b, 50, 668, [node B])

  // t1: A confirms leadership in term T for R_A; then R_A pauses.
  moment(24, 145, [t1])
  event(a, 145, box-w, 82, fill: term-prev-fill, name: "a1")[confirm leadership in T \ ReadIndex = noop 10, applied \ R_A pauses before reading]
  message((client, -145), "a1.west", above: [R_A])

  // t2: A steps down, and B becomes the leader of term T+1.
  moment(24, 240, [t2])
  event(a, 240, box-w, 40, fill: term-cur-fill)[step down, become follower]
  event(b, 240, box-w, 60, fill: term-cur-fill)[become leader in T+1 \ commit and apply noop 21]

  // t3: B commits entry 22, but B's apply stops at 21.
  moment(24, 335, [t3])
  event(b, 335, box-w, 82, fill: term-cur-fill)[commit 22: x = 1 \ apply stops at 21: x = 0 \ client write not responded]

  // t4: A applies entry 22 as a follower, before B does.
  moment(24, 420, [t4])
  event(a, 420, box-w, 40, fill: term-cur-fill, name: "a4")[apply 22 as follower: x = 1]
  message((b, -420), "a4.east", above: [entry 22], below: [CommitIndex 22])

  // t5: R_A resumes on A and returns x = 1.
  moment(24, 484, [t5])
  event(a, 484, box-w, 40, fill: term-prev-fill, name: "a5")[R_A resumes, reads x = 1]
  message("a5.west", (client, -484), above: [x = 1], reply: true)

  // t6: the client starts R_B on B after R_A returned.
  moment(24, 558, [t6])
  event(b, 558, box-w, 60, fill: term-cur-fill, name: "b6")[confirm leadership in T+1 \ ReadIndex = noop 21, applied]
  message((client, -558), "b6.west", above: [R_B], at: 20%)

  // t7: R_B returns the older value.
  moment(24, 632, [t7])
  event(b, 632, box-w, 40, fill: term-cur-fill, name: "b7")[R_B reads x = 0]
  message("b7.west", (client, -632), above: text(fill: bad-text)[x = 0], at: 80%, reply: true, paint: bad-ink)

  // The fill of an event shows the term it belongs to.
  swatch(40, 692, term-prev-fill, [term T])
  swatch(190, 692, term-cur-fill, [term T+1])
})
