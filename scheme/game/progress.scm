;; progress.scm — the player's growth: experience becomes a level, and the
;; level sets the body (max hp) and the swing bonus.
;;
;; Experience is player state, not quest state: quests only hand out `xp`
;; numbers in their stage rewards, while this module owns the counter, derives
;; the level from data/progress.scm and answers what that level means.
;;
;; The curve is derived, never stored: save files only carry xp, so tuning the
;; thresholds in data/progress.scm re-reads correctly on the next load. A
;; level-up restores the player to the new maximum — the reward is meant to be
;; felt immediately, and Godot renders the line from the bridge signal.
;;
;; Bridge surface:
;;   game:debug-xp n   add xp deterministically, returns (xp level max-hp power)
;; game:quests carries level / xp-in-level / xp-level-need for the HUD and log.

(require "game.util")
(require "game.data.progress")
(require "game.entities")

(define *xp* 0)

(define (progress:xp) *xp*)

;; ---- level curve ------------------------------------------------------------

;; Row layout: (level at max-hp power). A row is current when its threshold is
;; the last one not above the player's xp.
(define (progress:row)
  (let loop ((rows *level-steps*) (best (car *level-steps*)))
    (cond ((null? rows) best)
          ((<= (cadr (car rows)) *xp*) (loop (cdr rows) (car rows)))
          (else best))))

;; The first row above the current one, or #f at the end of the curve.
(define (progress:next-row)
  (let loop ((rows *level-steps*))
    (cond ((null? rows) #f)
          ((> (cadr (car rows)) *xp*) (car rows))
          (else (loop (cdr rows))))))

(define (progress:level) (car (progress:row)))
(define (progress:max-hp) (caddr (progress:row)))
(define (progress:power) (cadddr (progress:row)))

;; Experience earned inside the current level: 40 / 60 style progress for the
;; HUD. At the top of the curve the need is 0 and the bar reads as full.
(define (progress:xp-in-level)
  (- *xp* (cadr (progress:row))))

(define (progress:xp-level-need)
  (let ((next (progress:next-row)))
    (if next (- (cadr next) (cadr (progress:row))) 0)))

;; ---- experience -------------------------------------------------------------

;; Add xp and, when that crosses a threshold, stand the player back up at the
;; new maximum. Returns the same tuple game:debug-xp hands to the GM.
(define (progress:add-xp! n)
  (let ((before (progress:level)))
    (set! *xp* (max 0 (+ *xp* n)))
    (let ((after (progress:level)))
      (if (> after before)
          (entity-set-hp! 'player (progress:max-hp)))
      (list *xp* after (progress:max-hp) (progress:power)))))

(define (progress:reset!)
  (set! *xp* 0))

;; ---- bridge entries ---------------------------------------------------------

(define (game:debug-xp n)
  (progress:add-xp! (if (number? n) n 0)))

;; ---- save slots -------------------------------------------------------------
(register-save-slot! 'xp (lambda () *xp*) (lambda (v) (set! *xp* v)) 0)
