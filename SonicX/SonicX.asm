; ============================================================================
; SONICX - VIRTUAL PIANO & MUSIC COMPOSER
; ============================================================================
; Architecture : 8086 (16-bit), Pure Assembly Language
; Assembler    : EMU8086 (COM Format, ORG 100h)
; Video Mode   : VGA Mode 13h (320x200, 256 colors)
; Audio        : PC Speaker via PIT 8253/8254 (Ports 42h, 43h, 61h)
; Input        : Keyboard (INT 16h) & Mouse (INT 33h, if available)
; ============================================================================

ORG 100h

JMP START

; ============================================================================
; MACROS
; ============================================================================

; Macro to save general-purpose registers on stack
SAVE_REGS MACRO
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI
    PUSH DI
ENDM

; Macro to restore general-purpose registers from stack
RESTORE_REGS MACRO
    POP DI
    POP SI
    POP DX
    POP CX
    POP BX
    POP AX
ENDM

; Macro to set text cursor position in Mode 13h (row, col)
SET_CURSOR MACRO row, col
    PUSH AX
    PUSH BX
    PUSH DX
    MOV AH, 02h
    MOV BH, 00h
    MOV DH, row
    MOV DL, col
    INT 10h
    POP DX
    POP BX
    POP AX
ENDM

; Macro to print a '$' terminated string in Mode 13h with specific color
PRINT_COLOR_STR MACRO str_addr, color
    PUSH SI
    PUSH AX
    MOV SI, OFFSET str_addr
    MOV BL, color
    CALL PrintStringColor
    POP AX
    POP SI
ENDM

; ============================================================================
; CONSTANTS & PALETTE COLORS (VGA Mode 13h Standard Palette)
; ============================================================================
VGA_SEG         EQU 0A000h
SCREEN_W        EQU 320
SCREEN_H        EQU 200

COL_BLACK       EQU 00h
COL_DARK_BLUE   EQU 01h
COL_DARK_PURPLE EQU 05h
COL_LIGHT_GRAY  EQU 07h
COL_DARK_GRAY   EQU 08h
COL_NEON_BLUE   EQU 09h
COL_BRIGHT_GRN  EQU 0Ah
COL_NEON_CYAN   EQU 0Bh
COL_BRIGHT_RED  EQU 0Ch
COL_NEON_PURPLE EQU 0Dh
COL_YELLOW      EQU 0Eh
COL_WHITE       EQU 0Fh

MAX_NOTES       EQU 64
MIN_OCTAVE      EQU 3
MAX_OCTAVE      EQU 5

; ============================================================================
; DATA SECTION
; ============================================================================

; --- UI Strings ---
STR_TITLE       DB 'SONICX DIGITAL PIANO$'
STR_OCT_LBL     DB 'OCT:$'
STR_NOTE_LBL    DB 'NOTE:$'
STR_SND_LBL     DB 'SND:$'
STR_ON          DB 'ON $'
STR_OFF         DB 'OFF$'
STR_FREQ_LBL    DB 'FREQ:$'
STR_HZ          DB 'Hz$'
STR_DUR_LBL     DB 'DUR:$'
STR_MS          DB 'ms$'
STR_BPM_LBL     DB 'BPM:$'
STR_REC_LBL     DB 'REC:$'
STR_PLAY_LBL    DB 'PLAY:$'
STR_IDLE        DB 'IDLE$'
STR_ACTIVE      DB 'ON  $'
STR_COMP_LBL    DB 'COMP:$'
STR_MET_LBL     DB 'MET:$'
STR_EMPTY       DB 'NONE$'
STR_FULL        DB 'FULL$'
STR_DASH        DB '-- $'

; --- Button Labels ---
STR_BTN_REC     DB 'REC$'
STR_BTN_STOP    DB 'STOP$'
STR_BTN_PLAY    DB 'PLAY$'
STR_BTN_COMP    DB 'COMP$'
STR_BTN_METRO   DB 'METRO$'
STR_BTN_PRSET   DB 'PRSET$'
STR_BTN_RESET   DB 'RESET$'
STR_BTN_EXIT    DB 'EXIT$'

; --- Footer Shortcuts ---
STR_FOOT1       DB 'A-K/W-U:Play +/-:Oct [/]:Dur M:Sound$'
STR_FOOT2       DB 'R:Rec P:Play X:Stop C:Cmp N:Met 1-3:Pre$'

; --- Note Names (3 chars each, null-free, '$' terminated) ---
NOTE_NAMES      DB 'C $', 'C#$', 'D $', 'D#$', 'E $', 'F $', 'F#$'
                DB 'G $', 'G#$', 'A $', 'A#$', 'B $', 'C $'

; --- Frequency Lookup Table (Hz) for Octaves 3, 4, 5 (13 notes each) ---
; Indices 0..12: C, C#, D, D#, E, F, F#, G, G#, A, A#, B, Next C
FREQ_TABLE      DW 131, 139, 147, 156, 165, 175, 185, 196, 208, 220, 233, 247, 262
                DW 262, 277, 294, 311, 330, 349, 370, 392, 415, 440, 466, 494, 523
                DW 523, 554, 587, 622, 659, 698, 740, 784, 831, 880, 932, 988, 1047

; --- Piano Key Mapping & Geometry ---
; White keys: 8 keys (indices in 0..12): 0(C), 2(D), 4(E), 5(F), 7(G), 9(A), 11(B), 12(C+)
WHITE_NOTE_IDX  DB 0, 2, 4, 5, 7, 9, 11, 12
WHITE_KEY_X     DW 17, 53, 89, 125, 161, 197, 233, 269
WHITE_KEY_COLS  DB 4, 8, 13, 17, 22, 26, 31, 35
WHITE_KEY_CHARS DB 'A', 'S', 'D', 'F', 'G', 'H', 'J', 'K'

; Black keys: 5 keys (indices in 0..12): 1(C#), 3(D#), 6(F#), 8(G#), 10(A#)
BLACK_NOTE_IDX  DB 1, 3, 6, 8, 10
BLACK_KEY_X     DW 42, 78, 150, 186, 222
BLACK_KEY_COLS  DB 6, 11, 20, 24, 29
BLACK_KEY_CHARS DB 'W', 'E', 'T', 'Y', 'U'

; Keyboard scan/ASCII lookup for 13 notes (lowercase & uppercase handled)
PIANO_ASCII     DB 'a', 'w', 's', 'e', 'd', 'f', 't', 'g', 'y', 'h', 'u', 'j', 'k'

; --- Control Buttons Geometry (8 buttons: 2 rows x 4 cols) ---
BTN_X1          DW 10, 87, 164, 241, 10, 87, 164, 241
BTN_Y1          DW 137, 137, 137, 137, 157, 157, 157, 157
BTN_X2          DW 82, 159, 236, 310, 82, 159, 236, 310
BTN_Y2          DW 153, 153, 153, 153, 173, 173, 173, 173

; --- Application State Variables ---
CUR_OCTAVE      DB 4
CUR_NOTE        DB 0FFh         ; 0FFh = none
CUR_FREQ        DW 0
CUR_DUR         DW 200          ; Default 200 ms
SOUND_ON        DB 1            ; 1 = ON, 0 = OFF

REC_ACTIVE      DB 0            ; 1 = Recording
REC_COUNT       DB 0
REC_NOTES       DB MAX_NOTES DUP(0)
REC_OCTAVES     DB MAX_NOTES DUP(0)
REC_DURS        DW MAX_NOTES DUP(0)

COMP_MODE       DB 0            ; 1 = Composer Mode active
COMP_COUNT      DB 0
COMP_NOTES      DB MAX_NOTES DUP(0)
COMP_OCTAVES    DB MAX_NOTES DUP(0)
COMP_DURS       DW MAX_NOTES DUP(0)

PLAY_ACTIVE     DB 0            ; 1 = Playing back
MET_ACTIVE      DB 0            ; 1 = Metronome ON
MET_BPM         DW 120          ; 60..180
MET_BEAT_STATE  DB 0            ; Visual toggle 0/1
MET_LAST_TICK   DW 0
MET_TICK_INT    DW 9            ; Ticks between beats (~18.2 / (BPM/60))

PRESET_SEL      DB 0            ; Cycles 1, 2, 3 on button click
MOUSE_AVAIL     DB 0            ; 1 = INT 33h mouse detected
MOUSE_PREV_BTN  DB 0            ; Debounce mouse clicks

; Drawing scratch variables
RECT_X1         DW 0
RECT_Y1         DW 0
RECT_X2         DW 0
RECT_Y2         DW 0
RECT_COL        DB 0

; --- Preset Melodies (Note index 0..12, FFh = end; Duration in ms) ---
; 1. Twinkle Twinkle Little Star
PRE1_NOTES      DB 0, 0, 7, 7, 9, 9, 7, 5, 5, 4, 4, 2, 2, 0
                DB 7, 7, 5, 5, 4, 4, 2, 7, 7, 5, 5, 4, 4, 2
                DB 0, 0, 7, 7, 9, 9, 7, 5, 5, 4, 4, 2, 2, 0, 0FFh
PRE1_DURS       DW 250,250,250,250,250,250,500, 250,250,250,250,250,250,500
                DW 250,250,250,250,250,250,500, 250,250,250,250,250,250,500
                DW 250,250,250,250,250,250,500, 250,250,250,250,250,250,500

; 2. Jingle Bells (Chorus)
PRE2_NOTES      DB 4, 4, 4, 4, 4, 4, 4, 7, 0, 2, 4
                DB 5, 5, 5, 5, 5, 4, 4, 4, 4, 2, 2, 4, 2, 7, 0FFh
PRE2_DURS       DW 220,220,440, 220,220,440, 220,220,300,150,500
                DW 220,220,220,220, 220,220,220,220, 220,220,220,220, 440,500

; 3. Ode to Joy
PRE3_NOTES      DB 4, 4, 5, 7, 7, 5, 4, 2, 0, 0, 2, 4, 4, 2, 2
                DB 4, 4, 5, 7, 7, 5, 4, 2, 0, 0, 2, 4, 2, 0, 0, 0FFh
PRE3_DURS       DW 250,250,250,250, 250,250,250,250, 250,250,250,250, 350,150,500
                DW 250,250,250,250, 250,250,250,250, 250,250,250,250, 350,150,500

; ============================================================================
; MAIN PROGRAM
; ============================================================================
START:
    ; Initialize segment registers for COM model
    MOV AX, CS
    MOV DS, AX
    MOV ES, AX

    ; Initialize graphics and UI
    CALL SetGraphicsMode
    CALL InitMouse
    CALL UpdateScreen

MAIN_LOOP:
    ; Handle Metronome tick if active
    CMP MET_ACTIVE, 1
    JNE SKIP_MET_CHECK
    CALL CheckMetronome
SKIP_MET_CHECK:

    ; Check Mouse if available
    CMP MOUSE_AVAIL, 1
    JNE SKIP_MOUSE_CHECK
    CALL HandleMouse
    CMP AL, 1                   ; Exit requested via mouse?
    JE EXIT_PROGRAM
SKIP_MOUSE_CHECK:

    ; Non-blocking keyboard check
    CALL ReadKeyboardNonBlock
    CMP AL, 0
    JE MAIN_LOOP

    ; Process key in AL (AH has scan code)
    CALL ProcessKey
    CMP AL, 0FFh                ; 0FFh = Exit requested
    JE EXIT_PROGRAM

    JMP MAIN_LOOP

EXIT_PROGRAM:
    CALL SpeakerOff
    ; Hide mouse if present
    CMP MOUSE_AVAIL, 1
    JNE SKIP_MOUSE_HIDE
    MOV AX, 0002h
    INT 33h
SKIP_MOUSE_HIDE:
    ; Restore 80x25 text mode (Mode 03h)
    MOV AX, 0003h
    INT 10h
    ; Exit to DOS
    MOV AX, 4C00h
    INT 21h

; ============================================================================
; GRAPHICAL PROCEDURES
; ============================================================================

; SetGraphicsMode: Enter VGA Mode 13h (320x200, 256 colors)
SetGraphicsMode PROC
    MOV AX, 0013h
    INT 10h
    RET
SetGraphicsMode ENDP

; UpdateScreen: Full UI redraw
UpdateScreen PROC
    CALL HideMouseCursor
    CALL DrawBackground
    CALL DrawBorder
    CALL DrawHeader
    CALL DisplayStatus
    CALL DrawPiano
    CALL DrawControlPanel
    CALL DrawFooter
    CALL ShowMouseCursor
    RET
UpdateScreen ENDP

; DrawBackground: Fill screen with dark black/blue backdrop
DrawBackground PROC
    SAVE_REGS
    MOV AX, VGA_SEG
    MOV ES, AX
    XOR DI, DI
    MOV CX, 32000               ; 64000 bytes = 32000 words
    MOV AX, 0000h               ; Color 00h (Black)
    REP STOSW
    RESTORE_REGS
    RET
DrawBackground ENDP

; DrawBorder: Draw double neon border (Purple outer, Cyan inner)
DrawBorder PROC
    SAVE_REGS
    MOV RECT_X1, 0
    MOV RECT_Y1, 0
    MOV RECT_X2, 319
    MOV RECT_Y2, 199
    MOV RECT_COL, COL_NEON_PURPLE
    CALL DrawBoxOutline

    MOV RECT_X1, 2
    MOV RECT_Y1, 2
    MOV RECT_X2, 317
    MOV RECT_Y2, 197
    MOV RECT_COL, COL_NEON_CYAN
    CALL DrawBoxOutline
    RESTORE_REGS
    RET
DrawBorder ENDP

; DrawHeader: Draw title bar and "SONICX DIGITAL PIANO"
DrawHeader PROC
    SAVE_REGS
    MOV RECT_X1, 4
    MOV RECT_Y1, 4
    MOV RECT_X2, 315
    MOV RECT_Y2, 21
    MOV RECT_COL, COL_DARK_PURPLE
    CALL DrawRectangle

    ; Bottom accent line
    MOV RECT_X1, 4
    MOV RECT_Y1, 22
    MOV RECT_X2, 315
    MOV RECT_Y2, 22
    MOV RECT_COL, COL_NEON_CYAN
    CALL DrawRectangle

    SET_CURSOR 1, 10
    PRINT_COLOR_STR STR_TITLE, COL_WHITE
    RESTORE_REGS
    RET
DrawHeader ENDP

; DrawFooter: Draw keyboard shortcut hints at bottom
DrawFooter PROC
    SAVE_REGS
    MOV RECT_X1, 4
    MOV RECT_Y1, 175
    MOV RECT_X2, 315
    MOV RECT_Y2, 195
    MOV RECT_COL, COL_DARK_PURPLE
    CALL DrawRectangle

    SET_CURSOR 22, 1
    PRINT_COLOR_STR STR_FOOT1, COL_NEON_CYAN
    SET_CURSOR 23, 1
    PRINT_COLOR_STR STR_FOOT2, COL_WHITE
    RESTORE_REGS
    RET
DrawFooter ENDP

; DrawRectangle: Fill rectangle (RECT_X1..RECT_X2, RECT_Y1..RECT_Y2) with RECT_COL
; Uses direct VGA memory access at 0A000h and LOOP instruction
DrawRectangle PROC
    SAVE_REGS
    MOV AX, VGA_SEG
    MOV ES, AX

    MOV CX, RECT_Y2
    SUB CX, RECT_Y1
    INC CX                      ; Height in CX
    MOV DX, RECT_Y1             ; Current Y

RECT_ROW_LOOP:
    PUSH CX
    ; Compute DI = Y * 320 + RECT_X1 using shifts (320 = 256 + 64)
    MOV AX, DX
    MOV CL, 8
    SHL AX, CL                  ; AX = Y * 256
    MOV BX, DX
    MOV CL, 6
    SHL BX, CL                  ; BX = Y * 64
    ADD AX, BX                  ; AX = Y * 320
    ADD AX, RECT_X1
    MOV DI, AX

    MOV CX, RECT_X2
    SUB CX, RECT_X1
    INC CX                      ; Width in CX
    MOV AL, RECT_COL
    REP STOSB

    INC DX
    POP CX
    LOOP RECT_ROW_LOOP

    RESTORE_REGS
    RET
DrawRectangle ENDP

; DrawBoxOutline: Draw 1px hollow rectangle outline
DrawBoxOutline PROC
    SAVE_REGS
    MOV AX, VGA_SEG
    MOV ES, AX

    ; Top horizontal line (Y = RECT_Y1)
    MOV AX, RECT_Y1
    CALL CalcRowOffset
    ADD AX, RECT_X1
    MOV DI, AX
    MOV CX, RECT_X2
    SUB CX, RECT_X1
    INC CX
    MOV AL, RECT_COL
    REP STOSB

    ; Bottom horizontal line (Y = RECT_Y2)
    MOV AX, RECT_Y2
    CALL CalcRowOffset
    ADD AX, RECT_X1
    MOV DI, AX
    MOV CX, RECT_X2
    SUB CX, RECT_X1
    INC CX
    MOV AL, RECT_COL
    REP STOSB

    ; Left & Right vertical lines
    MOV CX, RECT_Y2
    SUB CX, RECT_Y1
    INC CX
    MOV DX, RECT_Y1
BOX_VERT_LOOP:
    MOV AX, DX
    CALL CalcRowOffset
    MOV BX, AX
    MOV AL, RECT_COL
    MOV DI, BX
    ADD DI, RECT_X1
    MOV ES:[DI], AL
    MOV DI, BX
    ADD DI, RECT_X2
    MOV ES:[DI], AL
    INC DX
    LOOP BOX_VERT_LOOP

    RESTORE_REGS
    RET
DrawBoxOutline ENDP

; CalcRowOffset: Input AX = Y, Output AX = Y * 320
CalcRowOffset PROC
    PUSH BX
    PUSH CX
    MOV BX, AX
    MOV CL, 8
    SHL AX, CL
    MOV CL, 6
    SHL BX, CL
    ADD AX, BX
    POP CX
    POP BX
    RET
CalcRowOffset ENDP

; DrawPiano: Draw all white keys then all black keys
DrawPiano PROC
    CALL DrawWhiteKeys
    CALL DrawBlackKeys
    RET
DrawPiano ENDP

; DrawWhiteKeys: Draw 8 white keys (C..C+) with labels
DrawWhiteKeys PROC
    SAVE_REGS
    XOR SI, SI                  ; Key index 0..7
DWK_LOOP:
    MOV BX, SI
    SHL BX, 1                   ; Word index
    MOV AX, WHITE_KEY_X[BX]
    MOV RECT_X1, AX
    ADD AX, 33
    MOV RECT_X2, AX
    MOV RECT_Y1, 62
    MOV RECT_Y2, 131
    MOV RECT_COL, COL_WHITE
    CALL DrawRectangle

    MOV RECT_COL, COL_LIGHT_GRAY
    CALL DrawBoxOutline

    ; Draw keyboard letter at row 15
    MOV DL, WHITE_KEY_COLS[SI]
    MOV DH, 15
    MOV AH, 02h
    MOV BH, 00h
    INT 10h

    MOV AL, WHITE_KEY_CHARS[SI]
    MOV AH, 0Eh
    MOV BH, 00h
    MOV BL, COL_DARK_BLUE
    INT 10h

    INC SI
    CMP SI, 8
    JL DWK_LOOP
    RESTORE_REGS
    RET
DrawWhiteKeys ENDP

; DrawBlackKeys: Draw 5 black keys (C#, D#, F#, G#, A#) with labels
DrawBlackKeys PROC
    SAVE_REGS
    XOR SI, SI                  ; Key index 0..4
DBK_LOOP:
    MOV BX, SI
    SHL BX, 1
    MOV AX, BLACK_KEY_X[BX]
    MOV RECT_X1, AX
    ADD AX, 19
    MOV RECT_X2, AX
    MOV RECT_Y1, 62
    MOV RECT_Y2, 104
    MOV RECT_COL, COL_BLACK
    CALL DrawRectangle

    MOV RECT_COL, COL_NEON_BLUE
    CALL DrawBoxOutline

    ; Draw keyboard letter at row 9
    MOV DL, BLACK_KEY_COLS[SI]
    MOV DH, 9
    MOV AH, 02h
    MOV BH, 00h
    INT 10h

    MOV AL, BLACK_KEY_CHARS[SI]
    MOV AH, 0Eh
    MOV BH, 00h
    MOV BL, COL_NEON_CYAN
    INT 10h

    INC SI
    CMP SI, 5
    JL DBK_LOOP
    RESTORE_REGS
    RET
DrawBlackKeys ENDP

; HighlightKey: Highlight note AL (0..12) in Yellow/Neon Purple
HighlightKey PROC
    SAVE_REGS
    CALL HideMouseCursor
    MOV BL, AL
    CALL IsBlackNote            ; Returns CF=1 if black, SI = sub-index
    JC HK_BLACK

    ; Highlight White Key (sub-index in SI = 0..7)
    MOV BX, SI
    SHL BX, 1
    MOV AX, WHITE_KEY_X[BX]
    MOV RECT_X1, AX
    ADD AX, 33
    MOV RECT_X2, AX
    MOV RECT_Y1, 62
    MOV RECT_Y2, 131
    MOV RECT_COL, COL_YELLOW
    CALL DrawRectangle
    MOV RECT_COL, COL_NEON_PURPLE
    CALL DrawBoxOutline

    ; Redraw letter
    MOV DL, WHITE_KEY_COLS[SI]
    MOV DH, 15
    MOV AH, 02h
    MOV BH, 00h
    INT 10h
    MOV AL, WHITE_KEY_CHARS[SI]
    MOV AH, 0Eh
    MOV BL, COL_DARK_BLUE
    INT 10h

    ; Redraw black keys so they stay on top of white keys
    CALL DrawBlackKeys
    JMP HK_DONE

HK_BLACK:
    MOV BX, SI
    SHL BX, 1
    MOV AX, BLACK_KEY_X[BX]
    MOV RECT_X1, AX
    ADD AX, 19
    MOV RECT_X2, AX
    MOV RECT_Y1, 62
    MOV RECT_Y2, 104
    MOV RECT_COL, COL_NEON_PURPLE
    CALL DrawRectangle
    MOV RECT_COL, COL_YELLOW
    CALL DrawBoxOutline

    MOV DL, BLACK_KEY_COLS[SI]
    MOV DH, 9
    MOV AH, 02h
    MOV BH, 00h
    INT 10h
    MOV AL, BLACK_KEY_CHARS[SI]
    MOV AH, 0Eh
    MOV BL, COL_WHITE
    INT 10h

HK_DONE:
    CALL ShowMouseCursor
    RESTORE_REGS
    RET
HighlightKey ENDP

; RestoreKey: Restore note AL (0..12) to normal color
RestoreKey PROC
    SAVE_REGS
    CALL HideMouseCursor
    MOV BL, AL
    CALL IsBlackNote
    JC RK_BLACK

    MOV BX, SI
    SHL BX, 1
    MOV AX, WHITE_KEY_X[BX]
    MOV RECT_X1, AX
    ADD AX, 33
    MOV RECT_X2, AX
    MOV RECT_Y1, 62
    MOV RECT_Y2, 131
    MOV RECT_COL, COL_WHITE
    CALL DrawRectangle
    MOV RECT_COL, COL_LIGHT_GRAY
    CALL DrawBoxOutline

    MOV DL, WHITE_KEY_COLS[SI]
    MOV DH, 15
    MOV AH, 02h
    MOV BH, 00h
    INT 10h
    MOV AL, WHITE_KEY_CHARS[SI]
    MOV AH, 0Eh
    MOV BL, COL_DARK_BLUE
    INT 10h

    CALL DrawBlackKeys
    JMP RK_DONE

RK_BLACK:
    MOV BX, SI
    SHL BX, 1
    MOV AX, BLACK_KEY_X[BX]
    MOV RECT_X1, AX
    ADD AX, 19
    MOV RECT_X2, AX
    MOV RECT_Y1, 62
    MOV RECT_Y2, 104
    MOV RECT_COL, COL_BLACK
    CALL DrawRectangle
    MOV RECT_COL, COL_NEON_BLUE
    CALL DrawBoxOutline

    MOV DL, BLACK_KEY_COLS[SI]
    MOV DH, 9
    MOV AH, 02h
    MOV BH, 00h
    INT 10h
    MOV AL, BLACK_KEY_CHARS[SI]
    MOV AH, 0Eh
    MOV BL, COL_NEON_CYAN
    INT 10h

RK_DONE:
    CALL ShowMouseCursor
    RESTORE_REGS
    RET
RestoreKey ENDP

; IsBlackNote: Input BL = note (0..12).
; Output: CF=1 if black (SI=0..4), CF=0 if white (SI=0..7)
IsBlackNote PROC
    PUSH CX
    XOR SI, SI
    MOV CX, 5
IBN_CHK_B:
    CMP BL, BLACK_NOTE_IDX[SI]
    JE IBN_IS_B
    INC SI
    LOOP IBN_CHK_B

    XOR SI, SI
    MOV CX, 8
IBN_CHK_W:
    CMP BL, WHITE_NOTE_IDX[SI]
    JE IBN_IS_W
    INC SI
    LOOP IBN_CHK_W

IBN_IS_W:
    CLC
    POP CX
    RET
IBN_IS_B:
    STC
    POP CX
    RET
IsBlackNote ENDP

; DrawControlPanel: Draw 8 graphical buttons
DrawControlPanel PROC
    SAVE_REGS
    XOR SI, SI
DCP_LOOP:
    MOV BX, SI
    SHL BX, 1
    MOV AX, BTN_X1[BX]
    MOV RECT_X1, AX
    MOV AX, BTN_Y1[BX]
    MOV RECT_Y1, AX
    MOV AX, BTN_X2[BX]
    MOV RECT_X2, AX
    MOV AX, BTN_Y2[BX]
    MOV RECT_Y2, AX
    MOV RECT_COL, COL_DARK_BLUE
    CALL DrawRectangle
    MOV RECT_COL, COL_NEON_BLUE
    CALL DrawBoxOutline
    INC SI
    CMP SI, 8
    JL DCP_LOOP

    ; Print button labels
    SET_CURSOR 17, 4
    PRINT_COLOR_STR STR_BTN_REC, COL_BRIGHT_RED
    SET_CURSOR 17, 13
    PRINT_COLOR_STR STR_BTN_STOP, COL_WHITE
    SET_CURSOR 17, 23
    PRINT_COLOR_STR STR_BTN_PLAY, COL_BRIGHT_GRN
    SET_CURSOR 17, 32
    PRINT_COLOR_STR STR_BTN_COMP, COL_YELLOW

    SET_CURSOR 20, 3
    PRINT_COLOR_STR STR_BTN_METRO, COL_NEON_CYAN
    SET_CURSOR 20, 12
    PRINT_COLOR_STR STR_BTN_PRSET, COL_NEON_PURPLE
    SET_CURSOR 20, 22
    PRINT_COLOR_STR STR_BTN_RESET, COL_WHITE
    SET_CURSOR 20, 32
    PRINT_COLOR_STR STR_BTN_EXIT, COL_BRIGHT_RED

    RESTORE_REGS
    RET
DrawControlPanel ENDP

; DisplayStatus: Redraw entire status panel (rows 3..5)
DisplayStatus PROC
    SAVE_REGS
    MOV RECT_X1, 6
    MOV RECT_Y1, 24
    MOV RECT_X2, 313
    MOV RECT_Y2, 55
    MOV RECT_COL, COL_DARK_BLUE
    CALL DrawRectangle
    MOV RECT_COL, COL_NEON_BLUE
    CALL DrawBoxOutline

    CALL DisplayOctave
    CALL DisplayNote
    CALL DisplaySoundAndDur
    CALL DisplayRecPlayStatus
    RESTORE_REGS
    RET
DisplayStatus ENDP

; DisplayOctave: Print OCT: X
DisplayOctave PROC
    SAVE_REGS
    SET_CURSOR 3, 2
    PRINT_COLOR_STR STR_OCT_LBL, COL_NEON_CYAN
    MOV AL, CUR_OCTAVE
    ADD AL, '0'
    MOV AH, 0Eh
    MOV BH, 00h
    MOV BL, COL_YELLOW
    INT 10h
    RESTORE_REGS
    RET
DisplayOctave ENDP

; DisplayNote: Print NOTE: XX and FREQ: XXXX Hz
DisplayNote PROC
    SAVE_REGS
    SET_CURSOR 3, 13
    PRINT_COLOR_STR STR_NOTE_LBL, COL_NEON_CYAN

    CMP CUR_NOTE, 0FFh
    JNE DN_HAS_NOTE
    PRINT_COLOR_STR STR_DASH, COL_LIGHT_GRAY
    JMP DN_FREQ

DN_HAS_NOTE:
    ; Compute index in NOTE_NAMES (3 bytes per entry)
    XOR AX, AX
    MOV AL, CUR_NOTE
    MOV BL, 3
    MUL BL
    MOV SI, OFFSET NOTE_NAMES
    ADD SI, AX
    MOV BL, COL_YELLOW
    CALL PrintStringColor

    ; Print octave digit (if note == 12, octave + 1)
    MOV AL, CUR_OCTAVE
    CMP CUR_NOTE, 12
    JNE DN_OCT_OK
    INC AL
DN_OCT_OK:
    ADD AL, '0'
    MOV AH, 0Eh
    MOV BH, 00h
    MOV BL, COL_YELLOW
    INT 10h

DN_FREQ:
    SET_CURSOR 4, 2
    PRINT_COLOR_STR STR_FREQ_LBL, COL_NEON_CYAN
    MOV AX, CUR_FREQ
    MOV BL, COL_WHITE
    CALL PrintNumber4
    PRINT_COLOR_STR STR_HZ, COL_LIGHT_GRAY
    RESTORE_REGS
    RET
DisplayNote ENDP

; DisplaySoundAndDur: Print SND:ON/OFF, DUR:XXXms, BPM:XXX
DisplaySoundAndDur PROC
    SAVE_REGS
    SET_CURSOR 3, 27
    PRINT_COLOR_STR STR_SND_LBL, COL_NEON_CYAN
    CMP SOUND_ON, 1
    JE DSD_ON
    PRINT_COLOR_STR STR_OFF, COL_BRIGHT_RED
    JMP DSD_DUR
DSD_ON:
    PRINT_COLOR_STR STR_ON, COL_BRIGHT_GRN

DSD_DUR:
    SET_CURSOR 4, 15
    PRINT_COLOR_STR STR_DUR_LBL, COL_NEON_CYAN
    MOV AX, CUR_DUR
    MOV BL, COL_WHITE
    CALL PrintNumber3
    PRINT_COLOR_STR STR_MS, COL_LIGHT_GRAY

    SET_CURSOR 4, 27
    PRINT_COLOR_STR STR_BPM_LBL, COL_NEON_CYAN
    MOV AX, MET_BPM
    MOV BL, COL_WHITE
    CALL PrintNumber3
    RESTORE_REGS
    RET
DisplaySoundAndDur ENDP

; DisplayRecPlayStatus: Print REC/COMP count, PLAY, MET
DisplayRecPlayStatus PROC
    SAVE_REGS
    SET_CURSOR 5, 2
    CMP COMP_MODE, 1
    JE DRP_COMP_MODE

    PRINT_COLOR_STR STR_REC_LBL, COL_NEON_CYAN
    CMP REC_ACTIVE, 1
    JE DRP_REC_ON
    PRINT_COLOR_STR STR_OFF, COL_LIGHT_GRAY
    JMP DRP_REC_CNT
DRP_REC_ON:
    PRINT_COLOR_STR STR_ACTIVE, COL_BRIGHT_RED

DRP_REC_CNT:
    MOV AL, '('
    MOV AH, 0Eh
    MOV BL, COL_WHITE
    INT 10h
    XOR AX, AX
    MOV AL, REC_COUNT
    CALL PrintNumber2
    MOV AL, ')'
    MOV AH, 0Eh
    MOV BL, COL_WHITE
    INT 10h
    JMP DRP_PLAY

DRP_COMP_MODE:
    PRINT_COLOR_STR STR_COMP_LBL, COL_YELLOW
    XOR AX, AX
    MOV AL, COMP_COUNT
    MOV BL, COL_YELLOW
    CALL PrintNumber2
    MOV AL, '/'
    MOV AH, 0Eh
    MOV BL, COL_LIGHT_GRAY
    INT 10h
    MOV AX, MAX_NOTES
    MOV BL, COL_LIGHT_GRAY
    CALL PrintNumber2

DRP_PLAY:
    SET_CURSOR 5, 17
    PRINT_COLOR_STR STR_PLAY_LBL, COL_NEON_CYAN
    CMP PLAY_ACTIVE, 1
    JE DRP_PLAY_ON
    PRINT_COLOR_STR STR_IDLE, COL_LIGHT_GRAY
    JMP DRP_MET
DRP_PLAY_ON:
    PRINT_COLOR_STR STR_ACTIVE, COL_BRIGHT_GRN

DRP_MET:
    SET_CURSOR 5, 29
    PRINT_COLOR_STR STR_MET_LBL, COL_NEON_CYAN
    CMP MET_ACTIVE, 1
    JE DRP_MET_ON
    PRINT_COLOR_STR STR_OFF, COL_LIGHT_GRAY
    JMP DRP_DONE
DRP_MET_ON:
    PRINT_COLOR_STR STR_ON, COL_BRIGHT_GRN

DRP_DONE:
    CALL DrawMetBeatDot
    RESTORE_REGS
    RET
DisplayRecPlayStatus ENDP

; DrawMetBeatDot: Draw visual beat indicator dot at (306, 44)..(310, 48)
DrawMetBeatDot PROC
    SAVE_REGS
    MOV RECT_X1, 305
    MOV RECT_Y1, 42
    MOV RECT_X2, 310
    MOV RECT_Y2, 47
    MOV RECT_COL, COL_DARK_GRAY
    CMP MET_ACTIVE, 1
    JNE DMBD_DRAW
    CMP MET_BEAT_STATE, 1
    JNE DMBD_DRAW
    MOV RECT_COL, COL_YELLOW
DMBD_DRAW:
    CALL DrawRectangle
    RESTORE_REGS
    RET
DrawMetBeatDot ENDP

; ============================================================================
; TEXT PRINTING HELPERS (Mode 13h, INT 10h AH=0Eh)
; ============================================================================

; PrintStringColor: SI = '$' terminated string, BL = color
PrintStringColor PROC
    PUSH AX
    PUSH BX
    PUSH SI
    MOV BH, 00h
PSC_LOOP:
    LODSB
    CMP AL, '$'
    JE PSC_DONE
    MOV AH, 0Eh
    INT 10h
    JMP PSC_LOOP
PSC_DONE:
    POP SI
    POP BX
    POP AX
    RET
PrintStringColor ENDP

; PrintNumber4: Print AX (0..9999) right-aligned in 4 chars, BL = color
PrintNumber4 PROC
    SAVE_REGS
    MOV BP, BX                  ; Preserve color in BP
    MOV CX, 4
    MOV BX, 10
PN4_DIV:
    XOR DX, DX
    DIV BX
    PUSH DX
    LOOP PN4_DIV

    MOV CX, 4
    MOV DH, 0                   ; Leading zero flag
PN4_PRT:
    POP AX
    CMP CX, 1
    JE PN4_FORCE
    CMP DH, 1
    JE PN4_FORCE
    CMP AL, 0
    JNE PN4_FORCE
    MOV AL, ' '
    JMP PN4_OUT
PN4_FORCE:
    MOV DH, 1
    ADD AL, '0'
PN4_OUT:
    PUSH BX
    MOV BX, BP
    MOV BH, 00h
    MOV AH, 0Eh
    INT 10h
    POP BX
    LOOP PN4_PRT
    RESTORE_REGS
    RET
PrintNumber4 ENDP

; PrintNumber3: Print AX (0..999) in 3 chars, BL = color
PrintNumber3 PROC
    SAVE_REGS
    MOV BP, BX
    MOV CX, 3
    MOV BX, 10
PN3_DIV:
    XOR DX, DX
    DIV BX
    PUSH DX
    LOOP PN3_DIV

    MOV CX, 3
PN3_PRT:
    POP AX
    ADD AL, '0'
    MOV BX, BP
    MOV BH, 00h
    MOV AH, 0Eh
    INT 10h
    LOOP PN3_PRT
    RESTORE_REGS
    RET
PrintNumber3 ENDP

; PrintNumber2: Print AX (0..99) in 2 chars, BL = color
PrintNumber2 PROC
    SAVE_REGS
    MOV BP, BX
    MOV BX, 10
    XOR DX, DX
    DIV BX
    PUSH DX
    ADD AL, '0'
    MOV BX, BP
    MOV BH, 00h
    MOV AH, 0Eh
    INT 10h
    POP AX
    ADD AL, '0'
    MOV AH, 0Eh
    INT 10h
    RESTORE_REGS
    RET
PrintNumber2 ENDP

; ============================================================================
; SOUND ENGINE (PC SPEAKER + PIT 8253/8254)
; ============================================================================

; CalculateFrequency:
; Input : AL = note index (0..12), AH = octave (3..5)
; Output: AX = frequency in Hz
CalculateFrequency PROC
    PUSH BX
    PUSH CX
    MOV BL, AL                  ; Save note index
    MOV AL, AH
    SUB AL, MIN_OCTAVE          ; 0, 1, or 2
    MOV CL, 13
    MUL CL                      ; AL = octave_offset * 13
    XOR BH, BH
    ADD AX, BX                  ; Index in 0..38
    SHL AX, 1                   ; Word offset (multiply by 2)
    MOV BX, AX
    MOV AX, FREQ_TABLE[BX]
    POP CX
    POP BX
    RET
CalculateFrequency ENDP

; SpeakerOn:
; Input : AX = frequency in Hz
; Uses 32-bit division: DX:AX = 1,193,180 (001234DCh) / frequency
SpeakerOn PROC
    SAVE_REGS
    CMP AX, 20
    JL SO_DONE                  ; Safety guard against divide by zero / <20Hz
    MOV BX, AX

    ; 32-bit dividend: 1,193,180 = 001234DCh
    MOV DX, 0012h
    MOV AX, 34DCh
    DIV BX                      ; AX = 16-bit PIT divisor

    PUSH AX
    MOV AL, 0B6h                ; PIT Channel 2, LSB+MSB, Mode 3 square wave
    OUT 43h, AL
    POP AX

    OUT 42h, AL                 ; Send low byte
    MOV AL, AH
    OUT 42h, AL                 ; Send high byte

    IN AL, 61h                  ; Read port 61h
    OR AL, 03h                  ; Set bits 0 and 1 (gate + speaker data)
    OUT 61h, AL
SO_DONE:
    RESTORE_REGS
    RET
SpeakerOn ENDP

; SpeakerOff: Silence PC speaker
SpeakerOff PROC
    PUSH AX
    IN AL, 61h
    AND AL, 0FCh                ; Clear bits 0 and 1
    OUT 61h, AL
    POP AX
    RET
SpeakerOff ENDP

; Delay: Wait for AX milliseconds
; Uses INT 15h AH=86h (CX:DX = microseconds = AX * 1000), with loop fallback
Delay PROC
    SAVE_REGS
    CMP AX, 0
    JE DLY_DONE
    MOV BX, 1000
    MUL BX                      ; DX:AX = microseconds (32-bit)
    MOV CX, DX
    MOV DX, AX
    MOV AH, 86h
    INT 15h
    JNC DLY_DONE

    ; Software fallback if BIOS wait unsupported
    MOV CX, 200
DLY_OUTER:
    PUSH CX
    MOV CX, 500
DLY_INNER:
    NOP
    LOOP DLY_INNER
    POP CX
    LOOP DLY_OUTER
DLY_DONE:
    RESTORE_REGS
    RET
Delay ENDP

; PlayNote:
; Input: AL = note index (0..12), AH = octave (3..5), CX = duration (ms)
PlayNote PROC
    SAVE_REGS
    MOV CUR_NOTE, AL
    PUSH AX
    CALL CalculateFrequency     ; Returns freq in AX
    MOV CUR_FREQ, AX
    POP BX                      ; BL = note, BH = octave

    CALL DisplayNote
    MOV AL, BL
    CALL HighlightKey

    CMP SOUND_ON, 1
    JNE PN_SILENT
    MOV AX, CUR_FREQ
    CALL SpeakerOn
PN_SILENT:
    MOV AX, CX
    CALL Delay
    CALL SpeakerOff

    MOV AL, BL
    CALL RestoreKey
    RESTORE_REGS
    RET
PlayNote ENDP

; ============================================================================
; KEYBOARD & MOUSE INPUT
; ============================================================================

; ReadKeyboardNonBlock: Returns AL = ASCII (0 if none), AH = scan code
ReadKeyboardNonBlock PROC
    MOV AH, 01h
    INT 16h
    JZ RKNB_NONE
    MOV AH, 00h
    INT 16h
    RET
RKNB_NONE:
    XOR AX, AX
    RET
ReadKeyboardNonBlock ENDP

; ProcessKey: Handle key in AL (AH = scan code). Returns AL = 0FFh to exit.
ProcessKey PROC
    ; Check Escape / Q
    CMP AL, 27
    JNE PK_CHK_Q1
    MOV AL, 0FFh
    RET
PK_CHK_Q1:
    CMP AL, 'q'
    JNE PK_CHK_Q2
    MOV AL, 0FFh
    RET
PK_CHK_Q2:
    CMP AL, 'Q'
    JNE PK_CASE_NORM
    MOV AL, 0FFh
    RET

PK_CASE_NORM:
    ; Convert uppercase A-Z to lowercase
    CMP AL, 'A'
    JL PK_NOT_UPPER
    CMP AL, 'Z'
    JG PK_NOT_UPPER
    ADD AL, 32
PK_NOT_UPPER:

    ; Check 13 piano keys
    XOR SI, SI
PK_PIANO_LOOP:
    CMP AL, PIANO_ASCII[SI]
    JNE PK_PIANO_NEXT
    MOV AX, SI                  ; AL = note index 0..12
    MOV AH, CUR_OCTAVE
    MOV CX, CUR_DUR
    CALL HandleNoteTrigger
    XOR AL, AL
    RET
PK_PIANO_NEXT:
    INC SI
    CMP SI, 13
    JL PK_PIANO_LOOP

    ; Control keys (short-branch dispatch)
    CMP AL, '+'
    JNE PK_C1
    JMP PK_OCT_UP
PK_C1:
    CMP AL, '='
    JNE PK_C2
    JMP PK_OCT_UP
PK_C2:
    CMP AL, '-'
    JNE PK_C3
    JMP PK_OCT_DN
PK_C3:
    CMP AL, '_'
    JNE PK_C4
    JMP PK_OCT_DN
PK_C4:
    CMP AL, '['
    JNE PK_C5
    JMP PK_DUR_DN
PK_C5:
    CMP AL, ']'
    JNE PK_C6
    JMP PK_DUR_UP
PK_C6:
    CMP AL, 'm'
    JNE PK_C7
    JMP PK_TOG_SND
PK_C7:
    CMP AL, 'r'
    JNE PK_C8
    JMP PK_REC_START
PK_C8:
    CMP AL, 'x'
    JNE PK_C9
    JMP PK_STOP
PK_C9:
    CMP AL, 'p'
    JNE PK_C10
    JMP PK_PLAY_START
PK_C10:
    CMP AL, 'c'
    JNE PK_C11
    JMP PK_TOG_COMP
PK_C11:
    CMP AL, 'n'
    JNE PK_C12
    JMP PK_TOG_MET
PK_C12:
    CMP AL, ','
    JNE PK_C13
    JMP PK_BPM_DN
PK_C13:
    CMP AL, '.'
    JNE PK_C14
    JMP PK_BPM_UP
PK_C14:
    CMP AL, '1'
    JNE PK_C15
    JMP PK_PRE1
PK_C15:
    CMP AL, '2'
    JNE PK_C16
    JMP PK_PRE2
PK_C16:
    CMP AL, '3'
    JNE PK_C17
    JMP PK_PRE3
PK_C17:
    CMP AL, 'v'
    JNE PK_C18
    JMP PK_RESET
PK_C18:
    CMP AL, 8                   ; Backspace
    JNE PK_C19
    JMP PK_BACKSPACE
PK_C19:
    CMP AL, 13                  ; Enter
    JNE PK_C20
    JMP PK_ENTER
PK_C20:
    CMP AL, 'z'
    JNE PK_NONE
    JMP PK_CLEAR_COMP
PK_NONE:
    XOR AL, AL
    RET

PK_OCT_UP:
    CALL OctaveUp
    XOR AL, AL
    RET
PK_OCT_DN:
    CALL OctaveDown
    XOR AL, AL
    RET
    RET
PK_DUR_UP:
    CALL DurationUp
    XOR AL, AL
    RET
PK_DUR_DN:
    CALL DurationDown
    XOR AL, AL
    RET
PK_TOG_SND:
    CALL ToggleSound
    XOR AL, AL
    RET
PK_REC_START:
    CALL StartRecording
    XOR AL, AL
    RET
PK_STOP:
    CALL StopAll
    XOR AL, AL
    RET
PK_PLAY_START:
    CALL StartPlayback
    XOR AL, AL
    RET
PK_TOG_COMP:
    CALL ToggleComposer
    XOR AL, AL
    RET
PK_TOG_MET:
    CALL ToggleMetronome
    XOR AL, AL
    RET
PK_BPM_UP:
    CALL MetronomeBpmUp
    XOR AL, AL
    RET
PK_BPM_DN:
    CALL MetronomeBpmDown
    XOR AL, AL
    RET
PK_PRE1:
    MOV AL, 1
    CALL PlayPreset
    XOR AL, AL
    RET
PK_PRE2:
    MOV AL, 2
    CALL PlayPreset
    XOR AL, AL
    RET
PK_PRE3:
    MOV AL, 3
    CALL PlayPreset
    XOR AL, AL
    RET
PK_RESET:
    CALL ResetAll
    XOR AL, AL
    RET
PK_BACKSPACE:
    CMP COMP_MODE, 1
    JNE PK_BS_DONE
    CALL ComposerRemoveLast
PK_BS_DONE:
    XOR AL, AL
    RET
PK_ENTER:
    CMP COMP_MODE, 1
    JNE PK_ENT_DONE
    CALL PlayComposition
PK_ENT_DONE:
    XOR AL, AL
    RET
PK_CLEAR_COMP:
    CMP COMP_MODE, 1
    JNE PK_CC_DONE
    CALL ComposerClear
PK_CC_DONE:
    XOR AL, AL
    RET
ProcessKey ENDP

; HandleNoteTrigger: Plays note and records/composes if active
; Input: AL = note (0..12), AH = octave, CX = duration
HandleNoteTrigger PROC
    SAVE_REGS
    PUSH AX
    CALL PlayNote
    POP AX

    CMP COMP_MODE, 1
    JNE HNT_CHK_REC
    CALL ComposerAddNote
    JMP HNT_DONE

HNT_CHK_REC:
    CMP REC_ACTIVE, 1
    JNE HNT_DONE
    CALL RecordAddNote

HNT_DONE:
    RESTORE_REGS
    RET
HandleNoteTrigger ENDP

; --- Mouse Procedures (INT 33h) ---

InitMouse PROC
    XOR AX, AX
    INT 33h
    CMP AX, 0FFFFh
    JNE IM_NO_MOUSE
    MOV MOUSE_AVAIL, 1
    MOV AX, 0001h               ; Show cursor
    INT 33h
    RET
IM_NO_MOUSE:
    MOV MOUSE_AVAIL, 0
    RET
InitMouse ENDP

ShowMouseCursor PROC
    CMP MOUSE_AVAIL, 1
    JNE SMC_RET
    PUSH AX
    MOV AX, 0001h
    INT 33h
    POP AX
SMC_RET:
    RET
ShowMouseCursor ENDP

HideMouseCursor PROC
    CMP MOUSE_AVAIL, 1
    JNE HMC_RET
    PUSH AX
    MOV AX, 0002h
    INT 33h
    POP AX
HMC_RET:
    RET
HideMouseCursor ENDP

; HandleMouse: Poll INT 33h AX=0003h. Returns AL=1 if EXIT button clicked.
HandleMouse PROC
    MOV AX, 0003h
    INT 33h
    TEST BX, 0001h              ; Left button down?
    JNZ HM_PRESSED
    MOV MOUSE_PREV_BTN, 0
    XOR AL, AL
    RET

HM_PRESSED:
    CMP MOUSE_PREV_BTN, 1
    JNE HM_NEW_CLICK            ; Already handled this click
    XOR AL, AL
    RET
HM_NEW_CLICK:
    MOV MOUSE_PREV_BTN, 1

    SHR CX, 1                   ; Mode 13h: virtual X (0..639) -> screen X (0..319)
    ; CX = X, DX = Y

    ; 1. Prioritize Black Keys (Y = 62..104)
    CMP DX, 62
    JGE HM_IN_KEY_Y
    JMP HM_CHK_BTNS
HM_IN_KEY_Y:
    CMP DX, 104
    JG HM_CHK_WHITE

    XOR SI, SI
HM_BLK_LOOP:
    MOV BX, SI
    SHL BX, 1
    MOV AX, BLACK_KEY_X[BX]
    CMP CX, AX
    JL HM_BLK_NEXT
    ADD AX, 19
    CMP CX, AX
    JG HM_BLK_NEXT
    ; Hit black key SI
    MOV AL, BLACK_NOTE_IDX[SI]
    MOV AH, CUR_OCTAVE
    MOV CX, CUR_DUR
    CALL HandleNoteTrigger
    XOR AL, AL
    RET
HM_BLK_NEXT:
    INC SI
    CMP SI, 5
    JL HM_BLK_LOOP

    ; 2. Check White Keys (Y = 62..131)
HM_CHK_WHITE:
    CMP DX, 131
    JG HM_CHK_BTNS
    XOR SI, SI
HM_WHT_LOOP:
    MOV BX, SI
    SHL BX, 1
    MOV AX, WHITE_KEY_X[BX]
    CMP CX, AX
    JL HM_WHT_NEXT
    ADD AX, 33
    CMP CX, AX
    JG HM_WHT_NEXT
    ; Hit white key SI
    MOV AL, WHITE_NOTE_IDX[SI]
    MOV AH, CUR_OCTAVE
    MOV CX, CUR_DUR
    CALL HandleNoteTrigger
    XOR AL, AL
    RET
HM_WHT_NEXT:
    INC SI
    CMP SI, 8
    JL HM_WHT_LOOP

    ; 3. Check 8 Control Buttons
HM_CHK_BTNS:
    XOR SI, SI
HM_BTN_LOOP:
    MOV BX, SI
    SHL BX, 1
    CMP CX, BTN_X1[BX]
    JL HM_BTN_NEXT
    CMP CX, BTN_X2[BX]
    JG HM_BTN_NEXT
    CMP DX, BTN_Y1[BX]
    JL HM_BTN_NEXT
    CMP DX, BTN_Y2[BX]
    JG HM_BTN_NEXT
    ; Hit button SI (0..7)
    CALL HandleButtonClick
    RET
HM_BTN_NEXT:
    INC SI
    CMP SI, 8
    JL HM_BTN_LOOP

HM_NO_ACT:
    XOR AL, AL
    RET
HandleMouse ENDP

; HandleButtonClick: SI = button index 0..7. Returns AL=1 if EXIT.
HandleButtonClick PROC
    CMP SI, 0
    JNE HBC_N1
    JMP HBC_REC
HBC_N1:
    CMP SI, 1
    JNE HBC_N2
    JMP HBC_STOP
HBC_N2:
    CMP SI, 2
    JNE HBC_N3
    JMP HBC_PLAY
HBC_N3:
    CMP SI, 3
    JNE HBC_N4
    JMP HBC_COMP
HBC_N4:
    CMP SI, 4
    JNE HBC_N5
    JMP HBC_METRO
HBC_N5:
    CMP SI, 5
    JNE HBC_N6
    JMP HBC_PRSET
HBC_N6:
    CMP SI, 6
    JNE HBC_N7
    JMP HBC_RESET
HBC_N7:
    CMP SI, 7
    JNE HBC_NONE
    JMP HBC_EXIT
HBC_NONE:
    XOR AL, AL
    RET
HBC_REC:
    CALL StartRecording
    XOR AL, AL
    RET
HBC_STOP:
    CALL StopAll
    XOR AL, AL
    RET
HBC_PLAY:
    CALL StartPlayback
    XOR AL, AL
    RET
HBC_COMP:
    CALL ToggleComposer
    XOR AL, AL
    RET
HBC_METRO:
    CALL ToggleMetronome
    XOR AL, AL
    RET
HBC_PRSET:
    INC PRESET_SEL
    CMP PRESET_SEL, 3
    JLE HBC_PRE_GO
    MOV PRESET_SEL, 1
HBC_PRE_GO:
    MOV AL, PRESET_SEL
    CALL PlayPreset
    XOR AL, AL
    RET
HBC_RESET:
    CALL ResetAll
    XOR AL, AL
    RET
HBC_EXIT:
    MOV AL, 1
    RET
HandleButtonClick ENDP

; ============================================================================
; FEATURE PROCEDURES
; ============================================================================

OctaveUp PROC
    CMP CUR_OCTAVE, MAX_OCTAVE
    JGE OU_DONE
    INC CUR_OCTAVE
    CALL DisplayOctave
OU_DONE:
    RET
OctaveUp ENDP

OctaveDown PROC
    CMP CUR_OCTAVE, MIN_OCTAVE
    JLE OD_DONE
    DEC CUR_OCTAVE
    CALL DisplayOctave
OD_DONE:
    RET
OctaveDown ENDP

DurationUp PROC
    CMP CUR_DUR, 600
    JGE DU_DONE
    ADD CUR_DUR, 50
    CALL DisplaySoundAndDur
DU_DONE:
    RET
DurationUp ENDP

DurationDown PROC
    CMP CUR_DUR, 50
    JLE DD_DONE
    SUB CUR_DUR, 50
    CALL DisplaySoundAndDur
DD_DONE:
    RET
DurationDown ENDP

ToggleSound PROC
    XOR SOUND_ON, 1
    CALL DisplaySoundAndDur
    RET
ToggleSound ENDP

; --- Recording & Playback ---

StartRecording PROC
    MOV COMP_MODE, 0
    MOV REC_ACTIVE, 1
    MOV REC_COUNT, 0
    CALL DisplayRecPlayStatus
    RET
StartRecording ENDP

RecordAddNote PROC
    ; Input: AL = note, AH = octave, CX = duration
    PUSH BX
    PUSH SI
    XOR BX, BX
    MOV BL, REC_COUNT
    CMP BL, MAX_NOTES
    JGE RAN_FULL
    MOV REC_NOTES[BX], AL
    MOV REC_OCTAVES[BX], AH
    MOV SI, BX
    SHL SI, 1
    MOV REC_DURS[SI], CX
    INC REC_COUNT
    CALL DisplayRecPlayStatus
    POP SI
    POP BX
    RET
RAN_FULL:
    MOV REC_ACTIVE, 0
    CALL DisplayRecPlayStatus
    POP SI
    POP BX
    RET
RecordAddNote ENDP

StopAll PROC
    MOV REC_ACTIVE, 0
    MOV PLAY_ACTIVE, 0
    MOV MET_ACTIVE, 0
    CALL SpeakerOff
    CALL DisplayRecPlayStatus
    RET
StopAll ENDP

StartPlayback PROC
    CMP COMP_MODE, 1
    JNE SP_CHK_REC
    CALL PlayComposition
    RET
SP_CHK_REC:
    CMP REC_COUNT, 0
    JNE SP_GO
    SET_CURSOR 5, 22
    PRINT_COLOR_STR STR_EMPTY, COL_BRIGHT_RED
    RET
SP_GO:
    MOV REC_ACTIVE, 0
    MOV PLAY_ACTIVE, 1
    CALL DisplayRecPlayStatus

    XOR SI, SI
SP_LOOP:
    ; Allow stopping with X or Esc
    CALL ReadKeyboardNonBlock
    CMP AL, 27
    JE SP_STOP
    CMP AL, 'x'
    JE SP_STOP
    CMP AL, 'X'
    JE SP_STOP

    MOV AL, REC_NOTES[SI]
    MOV AH, REC_OCTAVES[SI]
    MOV BX, SI
    SHL BX, 1
    MOV CX, REC_DURS[BX]
    CALL PlayNote

    MOV AX, 40
    CALL Delay

    INC SI
    XOR BX, BX
    MOV BL, REC_COUNT
    CMP SI, BX
    JL SP_LOOP

SP_STOP:
    MOV PLAY_ACTIVE, 0
    CALL SpeakerOff
    CALL DisplayRecPlayStatus
    RET
StartPlayback ENDP

; --- Music Composer ---

ToggleComposer PROC
    MOV REC_ACTIVE, 0
    XOR COMP_MODE, 1
    CALL DisplayRecPlayStatus
    RET
ToggleComposer ENDP

ComposerAddNote PROC
    PUSH BX
    PUSH SI
    XOR BX, BX
    MOV BL, COMP_COUNT
    CMP BL, MAX_NOTES
    JGE CAN_DONE
    MOV COMP_NOTES[BX], AL
    MOV COMP_OCTAVES[BX], AH
    MOV SI, BX
    SHL SI, 1
    MOV COMP_DURS[SI], CX
    INC COMP_COUNT
    CALL DisplayRecPlayStatus
CAN_DONE:
    POP SI
    POP BX
    RET
ComposerAddNote ENDP

ComposerRemoveLast PROC
    CMP COMP_COUNT, 0
    JE CRL_DONE
    DEC COMP_COUNT
    CALL DisplayRecPlayStatus
CRL_DONE:
    RET
ComposerRemoveLast ENDP

ComposerClear PROC
    MOV COMP_COUNT, 0
    CALL DisplayRecPlayStatus
    RET
ComposerClear ENDP

PlayComposition PROC
    CMP COMP_COUNT, 0
    JNE PC_GO
    SET_CURSOR 5, 22
    PRINT_COLOR_STR STR_EMPTY, COL_BRIGHT_RED
    RET
PC_GO:
    MOV PLAY_ACTIVE, 1
    CALL DisplayRecPlayStatus
    XOR SI, SI
PC_LOOP:
    CALL ReadKeyboardNonBlock
    CMP AL, 27
    JE PC_STOP
    CMP AL, 'x'
    JE PC_STOP
    CMP AL, 'X'
    JE PC_STOP

    MOV AL, COMP_NOTES[SI]
    MOV AH, COMP_OCTAVES[SI]
    MOV BX, SI
    SHL BX, 1
    MOV CX, COMP_DURS[BX]
    CALL PlayNote

    MOV AX, 40
    CALL Delay

    INC SI
    XOR BX, BX
    MOV BL, COMP_COUNT
    CMP SI, BX
    JL PC_LOOP
PC_STOP:
    MOV PLAY_ACTIVE, 0
    CALL SpeakerOff
    CALL DisplayRecPlayStatus
    RET
PlayComposition ENDP

; --- Preset Melodies ---

; PlayPreset: AL = 1, 2, or 3
PlayPreset PROC
    SAVE_REGS
    CMP AL, 1
    JE PP_P1
    CMP AL, 2
    JE PP_P2
    MOV SI, OFFSET PRE3_NOTES
    MOV DI, OFFSET PRE3_DURS
    JMP PP_START
PP_P1:
    MOV SI, OFFSET PRE1_NOTES
    MOV DI, OFFSET PRE1_DURS
    JMP PP_START
PP_P2:
    MOV SI, OFFSET PRE2_NOTES
    MOV DI, OFFSET PRE2_DURS

PP_START:
    MOV PLAY_ACTIVE, 1
    CALL DisplayRecPlayStatus

PP_LOOP:
    CALL ReadKeyboardNonBlock
    CMP AL, 27
    JE PP_DONE
    CMP AL, 'x'
    JE PP_DONE
    CMP AL, 'X'
    JE PP_DONE

    MOV AL, [SI]
    CMP AL, 0FFh
    JE PP_DONE
    MOV AH, CUR_OCTAVE
    MOV CX, [DI]
    CALL PlayNote

    MOV AX, 35
    CALL Delay

    INC SI
    ADD DI, 2
    JMP PP_LOOP

PP_DONE:
    MOV PLAY_ACTIVE, 0
    CALL SpeakerOff
    CALL DisplayRecPlayStatus
    RESTORE_REGS
    RET
PlayPreset ENDP

; --- Metronome ---

ToggleMetronome PROC
    XOR MET_ACTIVE, 1
    CMP MET_ACTIVE, 1
    JNE TM_OFF
    CALL CalcMetronomeInterval
    MOV AH, 00h
    INT 1Ah
    MOV MET_LAST_TICK, DX
    MOV MET_BEAT_STATE, 1
    CALL DisplayRecPlayStatus
    RET
TM_OFF:
    MOV MET_BEAT_STATE, 0
    CALL DisplayRecPlayStatus
    RET
ToggleMetronome ENDP

MetronomeBpmUp PROC
    CMP MET_BPM, 180
    JGE MBU_DONE
    ADD MET_BPM, 10
    CALL CalcMetronomeInterval
    CALL DisplaySoundAndDur
MBU_DONE:
    RET
MetronomeBpmUp ENDP

MetronomeBpmDown PROC
    CMP MET_BPM, 60
    JLE MBD_DONE
    SUB MET_BPM, 10
    CALL CalcMetronomeInterval
    CALL DisplaySoundAndDur
MBD_DONE:
    RET
MetronomeBpmDown ENDP

; CalcMetronomeInterval: Ticks = 1092 / BPM (18.2 ticks/sec * 60 = 1092)
CalcMetronomeInterval PROC
    PUSH AX
    PUSH BX
    PUSH DX
    MOV AX, 1092
    XOR DX, DX
    MOV BX, MET_BPM
    DIV BX
    CMP AX, 1
    JGE CMI_OK
    MOV AX, 1
CMI_OK:
    MOV MET_TICK_INT, AX
    POP DX
    POP BX
    POP AX
    RET
CalcMetronomeInterval ENDP

CheckMetronome PROC
    SAVE_REGS
    MOV AH, 00h
    INT 1Ah                     ; DX = current tick count
    MOV AX, DX
    SUB AX, MET_LAST_TICK
    CMP AX, MET_TICK_INT
    JL CM_DONE

    MOV MET_LAST_TICK, DX
    XOR MET_BEAT_STATE, 1
    CALL DrawMetBeatDot

    CMP SOUND_ON, 1
    JNE CM_DONE
    MOV AX, 1000                ; 1000 Hz metronome click
    CALL SpeakerOn
    MOV AX, 25
    CALL Delay
    CALL SpeakerOff
CM_DONE:
    RESTORE_REGS
    RET
CheckMetronome ENDP

; --- Reset All ---

ResetAll PROC
    CALL SpeakerOff
    MOV CUR_OCTAVE, 4
    MOV CUR_NOTE, 0FFh
    MOV CUR_FREQ, 0
    MOV CUR_DUR, 200
    MOV SOUND_ON, 1
    MOV REC_ACTIVE, 0
    MOV REC_COUNT, 0
    MOV COMP_MODE, 0
    MOV COMP_COUNT, 0
    MOV PLAY_ACTIVE, 0
    MOV MET_ACTIVE, 0
    MOV MET_BPM, 120
    MOV MET_BEAT_STATE, 0
    CALL CalcMetronomeInterval
    CALL UpdateScreen
    RET
ResetAll ENDP

END
