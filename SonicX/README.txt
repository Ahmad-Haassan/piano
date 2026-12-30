================================================================================
                   SONICX - VIRTUAL PIANO & MUSIC COMPOSER
                         EMU8086 16-bit Assembly (COM)
================================================================================

1. PROJECT OVERVIEW
--------------------------------------------------------------------------------
SonicX is an interactive virtual piano, melody recorder, and music composer
written in pure 8086 16-bit Assembly language for the EMU8086 assembler and
emulator. It compiles as a DOS .COM executable (ORG 100h) and renders a custom
neon-themed graphical user interface in VGA Mode 13h (320x200, 256 colors) via
direct video memory writes to segment 0A000h.

Audio synthesis is driven directly through the PC Speaker using the Intel
8253/8254 Programmable Interval Timer (PIT) on I/O ports 42h, 43h, and 61h.
Both keyboard input (BIOS INT 16h) and mouse input (INT 33h, when available)
are supported simultaneously inside the main non-blocking event loop.

Technical Summary:
  - Target File       : SonicX.asm
  - Architecture      : Intel 8086 (16-bit Real Mode)
  - Binary Format     : DOS .COM (ORG 100h)
  - Video Mode        : VGA Mode 13h (INT 10h, AX=0013h; restores 0003h on exit)
  - Audio Hardware    : PC Speaker + PIT 8253/8254 (Ports 42h, 43h, 61h)
  - Input Devices     : Keyboard (INT 16h) & Mouse (INT 33h)
  - Timing            : BIOS Wait (INT 15h AH=86h) & System Tick (INT 1Ah AH=00h)


2. COMPLETE FEATURE LIST
--------------------------------------------------------------------------------
- Live Virtual Piano (13 Keys):
  Play 8 white keys (C through Next C) and 5 black keys (C#, D#, F#, G#, A#)
  with real-time visual key highlighting, active note/octave readout, and
  live frequency display in Hz.

- Multi-Octave Range (Octaves 3 to 5):
  Switch across Octaves 3, 4 (default), and 5. Frequencies span from 131 Hz
  (C3) up to 1047 Hz (Next C in Octave 5, i.e., C6).

- Recording & Playback (Up to 64 Notes):
  Record live keystrokes (note index, octave, and duration per note) into
  REC_NOTES / REC_OCTAVES / REC_DURS (MAX_NOTES = 64) and play them back.
  Playback can be interrupted at any time with X or Esc.

- Music Composer Mode (Up to 64 Notes):
  Toggle Composer Mode (COMP) to build step-by-step melodies in COMP_NOTES /
  COMP_OCTAVES / COMP_DURS. Supports appending notes, deleting the last note
  (Backspace), clearing the composition (Z), and playing it back (Enter or P).

- 3 Built-In Preset Melodies:
  Play three pre-programmed melodies in the currently selected octave:
    1. Twinkle Twinkle Little Star (PRE1_NOTES / PRE1_DURS)
    2. Jingle Bells - Chorus       (PRE2_NOTES / PRE2_DURS)
    3. Ode to Joy                  (PRE3_NOTES / PRE3_DURS)

- Built-In Metronome (60 to 180 BPM):
  Adjustable tempo from 60 to 180 BPM (default 120 BPM) in 10-BPM steps.
  Uses BIOS timer ticks (INT 1Ah) to flash a visual beat indicator dot and
  emit a 1000 Hz, 25 ms click (when sound is ON).

- Sound ON/OFF & Note Duration Control:
  Mute/unmute PC speaker output (SND: ON/OFF) and adjust default note duration
  from 50 ms to 600 ms in 50 ms increments (default 200 ms).

- Dual Input Support (Keyboard & Mouse):
  Full keyboard control plus clickable piano keys and 8 graphical buttons
  when an INT 33h mouse driver is present.

- Full System Reset:
  Restore all settings (Octave 4, 200 ms duration, Sound ON, 120 BPM), clear
  active states/buffers, silence the speaker, and redraw the UI.


3. EXACT KEYBOARD MAPPING TABLE
--------------------------------------------------------------------------------
All alphabetic keys are case-insensitive (ProcessKey converts 'A'..'Z' to
lowercase).

A. Piano Keys (13 Notes: C through Next C)
  Key | Note | Index | Key Type | Oct 3 (Hz) | Oct 4 (Hz) | Oct 5 (Hz)
  ----+------+-------+----------+------------+------------+-----------
   A  |  C   |   0   | White    |    131     |    262     |    523
   W  |  C#  |   1   | Black    |    139     |    277     |    554
   S  |  D   |   2   | White    |    147     |    294     |    587
   E  |  D#  |   3   | Black    |    156     |    311     |    622
   D  |  E   |   4   | White    |    165     |    330     |    659
   F  |  F   |   5   | White    |    175     |    349     |    698
   T  |  F#  |   6   | Black    |    185     |    370     |    740
   G  |  G   |   7   | White    |    196     |    392     |    784
   Y  |  G#  |   8   | Black    |    208     |    415     |    831
   H  |  A   |   9   | White    |    220     |    440     |    880
   U  |  A#  |  10   | Black    |    233     |    466     |    932
   J  |  B   |  11   | White    |    247     |    494     |    988
   K  |  C+  |  12   | White    |    262     |    523     |   1047

B. Control & Feature Shortcuts (Matching ProcessKey)
  Key(s)          | Procedure Called    | Action
  ----------------+---------------------+--------------------------------------
  + or =          | OctaveUp            | Increase octave (max 5)
  - or _          | OctaveDown          | Decrease octave (min 3)
  [               | DurationDown        | Decrease note duration by 50 ms (min 50)
  ]               | DurationUp          | Increase note duration by 50 ms (max 600)
  M               | ToggleSound         | Toggle PC Speaker Sound ON / OFF
  R               | StartRecording      | Start recording (clears previous rec)
  X               | StopAll             | Stop recording, playback, & metronome
  P               | StartPlayback       | Play recorded notes (or composition)
  C               | ToggleComposer      | Toggle Music Composer mode ON / OFF
  N               | ToggleMetronome     | Toggle Metronome ON / OFF
  ,               | MetronomeBpmDown    | Decrease Metronome BPM by 10 (min 60)
  .               | MetronomeBpmUp      | Increase Metronome BPM by 10 (max 180)
  1               | PlayPreset (AL=1)   | Play Preset 1: Twinkle Twinkle
  2               | PlayPreset (AL=2)   | Play Preset 2: Jingle Bells
  3               | PlayPreset (AL=3)   | Play Preset 3: Ode to Joy
  V               | ResetAll            | Reset all settings & clear buffers
  Backspace       | ComposerRemoveLast  | Remove last note (Composer mode only)
  Enter           | PlayComposition     | Play composed song (Composer mode only)
  Z               | ComposerClear       | Clear composition (Composer mode only)
  Esc or Q        | (Exit to DOS)       | Silence speaker, restore Mode 03h, exit


4. MOUSE CONTROLS
--------------------------------------------------------------------------------
Mouse support is initialized via INT 33h (AX=0000h) in InitMouse and polled
in HandleMouse (INT 33h, AX=0003h). Virtual X coordinates (0..639) are halved
(SHR CX, 1) to match VGA Mode 13h width (0..319). Clicks are debounced using
MOUSE_PREV_BTN so holding the left button triggers only one action per click.

A. Piano Key Hit-Testing Priority:
  1. Black Keys Checked First (Y = 62..104):
     Because black keys visually overlap white keys, HandleMouse tests all
     5 black key bounding boxes (width 19 px, X = 42, 78, 150, 186, 222)
     before checking white keys. Clicking an overlapping region always plays
     the black key rather than the white key underneath.
  2. White Keys Checked Second (Y = 62..131):
     If no black key was hit, all 8 white key bounding boxes (width 33 px,
     X = 17, 53, 89, 125, 161, 197, 233, 269) are checked.

B. 8 Graphical Control Buttons (2 Rows x 4 Columns):
  Row 1 (Y = 137..153):
    [0] REC   (X:  10..82 ) -> StartRecording
    [1] STOP  (X:  87..159) -> StopAll
    [2] PLAY  (X: 164..236) -> StartPlayback
    [3] COMP  (X: 241..310) -> ToggleComposer

  Row 2 (Y = 157..173):
    [4] METRO (X:  10..82 ) -> ToggleMetronome
    [5] PRSET (X:  87..159) -> Cycles Preset 1 -> 2 -> 3 -> 1 and plays it
    [6] RESET (X: 164..236) -> ResetAll
    [7] EXIT  (X: 241..310) -> Exits program (returns AL=1)


5. STEP-BY-STEP INSTRUCTIONS TO COMPILE & RUN IN EMU8086
--------------------------------------------------------------------------------
1. Launch EMU8086 on Windows.
2. Click "Open" (or File -> Open) and load:
     SonicX.asm
3. Click "Compile" (to generate SonicX.com) or click "Emulate" directly.
   - Note: SonicX.asm uses ORG 100h, so EMU8086 automatically assembles it as
     a DOS .COM program.
4. In the emulator window, click "Run" (or press F9) to start SonicX.
   - The emulator opens the 320x200 VGA graphics screen showing the SonicX
     Digital Piano interface.
5. Testing Sound in EMU8086:
   - Ensure your Windows audio is unmuted and EMU8086 speaker emulation is
     enabled (EMU8086 emulates PIT port 42h/43h/61h speaker tones through
     your PC's sound output).
   - Also verify the UI shows "SND:ON" (press M if it says OFF).
   - Press A, S, D, F, G, H, J, K or 1/2/3 to hear notes and preset melodies.
   - Note: Software emulation timing in EMU8086 may run slightly slower than
     real DOSBox/hardware depending on your emulator step-delay slider; set
     the EMU8086 step delay to 0 ms (fastest) for responsive playback.
6. Testing Mouse in EMU8086:
   - Click inside the EMU8086 VGA screen window to send mouse coordinates
     to INT 33h.
   - If the EMU8086 virtual mouse driver is active, clicking the piano keys
     or the 8 control buttons triggers notes and commands directly.
   - If your EMU8086 configuration does not report a mouse (INT 33h AX !=
     FFFFh), SonicX gracefully disables mouse polling (MOUSE_AVAIL = 0) and
     all features remain 100% usable via keyboard shortcuts.


6. HARDWARE & PC SPEAKER LIMITATIONS
--------------------------------------------------------------------------------
- Monophonic Square-Wave Output:
  The IBM PC Speaker is connected to PIT 8253/8254 Channel 2 operating in
  Mode 3 (square-wave generator). It can only produce a single square-wave
  frequency at a time. Polyphonic chords (playing multiple notes at once)
  and complex instrument timbres are not supported by the hardware.

- No Hardware Volume Control:
  The PC Speaker is driven by a simple digital 1-bit gate/data signal on
  I/O port 61h (bits 0 and 1). There is no DAC or hardware volume register
  on the PC Speaker. Rather than implementing a misleading "volume slider",
  SonicX provides an honest Sound ON/OFF toggle (M) and adjustable note
  duration ([ and ], 50..600 ms) to control audio output and articulation.
================================================================================
