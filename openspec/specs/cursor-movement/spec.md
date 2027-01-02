# cursor-movement Specification

## Purpose

How the space bar moves the cursor, and how the keyboard selects text that iOS does not let it highlight.

## Requirements

### Requirement: Holding the space bar still opens a joystick

Holding the space bar still for 0.3 seconds SHALL open a joystick without moving the cursor. Leaning up or down past the band SHALL move one line at once and then repeat, faster the further the thumb leans. Moving side to side inside the band SHALL move by characters and no lines.

- Implementation: tapezeKeyboard/GestureEngine.swift
- Implementation: tapezeKeyboard/KeyboardView.swift
- Test-source: Tests/GestureEngine/main.swift
- Verify: test a still hold opens the joystick with no sample
- Verify: test opening it moves nothing, so lifting still types a space
- Verify: test leaning up moves one line up at once
- Verify: test leaning down moves one line down
- Verify: test a far lean repeats faster
- Verify: test side to side inside the band scrubs characters
- Verify: test and moves no lines

#### Scenario: Lean up

- **WHEN** a thumb holds the space bar still, then leans up past the band
- **THEN** the cursor moves one line up at once

### Requirement: Moving a line keeps the column

Moving up or down a line SHALL put the cursor at the same column of the line above or below, or at the end of a shorter line. On the first line it SHALL go to the start, and on the last line to the end. A line is the text between two line breaks, and an offset counts UTF-16 units.

- Implementation: tapezeKeyboard/GestureEngine.swift
- Implementation: tapezeKeyboard/KeyboardViewController.swift
- Test-source: Tests/GestureEngine/main.swift
- Verify: test up keeps the column
- Verify: test up onto a shorter line goes to its end
- Verify: test up on the first line goes to its start
- Verify: test down keeps the column
- Verify: test down onto a shorter line goes to its end
- Verify: test down on the last line goes to its end
- Verify: test an emoji counts twice in the offset

#### Scenario: Shorter line above

- **WHEN** the cursor moves up onto a line shorter than its column
- **THEN** it goes to the end of that line

### Requirement: The keyboard selects what the cursor moved over

After Select, the selected text SHALL be the text between the mark and the cursor, and removing the selection SHALL delete exactly that text. When the selection reaches past the text iOS handed over, the keyboard SHALL treat it as unknown instead of guessing.

- Implementation: tapezeKeyboard/GestureEngine.swift
- Implementation: tapezeKeyboard/KeyboardState.swift
- Implementation: tapezeKeyboard/KeyboardViewController.swift
- Test-source: Tests/GestureEngine/main.swift
- Verify: test a fresh selection is empty
- Verify: test moving left selects what is after the cursor
- Verify: test removing it steps past it and deletes back
- Verify: test removing it deletes two characters
- Verify: test a selection past the text iOS handed over is unknown

#### Scenario: Select backwards

- **WHEN** Select is tapped and the cursor moves left over a word
- **THEN** that word is selected, and deleting removes only that word
