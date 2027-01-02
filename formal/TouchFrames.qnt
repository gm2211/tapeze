// The layout each finger is read in, mirroring `struct TouchFrames` in
// tapezeKeyboard/KeyboardLayout.swift, as KeyboardView uses it.
//
//   began(_:in:)   -> land      (touch down, in the layout on screen)
//   frame(for:)    -> frameFor  (a moved sample; reads, never stores)
//   ended(_:)      -> lift      (lifted or cancelled)
//   removeAll()    -> removeAll
//   keepOnly(_:)   -> keepOnly
//   frames         -> table (NONE means no entry)
//
// Scope and assumptions:
// - Touches {t1, t2, t3}, layouts {f1, f2}. LIMIT is 2 here, 10 in Swift.
// - `current` is the layout on screen; relayout changes it under the fingers.
// - A touch identifier may land again without having lifted.
// `landing` is not in the Swift code. It records the layout each finger landed
// in, until that finger lifts.
//
// TouchFrames is the real design. The other modules each carry one deliberate
// mutation, to show that the matching property can fail.
module TouchFramesCore {
  // "none", "sampleOverwrites", "liftReadsCurrent", "noLimit"
  const MUTATION: str

  pure val LIMIT = 2
  pure val TOUCHES = Set("t1", "t2", "t3")
  pure val FRAMES = Set("f1", "f2")
  pure val NONE = "none"
  pure val EMPTY: str -> str = TOUCHES.mapBy(_ => NONE)

  var table: str -> str
  var landing: str -> str
  var current: str

  pure def count(t: str -> str): int = TOUCHES.filter(k => t.get(k) != NONE).size()

  // What ended returns.
  pure def lifted(t: str -> str, touch: str, onScreen: str): str =
    if (MUTATION == "liftReadsCurrent") onScreen else t.get(touch)

  action init = all { table' = EMPTY, landing' = EMPTY, current' = "f1" }

  action relayout = {
    nondet f = FRAMES.oneOf()
    all { current' = f, table' = table, landing' = landing }
  }
  action land = {
    nondet touch = TOUCHES.oneOf()
    val kept = if (count(table) >= LIMIT and MUTATION != "noLimit") EMPTY else table
    all {
      table' = kept.set(touch, current),
      landing' = landing.set(touch, current),
      current' = current,
    }
  }
  action sample = {
    nondet touch = TOUCHES.oneOf()
    all {
      table.get(touch) != NONE,
      table' = if (MUTATION == "sampleOverwrites") table.set(touch, current) else table,
      landing' = landing,
      current' = current,
    }
  }
  action lift = {
    nondet touch = TOUCHES.oneOf()
    all { table' = table.set(touch, NONE), landing' = landing.set(touch, NONE), current' = current }
  }
  action removeAll = all { table' = EMPTY, landing' = landing, current' = current }
  action keepOnly = {
    nondet live = TOUCHES.powerset().oneOf()
    all {
      table' = TOUCHES.mapBy(k => if (live.contains(k)) table.get(k) else NONE),
      landing' = landing,
      current' = current,
    }
  }
  action step = any { relayout, land, sample, lift, removeAll, keepOnly }

  val storedFrameIsLanding =
    TOUCHES.forall(t => table.get(t) != NONE implies table.get(t) == landing.get(t))

  // A lift with no recorded landing gets nothing, so it is ignored.
  val liftReadsLandingOrNothing =
    TOUCHES.forall(t => {
      val read = lifted(table, t, current)
      read == NONE or read == landing.get(t)
    })

  val tableWithinLimit = count(table) <= LIMIT
}

module TouchFrames {
  import TouchFramesCore(MUTATION = "none").*
}

module SampleOverwrites {
  import TouchFramesCore(MUTATION = "sampleOverwrites").*
}

module LiftReadsCurrent {
  import TouchFramesCore(MUTATION = "liftReadsCurrent").*
}

module NoLimit {
  import TouchFramesCore(MUTATION = "noLimit").*
}
