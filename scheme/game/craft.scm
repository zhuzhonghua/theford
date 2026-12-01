;; craft.scm — station crafting: recipes, needs and the craft action.
;;
;; A recipe is derived from the type table instead of listed separately: a row
;; with
;;   (station = 'anvil)
;;   (makeup = '((item/material/ore 3) ...))
;; is craftable at that station. Adding a recipe is therefore a data edit on
;; data/types.scm, and the panel always agrees with the type data.
;;
;; The station's display name comes from the fixture that stands for it
;; (`fixture/anvil` → "铁砧"), so labels stay in the type data too.
;;
;; The shell opens a station panel by firing an authored rule
;; (fixture/anvil-craft → effect "craft"), and every craft goes through
;; `game:craft`, which owns the bag checks and the count moves. This module
;; never stores recipe state: the panel asks for a fresh view every time.
;;
;; Bridge entries:
;;   game:recipes station → (station-name rows)
;;     rows: (id name sprite station needs can) ...
;;     needs: (type name need have ok) ...
;;   game:craft recipe station → (ok? reason); reason is "ok" | "unknown" |
;;     "station" | "short" | "full", so the panel can say why it failed.

(require "game.util")
(require "game.data.types")
(require "game.inventory")

;; A row is a recipe exactly when it names a station and a makeup. A type with
;; only one of the two stays plain data (a station fixture, a material).
(define (recipe-type? t)
  (and t
       (table-ref t 'station #f)
       (table-ref t 'makeup #f)))

;; "anvil" → fixture/anvil, the type that names and draws the station.
(define (station-type-id station)
  (string->symbol (string-append "fixture/" (symbol->string station))))

(define (station-name station)
  (let ((id (station-type-id station)))
    (if (type-get id) (type-name id) (symbol->string station))))

;; One ingredient line: what it is, how many the recipe wants, how many the
;; bag holds, and whether that is enough.
(define (need-view need)
  (let* ((type (car need))
         (want (cadr need))
         (have (bag-count type)))
    (list (symbol->string type) (type-name type) want have (>= have want))))

(define (needs-view makeup)
  (map need-view makeup))

(define (needs-ok? needs)
  (every? (lambda (row) (list-ref row 4)) needs))

;; One recipe line for the panel. `can` also checks the product fits, so the
;; button is disabled when the bag is full even with all materials at hand.
(define (recipe-view id t)
  (let* ((makeup (table-ref t 'makeup '()))
         (needs (needs-view makeup))
         (sprite (type-field id 'sprite "")))
    (list (symbol->string id)
          (type-name id)
          (if sprite sprite "")
          (symbol->string (table-ref t 'station #f))
          needs
          (if (and (needs-ok? needs) (bag-fits? id 1)) #t #f))))

;; Every recipe for one station, in type-table order. The table order is the
;; data author's order; a different order is a data change, not a code one.
(define (recipes-for station)
  (let loop ((rows (hash-table->alist *types*)) (out '()))
    (if (null? rows)
        (reverse out)
        (let* ((id (caar rows))
               (t (cdar rows)))
          (if (and (recipe-type? t)
                   (eq? (table-ref t 'station #f) station))
              (loop (cdr rows) (cons (recipe-view id t) out))
              (loop (cdr rows) out))))))

(define (game:recipes station)
  (let ((station (string->symbol station)))
    (list (station-name station) (recipes-for station))))

;; Craft `recipe` at `station`. The station argument is the panel that is open,
;; so a recipe can never be crafted from a panel it does not belong to.
(define (game:craft recipe station)
  (let* ((id (string->symbol recipe))
         (station (string->symbol station))
         (t (type-get id)))
    (cond
      ((not (recipe-type? t)) (list #f "unknown"))
      ((not (eq? (table-ref t 'station #f) station)) (list #f "station"))
      ((not (needs-ok? (needs-view (table-ref t 'makeup '()))))
       (list #f "short"))
      ((not (bag-fits? id 1)) (list #f "full"))
      (else
       ;; Materials first, product second: if the bag had exactly the
       ;; materials' slots free this is the order that always fits.
       (for-each (lambda (need) (bag-remove! (car need) (cadr need)))
                 (table-ref t 'makeup '()))
       (bag-add! id 1)
       (list #t "ok")))))
