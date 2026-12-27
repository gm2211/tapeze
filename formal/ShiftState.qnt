// Shift and caps lock, mirroring ShiftLogic (tapezeKeyboard/KeyboardLayout.swift),
// which KeyboardState (tapezeKeyboard/KeyboardState.swift) applies.
//
//   isShifted, isCapsLocked, isAutomatic      -> shifted, caps, auto
//   toggle() / toggleShift()                  -> toggleShift
//   characterInserted() / afterCharacterInserted() -> typeCharacter
//   autocapitalize(_:) / updateAutocapitalization(before:) -> autocap(shouldShift)
//   KeyboardState.resetLearningPreview()      -> reset
//
// The native gesture suite replays the same rules over every sequence of up to
// five steps ("caps lock is always shifted" and the tests beside it).
//
// `shouldShift` stands for shouldAutocapitalize(context, mode), left free here.
// Each action is a pure function, so a property can ask what an action would do
// from every reachable state.
//
// ShiftState is the real design. The other modules each carry one deliberate
// mutation, to show that the matching property can fail.
module ShiftCore {
  // "none", "typingDropsShiftUnderCaps", "noAutomaticBranch",
  // "typingClearsCaps", "autocapOverridesManual", "toggleKeepsAutomatic"
  const MUTATION: str

  type Shift = { shifted: bool, caps: bool, auto: bool }

  pure val OFF: Shift = { shifted: false, caps: false, auto: false }

  pure def toggled(s: Shift): Shift = {
    val result =
      if (s.caps) { ...s, caps: false, shifted: false }
      else if (s.shifted and s.auto and MUTATION != "noAutomaticBranch") { ...s, shifted: false }
      else if (s.shifted) { ...s, caps: true }
      else { ...s, shifted: true }
    if (MUTATION == "toggleKeepsAutomatic") result else { ...result, auto: false }
  }

  pure def typed(s: Shift): Shift = {
    val unshift = s.shifted and (not(s.caps) or MUTATION == "typingDropsShiftUnderCaps")
    val result = if (unshift) { ...s, shifted: false } else s
    val cleared = if (MUTATION == "typingClearsCaps") { ...result, caps: false } else result
    { ...cleared, auto: false }
  }

  pure def autocapped(s: Shift, shouldShift: bool): Shift =
    if (s.caps) s
    else if (s.shifted and not(s.auto) and MUTATION != "autocapOverridesManual") s
    else { ...s, shifted: shouldShift, auto: shouldShift }

  var state: Shift

  action init = state' = OFF
  action toggleShift = state' = toggled(state)
  action typeCharacter = state' = typed(state)
  action autocap = {
    nondet shouldShift = Set(true, false).oneOf()
    state' = autocapped(state, shouldShift)
  }
  action reset = state' = OFF
  action step = any { toggleShift, typeCharacter, autocap, reset }

  val capsImpliesShifted = state.caps implies state.shifted

  val automaticImpliesShifted = state.auto implies (state.shifted and not(state.caps))

  val automaticShiftDismissesOnTap =
    state.auto implies toggled(state) == OFF

  val typingKeepsCapsLock =
    state.caps implies (typed(state).caps and typed(state).shifted)

  val autocapKeepsManualShift =
    (state.shifted and not(state.auto)) implies
      Set(true, false).forall(v => autocapped(state, v) == state)
}

module ShiftState {
  import ShiftCore(MUTATION = "none").*
}

module TypingDropsShiftUnderCaps {
  import ShiftCore(MUTATION = "typingDropsShiftUnderCaps").*
}

module NoAutomaticBranch {
  import ShiftCore(MUTATION = "noAutomaticBranch").*
}

module TypingClearsCaps {
  import ShiftCore(MUTATION = "typingClearsCaps").*
}

module AutocapOverridesManual {
  import ShiftCore(MUTATION = "autocapOverridesManual").*
}

module ToggleKeepsAutomatic {
  import ShiftCore(MUTATION = "toggleKeepsAutomatic").*
}
