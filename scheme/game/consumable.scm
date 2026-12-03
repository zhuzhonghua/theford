;; consumable.scm — items you eat or drink for an immediate, bounded effect.
;;
;; The effect lives in the type data: any type whose props carry a positive
;; `heal` number is a consumable, and nothing else is. game:consume checks the
;; bag, applies the effect to the player entity, and removes exactly one from
;; the stack. It never writes quest state, story facts or an NPC schedule —
;; the only state it touches is the bag stack and the player's hp.
;;
;; Godot asks for the view after a consume: bag and hp are already state-bearing
;; replies (game:bag / game:hp), so no new snapshot slot or absorber is needed.

(require "game.data.types")
(require "game.entities")
(require "game.inventory")
(require "game.combat")

;; (game:consume item-type) → (ok? hp healed reason)
;;   ok?    #t when one item was used
;;   hp     the player's health after the attempt (also on refusal)
;;   healed health actually restored (may be less than the type's `heal` when
;;          clamped to maxHp; 0 on refusal)
;;   reason "ok" | "empty" | "full" | "not-consumable"
(define (game:consume item)
  (let* ((type (string->symbol item))
         (heal (type-prop type 'heal #f))
         (hp (player-hp))
         (cap (player-max-hp))
         (have (bag-count type)))
    (cond
      ((not (and (number? heal) (> heal 0)))
       (list #f hp 0 "not-consumable"))
      ((<= have 0)
       (list #f hp 0 "empty"))
      ((>= hp cap)
       ;; Do not waste food at full health — the item stays in the bag.
       (list #f hp 0 "full"))
      (else
       (let ((gain (min heal (- cap hp))))
         (bag-remove! type 1)
         (entity-set-hp! 'player (+ hp gain))
         (list #t (+ hp gain) gain "ok"))))))
