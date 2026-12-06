;; relation.scm — 村民熟识度（how well the player knows a villager）。
;;
;; One counter per villager: how many times you have dealt with them. The
;; counter is fed only by things that already exist — a real talk turn, and
;; handing in a quest — so this module adds no new interaction to the game.
;; The tier is derived from the counter (data/relations.scm), never stored, so
;; there is nothing to keep in sync and a data edit changes every save.
;;
;; What a tier does:
;;   1. one line in the dialogue prompt (how freely the villager speaks)
;;   2. one dimension in the learned-line cache key (a 生疏 line must not be
;;      replayed after the player has become 熟识 — otherwise the tone would
;;      never actually change)
;;   3. a label on the name plate / status panel, and one message when the tier
;;      goes up, so the player can see it happen
;;
;; It changes nothing else: no quest state, no story facts, no schedule, no bag,
;; no xp. The counter is run-time state and goes into the save ('relations).

(require "game.util")
(require "game.data.relations")
(require "game.data.people")
(require "game.npcs")

;; alist: npc symbol -> number of 打交道. A villager with no entry is at 0, so a
;; fresh boot needs no initialisation loop.
(define *relations* '())

;; Only real villagers have a relationship; fixture ids and the narrator do not.
(define (npc-known? id)
  (and id (any? (lambda (n) (eq? n id)) *npcs*)))

(define (relation-count npc)
  (let ((hit (alist-get *relations* npc)))
    (if hit hit 0)))

(define (relation-tier-row tier)
  (table-ref *relation-tiers* tier #f))

;; The last tier in *relation-tier-order* whose `min` is reached.
(define (relation-tier npc)
  (let ((n (relation-count npc)))
    (let loop ((ts *relation-tier-order*) (acc 'stranger))
      (cond ((null? ts) acc)
            ((<= (table-ref (relation-tier-row (car ts)) 'min 0) n)
             (loop (cdr ts) (car ts)))
            (else (loop (cdr ts) acc))))))

(define (relation-label npc)
  (let ((row (relation-tier-row (relation-tier npc))))
    (if row (table-ref row 'label "生疏") "生疏")))

(define (relation-hint npc)
  (let ((row (relation-tier-row (relation-tier npc))))
    (if row (table-ref row 'hint "") "")))

;; Cache-key dimension. "x" for anything that is not a villager (a readable
;; fixture, the narrator, a reaction), so those keys stay exactly as before.
(define (relation-bucket npc)
  (cond ((not (npc-known? npc)) "x")
        ((eq? (relation-tier npc) 'close) "2")
        ((eq? (relation-tier npc) 'known) "1")
        (else "0")))

;; The message-stack line for reaching `tier`, with the villager's name filled
;; in; "" when that tier has no note (the starting tier).
(define (relation-note tier npc)
  (let* ((row (relation-tier-row tier))
         (note (if row (table-ref row 'note "") "")))
    (if (string=? note "")
        ""
        (string-fill note (list (cons "{who}" (npc-display npc)))))))

;; Add n 打交道. Returns the new counter; the caller compares the tier before
;; and after the turn to know whether to announce it (a quest reward and the
;; chat gain can land in the same turn).
(define (relation-gain! npc n)
  (if (not (npc-known? npc))
      (relation-count npc)
      (let ((total (+ (relation-count npc) n)))
        (set! *relations* (alist-put *relations* npc total))
        total)))

;; Read-only prompt line; "" for non-villagers so the placeholder disappears
;; instead of leaving an empty sentence in the prompt.
(define (relation-prompt-line npc)
  (if (not (npc-known? npc))
      ""
      (string-fill *relation-prompt-line*
        (list (cons "{who}" (npc-display npc))
              (cons "{tier}" (relation-label npc))
              (cons "{hint}" (relation-hint npc))))))

;; ---- bridge ----------------------------------------------------------------

;; (count label hint) for one villager.
(define (game:relation npc)
  (let ((id (string->symbol npc)))
    (list (relation-count id) (relation-label id) (relation-hint id))))

;; (id display count label) per villager, for the GM list and the status panel.
(define (game:relations)
  (map (lambda (id)
         (list (symbol->string id) (npc-display id)
               (relation-count id) (relation-label id)))
       *npcs*))

;; Acceptance / GM: put a villager at an exact counter, so a replay can stand at
;; the edge of a tier instead of chatting four times to get there.
(define (game:debug-set-relation npc n)
  (let ((id (string->symbol npc)))
    (set! *relations* (alist-put *relations* id n))
    (relation-label id)))

(define (reset-relations!)
  (set! *relations* '()))

;; ---- save slot --------------------------------------------------------------
(register-save-slot! 'relations (lambda () *relations*)
  (lambda (v) (set! *relations* v)) '())
