;; data/mod.scm — the vocabulary the mod layer may propose, as data.
;;
;; Adding a new kind of interactable that can learn a rule is now a data edit:
;;   host-types   exact type ids the model may write as a patch host
;;   host-scenes  one-line situation shown in the prompt for that host
;; Plus the closed vocabulary of events / fx / impulses / spawn types / transform
;; targets. mod.scm builds its GBNF grammar, prompt and whitelist from this file,
;; so no source code changes are needed to add content.
;;
;; Data DSL: `table` (util.scm). Order matters for prompt lines, so table rows
;; are read in their declaration order via hash-table->alist.

(require "game.util")

(define *mod-data*
  (table
    ;; event kinds a patch may answer (mirrors rules.scm's event vocabulary)
    (events = '("impulse/handle" "act/use" "act/hands"))
    ;; Condition heads the model may emit. Each maps to a GBNF production;
    ;; adding one here also opens it in the validator (mod:cond-errors).
    (conds = '(param not fact))
    ;; Story fact keys a patch may TEST (never write). Protected ford.* keys
    ;; are rejected by mod:cond-errors regardless of this list.
    (fact-keys = '(clue.mud clue.rope clue.winch))
    ;; fx names the renderer knows (catalog / effect system)
    (fx = '("splash" "leaves" "poof" "sparkle"))
    ;; impulses an emit may carry
    (impulses = '(strike element handle notify))
    ;; Elements an `element` impulse may carry (rules.scm do-emit reads it).
    (elements = '(fire water ice lightning))
    ;; effect ops allowed in a do tree
    (effects = '(log vfx spawn transform emit))
    ;; item types that can be spawned as pickups (effect_system has art)
    (spawn-types = '("item/material/ore" "item/material/log" "item/material/gel"
                     "item/material/herb" "item/material/stone"))
    ;; types a transform may turn a host into
    (transform-types = '("fixture/stump" "fixture/tree"
                         "fixture/furniture/bed" "fixture/furniture/table"))
    ;; The example patch shown in the prompt, as data. Uses a real landmark so
    ;; the shipped prompt never mentions a test object.
    ;; Schema example only: the placeholder text teaches the shape, it is not
    ;; game content. The model writes the real line at generation time.
    (example = '(patch (id "mod/example") (on "impulse/handle")
                       (host fixture/stele)
                       (tree (do (log (text "〈一句你自己写的中文台词〉"))
                                 (vfx (fx "sparkle"))))))
    ;; Each host row: (type-string display-name situation-line)
    (hosts = (list
               (list "fixture/sign" "木牌" "现在玩家在村口的木牌前按了 E。")
               (list "fixture/stele" "渡口石碑"
                     "现在是渡口村，游客在广场东侧的旧石碑前按了 E。石碑字迹模糊，和渡船缆绳被剪的旧事有关。")
               (list "fixture/ancient-tree" "雾林古树"
                     "现在玩家在雾林小径的一棵古树下按了 E。树身刻着旧渡口的记号，雾气很重。")))))

(define (mod-data key default)
  (let ((d (table-ref *mod-data* key #f)))
    (if d d default)))

(define (mod-host-types)
  (map car (mod-data 'hosts '())))

(define (mod-host-scene type)
  (let loop ((hs (mod-data 'hosts '())))
    (cond ((null? hs) "现在玩家在一块没有作者规则的物件前按了 E。")
          ((string=? (caar hs) type) (caddar hs))
          (else (loop (cdr hs))))))

(define (mod-host-name type)
  (let loop ((hs (mod-data 'hosts '())))
    (cond ((null? hs) type)
          ((string=? (caar hs) type) (cadar hs))
          (else (loop (cdr hs))))))

(define (mod-host? ty)
  (and ty
       (let loop ((hs (mod-data 'hosts '())))
         (cond ((null? hs) #f)
               ((eq? ty (string->symbol (caar hs))) #t)
               (else (loop (cdr hs)))))))
