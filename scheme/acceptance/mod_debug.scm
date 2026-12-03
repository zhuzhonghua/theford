;; mod_debug.scm — OPTIONAL test-only module for the mod pipeline.
;;
;; This file lives with the acceptance scripts, NOT with game content. Delete
;; it, its (require "acceptance.mod_debug") line in main.scm, and scripts/gm/
;; to ship: the release build then has no stub patches, no test stone, and no
;; dev probes. Every in-world line below is prefixed [STUB] so it is obvious
;; in play that it came from a fixed test patch, never from the LLM.
;;
;; The production mod.scm exposes one seam, *mod-propose-hook*, default #f.
;; This test module fills it; with no hook the shipped game only ever gets
;; rule patches from the local model.

(require "game.util")
(require "game.mod")

;; The test stone type exists only while this test module is loaded. It is
;; deliberately absent from data/types.scm and data/mod.scm, so a release
;; build has no such type at all.
(define (mod-debug:register-type)
  (if (not (hash-table-exists? *types* 'fixture/demo-stone))
      (hash-table-set! *types* 'fixture/demo-stone
        (let ((h (make-hash-table)))
          (hash-table-set! h 'name "[STUB] 试炼石")
          (hash-table-set! h 'tags '("stone"))
          h)))
  #t)

(mod-debug:register-type)
;; game:reload re-requires data/types.scm and wipes dev types; re-register.
(set! *after-reload-hook* mod-debug:register-type)

;; ---- fixed test patches (never used by the shipped game) --------------------

(define *mod-demo*
  '(patch (id "mod/demo-stone") (on "impulse/handle") (host fixture/demo-stone)
          (tree (do (log (text "[STUB] 试炼石泛起水光，像在回应你。"))
                    (vfx (fx "splash"))))))

(define *mod-transform*
  '(patch (id "mod/stone-crumble") (on "impulse/handle") (host fixture/demo-stone)
          (tree (do (log (text "[STUB] 试炼石裂开了，露出底下的泥土。"))
                    (transform (into fixture/stump))))))

(define *mod-spawn*
  '(patch (id "mod/stone-ore") (on "impulse/handle") (host fixture/demo-stone)
          (tree (do (log (text "[STUB] 试炼石裂开，掉出两块铁矿石。"))
                    (spawn (type item/material/ore) (at host) (count 2))
                    (transform (into fixture/stump))))))

(define *mod-emit*
  '(patch (id "mod/stone-strike") (on "impulse/handle") (host fixture/demo-stone)
          (tree (do (log (text "[STUB] 试炼石里钻出一道水刃，擦过了你。"))
                    (emit (impulse strike) (to actor))
                    (transform (into fixture/stump))))))

;; Stub replacements for the real landmarks, used by deterministic acceptance.
(define *mod-stele*
  '(patch (id "mod/stele-glow") (on "impulse/handle") (host fixture/stele)
          (tree (do (log (text "[STUB] 石碑上的字迹微微发亮：渡口的风还在讲旧事。"))
                    (vfx (fx "sparkle"))))))

(define *mod-ancient*
  '(patch (id "mod/ancient-mark") (on "impulse/handle") (host fixture/ancient-tree)
          (tree (do (log (text "[STUB] 古树的刻痕里渗出微光：旧渡口的方向。"))
                    (vfx (fx "leaves"))))))

(define *mod-bad*
  '(patch (id "mod/bad-op") (on "impulse/handle") (host fixture/demo-stone)
          (tree (do (destroy)))))

;; Readable landmarks may learn lore, never a physical change: this patch is
;; syntactically fine but the validator must reject the transform.
(define *mod-stele-tree-bad*
  '(patch (id "mod/stele-tree") (on "impulse/handle") (host fixture/stele)
          (tree (do (log (text "[STUB] no"))
                    (transform (into fixture/tree))))))

(define (mod:by-name which)
  (cond ((string=? which "bad") *mod-bad*)
        ((string=? which "transform") *mod-transform*)
        ((string=? which "spawn") *mod-spawn*)
        ((string=? which "emit") *mod-emit*)
        ((string=? which "stele") *mod-stele*)
        ((string=? which "stele-transform") *mod-stele-tree-bad*)
        ((string=? which "ancient") *mod-ancient*)
        (else *mod-demo*)))

;; ---- stub mode + the one seam into the production pipeline ------------------

(define *mod-mode* 'model)   ; model | stub-good | stub-bad

(define (game:mod-set-mode mode)
  (set! *mod-mode* (string->symbol mode))
  (symbol->string *mod-mode*))

(define (game:mod-mode)
  (symbol->string *mod-mode*))

;; Production game:mod-install takes patch DATA; the GM test command passes a
;; name. Resolve here and hand the data to the production installer.
(define (game:mod-install-named which)
  (game:mod-install (mod:by-name which)))

;; Stub modes: stub-good / stub-bad always answer the same; stub-retry returns
;; a broken patch first and a good one once it sees the retry text, so the
;; retry loop can be verified deterministically without the model.
(set! *mod-propose-hook*
      (lambda (type host kind retry-text)
        (cond ((eq? *mod-mode* 'stub-good)
               (cond ((string=? type "fixture/stele") *mod-stele*)
                     ((string=? type "fixture/ancient-tree") *mod-ancient*)
                     (else *mod-demo*)))
              ((eq? *mod-mode* 'stub-bad) *mod-bad*)
              ((eq? *mod-mode* 'stub-retry)
               (if (string=? retry-text "") *mod-bad* *mod-demo*))
              (else #f))))

;; ---- dev target registration (the test object Godot spawns) -----------------

(define (game:mod-register-target id)
  (entity-register! (string->symbol id) 'fixture/demo-stone
                    '("stone") '())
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

;; Read-only dev view of the exact prompt a turn would build (no model run).
;; Read-only dev view of sandbox replay counts for a patch, plus a deliberately
;; endless-yield patch (spawn with no cost) to prove the guard works.
(define (game:debug-mod-sandbox p)
  (mod:sandbox p))

(define *mod-endless*
  '(patch (id "mod/endless") (on "impulse/handle") (host fixture/stele)
          (tree (do (spawn (type item/material/ore) (at host) (count 3))))))

(define (game:debug-mod-endless)
  (mod:sandbox *mod-endless*))

;; A patch aimed at an already-answered leaf: sign + impulse/handle is exactly
;; the authored fixture/sign-read rule. The open-leaf guard must reject it.
(define *mod-occupied-leaf*
  '(patch (id "mod/occupied") (on "impulse/handle") (host fixture/sign)
          (tree (do (log (text "[STUB] 覆盖作者规则"))))))

(define (game:debug-mod-occupied-leaf)
  (mod:validate *mod-occupied-leaf*))

;; Patches carrying their own expectation: one correct, one wrong. install()
;; replays in the sandbox and enforces the expectation.
(define *mod-tested-good*
  '(patch (id "mod/tested-good") (on "impulse/handle") (host fixture/stele)
          (tree (do (log (text "[STUB] 测试通过")) (vfx (fx "sparkle"))))
          (test (expect "log" 1) (expect "vfx" 1))))

(define *mod-tested-bad*
  '(patch (id "mod/tested-bad") (on "impulse/handle") (host fixture/stele)
          (tree (do (log (text "[STUB] 测试失败"))))
          (test (expect "log" 2))))

(define (game:debug-mod-test-good)
  (mod:install *mod-tested-good*))

(define (game:debug-mod-test-bad)
  (mod:install *mod-tested-bad*))

(define (game:debug-mod-sandbox-demo)
  (mod:sandbox *mod-demo*))

(define (game:debug-mod-attempts) *mod-last-attempts*)

(define (game:debug-mod-prompt type host kind scenario)
  (mod:build-prompt type host kind scenario))

(define (game:debug-mod-add-host type scene)
  (hash-table-set! *mod-data* 'hosts
    (append (table-ref *mod-data* 'hosts '())
            (list (list type type scene))))
  (set! *mod-grammar* (mg-mod-grammar #f))
  (set! *mod-grammar-readable* (mg-mod-grammar #t))
  (set! *mod-prompt-template* (mg-mod-prompt #f))
  (set! *mod-prompt-template-readable* (mg-mod-prompt #t))
  (length (mod-host-types)))

(define (game:mod-eval n)
  (let loop ((i 0) (valid 0) (parsed 0) (samples '()))
    (if (>= i n)
        (list valid parsed (reverse samples))
        (let* ((raw (mod:generate "fixture/stele" "ferry-stele" "impulse/handle"
                                  (list "map=village" "weather=sun") ""))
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
