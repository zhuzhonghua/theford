;; creature_level.scm — creature levels and affixes: a difficulty curve for the
;; wild, built entirely from the species row in data/types.scm.
;;
;; A level scales the species' hp / atk / xp and adds loot; an affix is a second
;; multiplier on top and prefixes the display name. Both are authored on the
;; map's creature spec and travel with the generated layout, so the numbers a
;; creature is born with are the numbers the rule engine spends at death.
;;
;; Layer boundary: this module only derives numbers and prose. It never touches
;; a coordinate or A*, and it never decides a blow — rules.scm still does that.
;; Godot receives the derived row over the bridge for the display name and the
;; speed multiplier; the authoritative scaled stats are written into the entity
;; props at registration (see entities.scm).
;;
;; Bridge surface:
;;   game:creature-stats type level affix
;;       → (hp atk xp drop-count display-name speed%) or #f for unknown types

(require "game.util")
(require "game.data.creature-levels")
(require "game.data.types")

;; The last row whose level is not above the requested one, like progress:row.
(define (creature-level:row level)
  (let loop ((rows *creature-level-steps*)
             (best (car *creature-level-steps*)))
    (cond ((null? rows) best)
          ((<= (car (car rows)) level) (loop (cdr rows) (car rows)))
          (else best))))

;; Affixes arrive as strings over the bridge and as symbols from map data.
(define (creature-level:affix-key name)
  (cond ((not name) 'none)
        ((symbol? name) name)
        ((string? name) (string->symbol name))
        (else 'none)))

(define (creature-level:affix name)
  (let ((key (creature-level:affix-key name)))
    (if (eq? key 'none) #f (table-ref *creature-affixes* key #f))))

(define (creature-level:pct aff key)
  (if aff (table-ref aff key 100) 100))

(define (creature-level:prefix aff)
  (if aff (table-ref aff 'name "") ""))

;; Integer percentages, exact and deterministic: base * level% * affix% / 10000.
(define (creature-level:scale base a b)
  (max 0 (quotient (* base a b) 10000)))

;; (hp atk xp drop-count display-name speed%) — the whole derived row. Every
;; field is bridge-marshalable (numbers plus one string).
(define (creature-level:stats type level affix)
  (let* ((lv (if (number? level) level 1))
         (row (creature-level:row lv))
         (af (creature-level:affix affix))
         (hp (max 1 (creature-level:scale (type-prop type 'hp 1)
                                          (cadr row)
                                          (creature-level:pct af 'hp))))
         (atk (max 1 (creature-level:scale (type-prop type 'atk 1)
                                           (caddr row)
                                           (creature-level:pct af 'atk))))
         (xp (creature-level:scale (type-prop type 'xp 0)
                                   (cadddr row)
                                   (creature-level:pct af 'xp)))
         (drop (+ (type-prop type 'drop-count 0)
                  (car (cddddr row))
                  (if af (table-ref af 'drop 0) 0)))
         (name (string-append (creature-level:prefix af) (type-name type)))
         (speed (creature-level:scale 100 100
                                      (creature-level:pct af 'speed))))
    (list hp atk xp drop name speed)))

;; Stats written onto a freshly registered creature. Death-line, drop-type and
;; tags are deliberately left on the species row: an affix changes numbers and
;; the name, not authorship of the prose or the loot kind.
(define (creature-level:props type level affix)
  (let ((s (creature-level:stats type level affix)))
    (list (cons 'hp (car s))
          (cons 'maxHp (car s))
          (cons 'atk (cadr s))
          (cons 'xp (caddr s))
          (cons 'drop-count (cadddr s))
          (cons 'display-name (car (cddddr s))))))

(define (game:creature-stats type-id level affix)
  (let ((id (string->symbol type-id)))
    (if (type-body id)
        (creature-level:stats id level affix)
        #f)))
