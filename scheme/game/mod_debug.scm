;; mod_debug.scm — OPTIONAL debug module for the mod pipeline.
;;
;; Delete this file and remove its (require "game.mod_debug") line in main.scm
;; to ship a build whose only rule patches come from the LLM. It contains:
;;   * deterministic stub patches (GM `mod demo/bad/transform/spawn/emit`)
;;   * stub mode selection (GM `mod mode stub-good|stub-bad|model`)
;;   * a demo target type + GM registration helper (test object, not authored)
;;   * dev probes: vocab/grammar, generation eval, restore check, add-host
;;
;; The production module exposes one seam, *mod-propose-hook*, which this file
;; fills; with no hook the shipped game never runs any stub path.

(require "game.util")
(require "game.mod")

;; The test stone's type exists only while this debug module is loaded. It is
;; deliberately absent from data/types.scm and data/mod.scm, so a release build
;; (which does not require this file) has no such type at all. Registering it
;; in the loaded type table is enough for the validator to accept stub patches.
(if (not (hash-table-exists? *types* 'fixture/demo-stone))
    (hash-table-set! *types* 'fixture/demo-stone
      (let ((h (make-hash-table)))
        (hash-table-set! h 'name "试炼石")
        (hash-table-set! h 'tags '("stone" "readable"))
        h)))

;; ---- stub patches -----------------------------------------------------------

(define *mod-demo*
  '(patch (id "mod/demo-stone") (on "impulse/handle") (host fixture/demo-stone)
          (tree (do (log (text "试炼石泛起水光，像在回应你。"))
                    (vfx (fx "splash"))))))

(define *mod-transform*
  '(patch (id "mod/stone-crumble") (on "impulse/handle") (host fixture/demo-stone)
          (tree (do (log (text "试炼石裂开了，露出底下的泥土。"))
                    (transform (into fixture/stump))))))

(define *mod-spawn*
  '(patch (id "mod/stone-ore") (on "impulse/handle") (host fixture/demo-stone)
          (tree (do (log (text "试炼石裂开，掉出两块铁矿石。"))
                    (spawn (type item/material/ore) (at host) (count 2))
                    (transform (into fixture/stump))))))

(define *mod-emit*
  '(patch (id "mod/stone-strike") (on "impulse/handle") (host fixture/demo-stone)
          (tree (do (log (text "试炼石里钻出一道水刃，擦过了你。"))
                    (emit (impulse strike) (to actor))
                    (transform (into fixture/stump))))))

(define *mod-stele*
  '(patch (id "mod/stele-glow") (on "impulse/handle") (host fixture/stele)
          (tree (do (log (text "石碑上的字迹微微发亮：渡口的风还在讲旧事。"))
                    (vfx (fx "sparkle"))))))

(define *mod-ancient*
  '(patch (id "mod/ancient-mark") (on "impulse/handle") (host fixture/ancient-tree)
          (tree (do (log (text "古树的刻痕里渗出微光：旧渡口的方向。"))
                    (vfx (fx "leaves"))))))

(define *mod-bad*
  '(patch (id "mod/bad-op") (on "impulse/handle") (host fixture/demo-stone)
          (tree (do (destroy)))))

(define (mod:by-name which)
  (cond ((string=? which "bad") *mod-bad*)
        ((string=? which "transform") *mod-transform*)
        ((string=? which "spawn") *mod-spawn*)
        ((string=? which "emit") *mod-emit*)
        ((string=? which "stele") *mod-stele*)
        ((string=? which "ancient") *mod-ancient*)
        (else *mod-demo*)))

;; ---- stub mode + the one seam into the production pipeline ------------------

(define *mod-mode* 'model)   ; model | stub-good | stub-bad

(define (game:mod-set-mode mode)
  (set! *mod-mode* (string->symbol mode))
  (symbol->string *mod-mode*))

(define (game:mod-mode)
  (symbol->string *mod-mode*))

;; The production game:mod-install takes patch DATA. The GM dev command passes
;; a name; resolve it here and hand the data to the production installer.
(define (game:mod-install-named which)
  (game:mod-install (mod:by-name which)))

(set! *mod-propose-hook*
      (lambda (type host kind)
        (cond ((eq? *mod-mode* 'stub-good)
               (cond ((string=? type "fixture/stele") *mod-stele*)
                     ((string=? type "fixture/ancient-tree") *mod-ancient*)
                     (else *mod-demo*)))
              ((eq? *mod-mode* 'stub-bad) *mod-bad*)
              (else #f))))

;; ---- dev target registration (the test object Godot spawns) -----------------

(define (game:mod-register-target id)
  (entity-register! (string->symbol id) 'fixture/demo-stone
                    '("stone" "readable") '())
  (length *entities*))

(define (game:mod-unregister-target id)
  (entity-destroy! (string->symbol id))
  (length *entities*))

;; ---- dev probes -------------------------------------------------------------

(define (game:debug-mod-check which)
  (mod:validate (mod:by-name which)))

(define (game:debug-mod-vocab)
  (list (cons 'hosts (string-join (mod-host-types) " "))
        (cons 'events (string-join *mod-events* " "))
        (cons 'fx (string-join *mod-fx* " "))
        (cons 'grammar *mod-grammar*)
        (cons 'prompt *mod-prompt-template*)))

(define (game:debug-mod-add-host type scene)
  (hash-table-set! *mod-data* 'hosts
    (append (table-ref *mod-data* 'hosts '())
            (list (list type type scene))))
  (set! *mod-grammar* (mg-mod-grammar))
  (set! *mod-prompt-template* (mg-mod-prompt))
  (length (mod-host-types)))

(define (game:mod-eval n)
  (let loop ((i 0) (valid 0) (parsed 0) (samples '()))
    (if (>= i n)
        (list valid parsed (reverse samples))
        (let* ((raw (mod:generate "fixture/stele" "ferry-stele" "impulse/handle"))
               (p (mod:parse raw))
               (ok (if p (car (mod:validate p)) #f))
               (short (substring raw 0 (min 600 (string-length raw)))))
          (loop (+ i 1)
                (+ valid (if ok 1 0))
                (+ parsed (if p 1 0))
                (cons short samples))))))

(define (game:mod-restore-test)
  (mod:restore-rows (list (mod:patch-to-row *mod-stele*)
                          (mod:patch-to-row *mod-bad*))))
