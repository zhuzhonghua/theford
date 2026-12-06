;; gift.scm — 送礼：把背包里的东西变成熟识度，一天一位住民一件。
;;
;; Scheme owns every judgement: the panel only paints the bag rows returned by
;; game:gifts and forwards a click. Item families come from the type tags, the
;; villager's taste comes from data/gifts.scm, and the counter is the same one
;; talking and handing in quests already use (relation.scm). A gift changes only
;; the bag and that counter — no coins, quests, facts, schedules, xp or LLM call.
;;
;; Bridge surface:
;;   game:gifts npc-id       → (id display tier given-today (row ...))
;;     row = (id name sprite family feeling have can-give)
;;   game:give npc-id item-id → (ok? reason line count tier note)
;;     reason = ok|unknown|short|today|disliked; line/note are Chinese text
;;   game:debug-gift-reset   → #f  (GM / acceptance: clear the day ledger)
;;
;; A disliked gift is refused before anything is taken: the player never loses
;; an item for guessing wrong. One gift per villager per game day keeps the
;; 亲近 tier from being bought in a single shop run.

(require "game.util")
(require "game.data.gifts")
(require "game.data.types")
(require "game.time")
(require "game.inventory")
(require "game.relation")

;; alist: npc symbol -> the game day on which they last received a gift.
(define *gift-days* '())

(define (reset-gifts!)
  (set! *gift-days* '()))

(define (gift-taste-row npc)
  (table-ref *gift-tastes* npc #f))

;; Family from the type's own tags, so a new item is gift-able without touching
;; this file. Order matters: medicine before material-style fallbacks.
(define (gift-family type)
  (cond ((type-has-tag? type "food") 'food)
        ((type-has-tag? type "herb") 'herb)
        ((or (type-has-tag? type "ore")
             (type-has-tag? type "material:iron")) 'iron)
        ((type-has-tag? type "gelatinous") 'gel)
        ((type-has-tag? type "wooden") 'wood)
        ((type-has-tag? type "stone") 'stone)
        ((or (type-has-tag? type "medicine")
             (type-has-tag? type "salve")) 'medicine)
        ((is-a type 'item/tool) 'tool)
        ((is-a type 'item/weapon) 'weapon)
        (else 'other)))

(define (gift-feeling npc family)
  (let ((row (gift-taste-row npc)))
    (cond ((not row) 'neutral)
          ((member family (table-ref row 'likes '())) 'liked)
          ((member family (table-ref row 'dislikes '())) 'disliked)
          (else 'neutral))))

(define (gift-given-today? npc)
  (let ((day (alist-get *gift-days* npc)))
    (if (and (number? day) (= day (car (clock-at *tick*)))) #t #f)))

(define (gift-family-label family)
  (table-ref *gift-family-labels* family "杂物"))

(define (gift-feeling-label feeling)
  (table-ref *gift-taste-labels* feeling "还行"))

;; A bag row is (id count display-name sprite-key slots).
(define (gift-row npc row)
  (let* ((type (string->symbol (car row)))
         (family (gift-family type))
         (feeling (gift-feeling npc family))
         (have (cadr row)))
    (list (car row) (caddr row) (if (> (length row) 3) (cadddr row) "")
          (symbol->string family)
          (symbol->string feeling)
          have
          (if (and (> have 0) (not (gift-given-today? npc))) #t #f))))

(define (gift-view npc)
  (list (symbol->string npc)
        (npc-display npc)
        (relation-label npc)
        (if (gift-given-today? npc) 1 0)
        (map (lambda (r) (gift-row npc r)) (bag-rows))))

(define (gift-line npc feeling)
  (let ((row (gift-taste-row npc)))
    (cond ((eq? feeling 'liked)
           (table-ref row 'like-line *gift-neutral-line*))
          ((eq? feeling 'disliked)
           (table-ref row 'dislike-line *gift-neutral-line*))
          (else *gift-neutral-line*))))

;; ---- bridge ----------------------------------------------------------------

(define (game:gifts npc-string)
  (let ((npc (string->symbol npc-string)))
    (if (npc-known? npc)
        (gift-view npc)
        (list npc-string "" "" 0 '()))))

(define (game:give npc-string item-string)
  (let* ((npc (string->symbol npc-string))
         (type (string->symbol item-string))
         (feeling (gift-feeling npc (gift-family type)))
         (line (gift-line npc feeling)))
    (cond ((not (npc-known? npc))
           (list #f "unknown" "" 0 "" ""))
          ((<= (bag-count type) 0)
           (list #f "short" "" (relation-count npc)
                 (relation-label npc) ""))
          ((gift-given-today? npc)
           (list #f "today" "" (relation-count npc)
                 (relation-label npc) ""))
          ((eq? feeling 'disliked)
           (list #f "disliked" line (relation-count npc)
                 (relation-label npc) ""))
          (else
           (let ((before (relation-tier npc)))
             (bag-remove! type 1)
             (set! *gift-days*
                   (alist-put *gift-days* npc (car (clock-at *tick*))))
             (relation-gain! npc (table-ref *gift-gain* feeling 1))
             (let ((after (relation-tier npc)))
               (list #t "ok" line (relation-count npc)
                     (relation-label npc)
                     (if (eq? before after) "" (relation-note after npc)))))))))

(define (game:debug-gift-reset)
  (reset-gifts!)
  #t)

;; ---- save slot --------------------------------------------------------------

(register-save-slot! 'gifts (lambda () *gift-days*)
  (lambda (v) (set! *gift-days* (if v v '()))) '())
