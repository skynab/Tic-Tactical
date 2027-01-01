---
name: run-tictactical
description: Launch, play and screenshot Tic-Tactical (the Godot game in tictactoe/). Use when asked to run, start, open or play the game, take a screenshot of it, or check a change in the real game window rather than only in the tests.
---

# Run Tic-Tactical

Needs Godot 4.6. `run.sh` looks in `$GODOT`, then PATH, then Documents,
Downloads and Desktop on Windows. Run these with the Bash tool from the repo
root.

## Open it for the user

```bash
bash .claude/skills/run-tictactical/run.sh play
```

Run it in the background: it lasts until the window is closed. It uses the
player's **real save**, so never click around in this window yourself, and don't
close it: they may be mid-run.

## Drive it yourself

Opens a real window, plays the steps, then quits. It uses a throwaway save, so
it never touches the player's progress, and several can run at once.

```bash
bash .claude/skills/run-tictactical/run.sh drive \
  "click=Start Run" type=12345 "click=Start Run" "click=Got it" \
  cell=4 wait=2 hover=ShiftLeftButton shot=C:/full/path/preview.png state
```

| Step | Does |
| --- | --- |
| `click=NAME` | Clicks a button by node name, exact text, or part of its text. An open dialog's buttons win. |
| `cell=N` | Clicks a board cell, counted from 0 at the top left, row by row. |
| `hover=NAME` | Moves the mouse onto a button (arrows preview their shift). |
| `key=KEY` | Presses a key: `key=Right`, `key=Enter`, `key=Shift+Up`, `key=Ctrl+Z`. |
| `pad=BUTTON` | Presses a gamepad button: `pad=A`, `pad=Right`, `pad=RB`, `pad=Start`; `pad=PushLeft` flicks the right stick. |
| `type=TEXT` | Fills the open dialog's text box (the run seed). |
| `newcomer` | Put it first to be offered the tutorial, as someone new is. |
| `wait=SECONDS` | Waits. The computer needs about 2 to finish its turn. |
| `shot=PATH` | Saves a PNG. Use a full `C:/...` path in the scratchpad, not the repo. |
| `state` | Prints the visible labels, the board and every clickable button. |

- Arrows are `ShiftUpButton`, `ShiftDownButton`, `ShiftLeftButton` and
  `ShiftRightButton`; the map is `RunMapButton`, and
  the stops you can pick on it are `MapStop0`, `MapStop1`, ... Use `state` to find others.
- A run round usually opens with a popup over the board: `"click=Got it"`.
- `click` and `cell` wait up to 8 seconds for the button to be enabled and
  uncovered. A step that can't be done prints why, prints the state, and exits 1.
- Success is exit 0 with `DRIVE OK` as the last step's result. **Look at the
  screenshots**: a drawing mistake doesn't fail a drive.
- Fix the seed when comparing before and after. The same seed deals the same run.
- The whole drive is stopped after 90 seconds; set `DRIVE_TIMEOUT` for longer.

This doesn't replace the tests, which are under "Running Tests" in `README.md`.
