;; entities.scm — runtime registry of things the rule engine can act on.
;;
;; Godot owns the nodes, coordinates and sprites. On every map load it scans
;; the scene for interactable things (trees, signs, chests, ...) and sends one
;; flat list through `game:register-entities`:
;;
;;   ((id type (tags ...) ((prop . value) ...)) ...)
;;
;; The ids are strings chosen by Godot (for example "village:tree:12" or
;; "smithy:Chest"). Scheme converts them to symbols and owns only the mutable
;; state that rules change: type, hp and props. No coordinate is stored here.
;;
;; A type id that is not in the registry (a carried item, for instance) is a
;; valid entity view too: its type is the id itself and tags/props fall back to
;; data/types.scm. That is how the axe can be the host of an act/use event
;; without existing as a scene node.

(require "game.util")
(require "game.data.types")
(require "game.creature-level")

;; id -> (type hp tags props-alist)
(define *entities* '())

;; ---- registration ----------------------------------------------------------

;; rows: id string, type string, tags list of strings, props list of
;; (key-string value) pairs. Godot sends the whole map at once, so the registry
;; is replaced: dormant maps do not keep stale nodes in the live world.
(define (game:register-entities rows)
  ;; The player is re-registered on every map load like every other scene
  ;; actor, but its health is journey state: walking into the smithy must not
  ;; heal a wound. Keep the old hp across the rebuild; `reset-entities!` (a hot
  ;; reload / death restart) drops the registry entirely, so hp starts full.
  (let ((had-player (entity-get 'player))
        (old-player-hp (entity-hp 'player)))
    (set! *entities* '())
    (for-each (lambda (row)
                (entity-register! (string->symbol (car row))
                                  (string->symbol (cadr row))
                                  (caddr row)
                                  (pairs->alist (cadddr row))))
              rows)
    (when had-player
      (entity-set-hp! 'player old-player-hp)))
  (length *entities*))

(define (pairs->alist pairs)
  (map (lambda (p) (cons (string->symbol (car p)) (cadr p))) pairs))

;; A generated creature arrives with its authored `level` / `affix` props.
;; Derive the scaled stats once here, so every consumer (hp at registration,
;; atk on a bite, xp/loot at death) reads the same numbers from the instance.
;; Non-creatures keep the plain type defaults; an unlevelled creature keeps the
;; species row exactly as authored.
(define (entity-register! id type tags props)
  (let* ((extra (if (is-a type 'actor/creature)
                    (let ((lv (alist-get props 'level))
                          (af (alist-get props 'affix)))
                      (creature-level:props type
                                            (if (number? lv) lv 1)
                                            (if (string? af) af "none")))
                    '()))
         (all (append extra props))
         (hp (let ((v (alist-get all 'hp)))
               (if (number? v) v (type-hp type)))))
    (set! *entities* (alist-put *entities* id (list type hp tags all)))))

(define (entity-destroy! id)
  (set! *entities* (alist-delete id *entities* eq?)))

;; ---- queries ---------------------------------------------------------------

;; The full entry, or #f. A thing that is not a scene entity still has a view
;; built from its type data (see the header).
(define (entity-get id)
  (assoc id *entities*))

(define (entity-type id)
  (let ((e (entity-get id)))
    (if e (cadr e) id)))

(define (entity-hp id)
  (let ((e (entity-get id)))
    (if e (caddr e) (type-hp id))))

(define (entity-tags id)
  (let ((e (entity-get id)))
    (if e (cadddr e) (type-tags id))))

(define (entity-props id)
  (let ((e (entity-get id)))
    (if e
        (car (cddddr e))
        (let ((p (type-props id)))
          (if p (hash-table->alist p) '())))))

(define (entity-prop id key)
  (alist-get (entity-props id) key))

;; Authored prose can change with a fact. A readable with `text-when-fact`
;; shows `text-when` once that fact is 1, otherwise its normal `text`. Kept
;; in data so reading stays a verb and the world is not rewritten.
(define (entity-read-text id)
  (let* ((base (entity-prop id 'text))
         (fact (entity-prop id 'text-when-fact))
         (alt (entity-prop id 'text-when))
         (key (if (symbol? fact) fact
                  (if (string? fact) (string->symbol fact) #f)))
         (v (if key (story:fact key) #f)))
    (if (and (string? alt)
             (or (eq? v #t) (equal? v 1) (equal? v "1")))
        alt
        (if (string? base) base ""))))

(define (entity-set-prop! id key value)
  (let ((e (entity-get id)))
    (when e
      (set-car! (cddddr e) (alist-put (car (cddddr e)) key value)))))

(define (entity-remove-prop! id key)
  (let ((e (entity-get id)))
    (when e
      (set-car! (cddddr e) (alist-delete key (car (cddddr e)) eq?)))))

(define (entity-has-tag? id tag)
  (if (member tag (entity-tags id)) #t #f))

;; ---- modifications ---------------------------------------------------------

(define (entity-set-hp! id n)
  (let ((e (entity-get id)))
    (when e (set-car! (cddr e) n))))

(define (entity-add-hp! id delta)
  (entity-set-hp! id (+ (entity-hp id) delta)))

;; Rebuild the entry with the new type's tags and health; props survive (a
;; felled tree keeps whatever the transform wrote, such as its regrow
;; deadline). Regrowing a stump therefore comes back at the tree's full hp.
(define (entity-transform-type! id new-type)
  (let ((e (entity-get id)))
    (when e
      (set! *entities*
            (alist-put *entities* id
                       (list new-type (type-hp new-type) (type-tags new-type)
                             (entity-props id)))))))

(define (entity-ids)
  (map car *entities*))

;; ---- debug -----------------------------------------------------------------

(define (game:entity-ids)
  (map car *entities*))

(define (game:debug-entity id)
  (let ((e (entity-get (string->symbol id))))
    (if e
        ;; entry layout is (id type hp tags props)
        (list (symbol->string (cadr e))      ; type
              (caddr e)                      ; hp
              (cadddr e)                     ; tags
              (map (lambda (kv)
                     (list (symbol->string (car kv)) (cdr kv)))
                   (car (cddddr e))))        ; props
        #f)))

(define (reset-entities!)
  (set! *entities* '()))

;; ---- save slots -------------------------------------------------------------
(register-save-slot! 'entities (lambda () *entities*)
  (lambda (v) (set! *entities* v)) '())
