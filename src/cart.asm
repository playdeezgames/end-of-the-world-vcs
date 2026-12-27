; The End of the World Was Nice for the VCS: a meteor lands in exactly 20 seconds. 4K, no extra RAM.
;
; You are player 0. The five things to do are all player 1, moved between them on the way down the screen: no two are
; at the same height. Words are both players three times over, 48 pixels wide, drawn from ready-made pictures.
; tools/build.py adds the tables, the colours and the picture's kernel.

VSYNC = $00
VBLANK = $01
WSYNC = $02
NUSIZ0 = $04
NUSIZ1 = $05
COLUP0 = $06
COLUP1 = $07
COLUPF = $08
COLUBK = $09
PF0 = $0D
PF1 = $0E
PF2 = $0F
RESP0 = $10
RESP1 = $11
AUDC0 = $15
AUDF0 = $17
AUDV0 = $19
GRP0 = $1B
GRP1 = $1C
HMP0 = $20
VDELP0 = $25
VDELP1 = $26
HMOVE = $2A
HMCLR = $2B
INPT4 = $3C
SWCHA = $280
SWCHB = $282
INTIM = $284
TIM64T = $296

; zero page
mode = $80              ; 0 title, 1 the 20 seconds, 2 the flash, 3 the ending
xl = $81                ; where you are, in the original's pixels: 1/65536, 1/256, whole
xm = $82
xh = $83
yl = $84
ym = $85
yh = $86
left = $87              ; frames to go, 2 bytes
blocks = $89            ; of the time bar
sub = $8A               ; frames until it loses one
done = $8B              ; 5 bytes
target = $90            ; what is in reach, or $FF
prog = $91              ; frames held
fill = $92              ; the progress bar's pixels: 1/256, whole
after = $94             ; frames since the meteor landed
stick = $95             ; $80 right, $40 left, $20 down, $10 up, 1 button, 2 Reset
press = $96             ; the button or Reset, just pushed
sfx = $97               ; place in SFX, 0 silent
sfxt = $98
back = $99              ; the colour behind it all
pbot = $9A              ; your lowest line, counted up from the bottom of the field
bars = $9B              ; 5 bytes: a progress bar under each thing
cp = $A0                ; 5 pointers: each thing's colours, bright or dim
pf = $AA                ; 6 bytes: the time bar
list = $B0              ; rows of words, $FF at the end
p0 = $C0                ; 6 pointers
cnt = $CC
tmp = $CD
tc = $CE
t1 = $CF
n = $D0
frac = $D1
count_done = $D2        ; one more than were done, for the last card
gaps = $D3              ; 0 when all five were done, and there is no room for them
; the stack has $F0 to $FF

.org $F000
boot:
	sei
	cld
	ldx #0
	txa
clear:
	dex
	txs
	pha
	bne clear           ; leaves the stack at $FF
	ldx #TITLE_ROWS - 1
title_list:
	lda TITLE_LIST,x
	sta list,x
	dex
	bpl title_list
	stx target
	stx gaps

; ------------------------------------------------------------------------------------------------ the frame
main:
	lda #2
	sta WSYNC
	sta VBLANK
	sta VSYNC
	sta WSYNC
	sta WSYNC
	sta WSYNC
	lda #0
	sta VSYNC
	lda #VB_TIME
	sta TIM64T
	lda mode
	beq ready_card
	cmp #3
	beq ready_card
	jsr ready_field
	jmp vb_wait
ready_card:
	jsr place48
vb_wait:
	lda INTIM
	bne vb_wait
	sta WSYNC
	sta VBLANK
	lda #VIS_TIME
	sta TIM64T
	lda mode
	beq show_card
	cmp #3
	beq show_card
	jmp show_field

show_card:
	lda #FIELD
	sta COLUBK
	ldx mode
	beq title_top
	ldx count_done
title_top:
	ldy TOPS,x
top:
	sta WSYNC
	dey
	bne top
	sty n
rows:
	ldy n
	ldx list,y
	bmi after_picture
	inc n
	jsr show_row
	jmp rows

after_picture:
	lda INTIM
	bne after_picture
	lda #2
	sta WSYNC
	sta VBLANK
	lda #OS_TIME
	sta TIM64T
	jsr sounds
	jsr controls
os_wait:
	lda INTIM
	bne os_wait
	jmp main

; X: 0 and 1 players. A: 0 to 159. Two lines.
place:
	sta HMCLR
	clc
	adc #33
	sta WSYNC
	sec
	nop
place15:
	sbc #15
	bcs place15
	sta RESP0,x
	eor #7
	asl
	asl
	asl
	asl
	sta HMP0,x
	sta WSYNC
	sta HMOVE
	ldx #6
settle:
	dex
	bne settle
	sta HMCLR
	rts

place48:                ; both players for words, four lines
	lda #3
	sta NUSIZ0
	sta NUSIZ1
	sta VDELP0
	sta VDELP1
	lda #56
	ldx #0
	jsr place
	lda #64
	ldx #1
	jmp place

; One row of words, X: 13 lines and the gap above it.
show_row:
	lda ROW_COLOR,x
	sta COLUP0
	lda ROW_COLOR2,x
	sta COLUP1
	lda ROW_TALL,x
	sta tmp
	tay
	dey
	sty cnt
	lda ROW_GAP,x
	and gaps
	tay
row_gap:
	sta WSYNC
	dey
	bpl row_gap
	lda ROW_LOW,x       ; the last column
	ldy ROW_HIGH,x
	ldx #10
	sec
point:
	sta p0,x
	sty p0+1,x
	sbc tmp
	dex
	dex
	bpl point
	lda cnt
	cmp #14
	beq thin
	jmp two
thin:
	jmp one

; ------------------------------------------------------------------------------------------------ the rules
sounds:
	ldx sfx
	beq quiet
	dec sfxt
	bpl sounding
	lda SFX,x           ; the next note: frames, voice and volume, pitch
	beq silent
	sta sfxt
	lda SFX+1,x
	sta AUDV0
	lsr
	lsr
	lsr
	lsr
	sta AUDC0
	lda SFX+2,x
	sta AUDF0
	inx
	inx
	inx
	stx sfx
	rts
silent:
	sta sfx
	sta AUDV0
quiet:
sounding:
nothing:
	rts

play:                   ; A: a sound
	sta sfx
	lda #0
	sta sfxt
	rts

controls:
	lda SWCHA
	eor #$FF
	and #$F0
	sta tmp
	lda SWCHB
	lsr
	bcs no_reset
	inc tmp
	inc tmp
no_reset:
	bit INPT4
	bmi no_button
	inc tmp
no_button:
	lda tmp
	eor stick
	and tmp
	and #3
	sta press
	lda tmp
	sta stick
	lda press
	and #2
	bne start           ; Reset, whenever
	ldx mode
	dex
	beq playing
	dex
	beq flashing
	lda press           ; a card is up
	bne start
	rts

start:
	ldx #left - xl
	lda #0
clean:
	sta xl,x
	dex
	bpl clean
	ldx #target - done
clean2:
	sta done,x
	dex
	bpl clean2
	sta prog
	sta fill
	sta fill+1
	sta sfx
	sta AUDV0
	lda #120
	sta xh
	lda #96
	sta yh
	lda #<RUN
	sta left
	lda #>RUN
	sta left+1
	lda #40
	sta blocks
	lda #RUN % 30
	sta sub
	lda #$FF
	sta target
	lda #1
	sta mode
	rts

flashing:
	inc after
	lda after
	cmp #FLASH_FRAMES
	bne flash_on
	inc mode
	jsr ending
	lda #SFX_EPILOGUE
	jmp play
flash_on:
	rts

playing:
	lda left
	bne no_borrow
	dec left+1
no_borrow:
	dec left
	dec sub
	bne same_bar
	lda #30
	sta sub
	dec blocks
same_bar:
	lda left
	ora left+1
	bne walk
	sta after           ; it lands
	sta prog
	sta fill
	sta fill+1
	lda #2
	sta mode
	lda #SFX_METEOR
	jmp play

walk:
	lda stick           ; left and right together cancel, as in the original; so do up and down
	and #$C0
	cmp #$C0
	bne x_ok
	lda #0
x_ok:
	sta t1
	lda stick
	and #$30
	cmp #$30
	bne y_ok
	lda #0
y_ok:
	tay                 ; Y: up or down, t1: left or right
	ldx #0
	tya
	beq straight
	lda t1
	beq straight
	inx                 ; both: a slant is no faster
straight:
	sty frac
	stx tc
	lda t1
	beq x_done
	ldy #0
	jsr move
x_done:
	lda frac
	beq y_done
	asl
	asl
	ldy #3
	jsr move
y_done:

	lda #$FF            ; what is in reach? Never two things: they are too far apart
	sta target
	ldx #4
look:
	lda done,x
	bne look_on
	lda xm
	sta frac
	lda xh
	sec
	sbc ITEM_X,x
	jsr eighths
	bcs look_on
	sta t1
	lda ym
	sta frac
	lda yh
	sec
	sbc ITEM_Y,x
	jsr eighths
	bcs look_on
	tay
	lda REACH,y
	cmp t1
	bcc look_on
	stx target
look_on:
	dex
	bpl look

	ldx target
	bmi idle
	lda stick
	lsr
	bcc idle
	lda fill
	adc FILL_STEP,x     ; the carry is set: a 256th of a pixel, now and then
	sta fill
	bcc fill_ok
	inc fill+1
fill_ok:
	inc prog
	lda prog
	cmp HOLD,x
	bne held
	inc done,x
	lda #SFX_DONE
	jsr play
idle:
	lda #0
	sta prog
	sta fill
	sta fill+1
held:
	rts

; A: $80 to go right or down, $40 left or up. X: 1 on a slant. Y: 0 across, 3 up and down.
move:
	ldx tc
	asl
	bcc back_up
	clc
	lda xl,y
	adc STEP_LOW,x
	sta xl,y
	lda xm,y
	adc STEP_HIGH,x
	sta xm,y
	lda xh,y
	adc #0
	cmp MOST,y
	bcc put
	lda MOST,y
	bne edge            ; always
back_up:
	sec
	lda xl,y
	sbc STEP_LOW,x
	sta xl,y
	lda xm,y
	sbc STEP_HIGH,x
	sta xm,y
	lda xh,y
	sbc #0
	cmp #4
	bcs put
	lda #4
edge:
	sta xh,y
	lda #0
	sta xl,y
	sta xm,y
	rts
put:
	sta xh,y
	rts

; A and the carry: whole pixels away, from a subtraction; frac: 256ths. Out: how far in eighths, or carry set if over 14.
eighths:
	bcs away
	eor #$FF            ; turn it round
	sta tmp
	lda #0
	sec
	sbc frac
	sta frac
	lda tmp
	bcc away
	adc #0              ; no fraction: a whole one more
away:
	cmp #15
	bcs too_far
	asl frac
	rol
	asl frac
	rol
	asl frac
	rol
	cmp #113
too_far:
	rts

; The rows of the last card.
ending:
	ldx #2
heading:
	txa
	clc
	adc #ROW_HEAD
	sta list,x
	dex
	bpl heading
	ldx #3
	ldy #0
	sty count_done
each:
	lda done,y
	beq each_on
	inc count_done
	tya
	asl
	adc #ROW_ENDINGS
	sta list,x
	inx
	adc #1
	sta list,x
	inx
each_on:
	iny
	cpy #5
	bne each
	lda count_done
	bne some
	lda #ROW_NONE
none:
	sta list,x
	inx
	clc
	adc #1
	cmp #ROW_NONE + 4
	bne none
some:
	lda #ROW_AGAIN
	sta list,x
	inx
	lda #$FF
	sta list,x
	ldy count_done
	cpy #5
	bne roomy
	lda #0
roomy:
	sta gaps
	inc count_done      ; 0 is the title's place in TOPS
	rts

; ------------------------------------------------------------------------------------------------ the field
ready_field:
	lda #0
	sta NUSIZ0
	sta NUSIZ1
	sta VDELP0
	sta VDELP1
	sta tmp             ; two thirds of the way across: times 171 / 256
	lda #171
	sta t1
	lda #0
	ldx #8
times:
	lsr t1
	bcc times_on
	clc
	adc xh
times_on:
	ror
	dex
	bne times
	sec
	sbc #4
	bcs not_left
	lda #0
not_left:
	cmp #153
	bcc not_right
	lda #152
not_right:
	jsr place           ; X is 0
	lda yh              ; seven eighths of the way down
	lsr
	lsr
	lsr
	clc
	adc #161
	sec
	sbc yh
	sta pbot

	ldx #4              ; the bars and the colours of the five things
	ldy #8
things:
	lda #0
	cpx target
	bne no_bar
	sty tmp
	ldy fill+1
	lda BAR,y
	ldy tmp
no_bar:
	sta bars,x
	lda done,x
	beq bright
	lda DIM_LOW,x
	sta cp,y
	lda DIM_HIGH,x
	bne things_on       ; always
bright:
	lda COL_LOW,x
	sta cp,y
	lda COL_HIGH,x
things_on:
	sta cp+1,y
	dey
	dey
	dex
	bpl things

	ldy blocks          ; the time bar, as two halves of 20 blocks
	ldx #0
	cpy #21
	bcc half
	tya
	sbc #20
	tay
	ldx #20
	bne halves          ; always
half:
	stx tmp             ; under 21: all of it is on the left
	tya
	tax
	ldy tmp
halves:
	lda FILL0,x
	sta pf
	lda FILL1,x
	sta pf+1
	lda FILL2,x
	sta pf+2
	lda FILL0,y
	sta pf+3
	lda FILL1,y
	sta pf+4
	lda FILL2,y
	sta pf+5

	lda #FIELD
	ldx mode
	dex
	beq calm
	lda after
	lsr
	tax
	lda FLASH,x
calm:
	sta back
	rts

show_field:
	lda #0
	sta COLUBK
	lda #BAR_COLOR
	sta COLUPF
	ldx #5
time_bar:
	sta WSYNC
	lda pf
	sta PF0
	lda pf+1
	sta PF1
	lda pf+2
	sta PF2             ; 18
	nop
	nop
	nop
	nop
	lda pf+3
	sta PF0             ; 32
	nop
	nop
	lda pf+4
	sta PF1             ; 42
	nop
	nop
	lda pf+5
	sta PF2             ; 52
	dex
	bne time_bar
	sta WSYNC
	stx PF0
	stx PF1
	stx PF2
	lda back
	sta COLUBK
;KERNEL
	sta WSYNC
	lda #0
	sta GRP0
	sta GRP1
	sta COLUBK
	jsr place48
	ldx target          ; the name of what is in reach
	bpl named
	ldx #5
named:
	txa
	clc
	adc #ROW_NAMES
	tax
	lda mode
	lsr
	bcc no_name         ; it has landed
	jsr show_row
no_name:
	jmp after_picture

;WORDS
code_end:
;DATA
.org $FFFC
	.word boot
	.word boot
