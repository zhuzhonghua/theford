;; mod.scm — runtime rule patches ("LLM proposes, Scheme decides"), batch 1.
;;
;; A patch is plain s-expression DATA, never code: it is read as a list, checked
;; recursively against a small closed vocabulary, and only then appended to the
;; learned rule library. The model (batch 2) will produce the same s-expression
;; shape under a GBNF grammar; this batch installs a hand-written demo patch so
;; the whole accept/reject/install path can be exercised without a model.
;;
;; The vocabulary is deliberately a subset of rules.scm: no arbitrary Scheme,
;; no user-supplied symbols outside the whitelists, no protected story facts.
;; Unknown effect ops, self-emitted impulses and unbounded yields are rejected.

(require "game.util")
(require "game.data.types")
(require "game.rules")
(require "game.llm")   ; separate sampler/context for patch generation

(define *mod-events*
  '("act/use" "act/hands" "impulse/handle" "impulse/bite"
    "threshold/cross" "time/timer"))
(define *mod-fx* '("leaves" "poof" "splash" "sparkle"))
(define *mod-impulses* '(strike element handle notify))
(define *mod-roles* '(host actor instrument target))
(define *mod-conds* '(param fact has type prop same all any not))
(define *mod-effects* '(log vfx spawn transform emit))

(define (mod:string-member? s xs)
  (let loop ((xs xs))
    (cond ((null? xs) #f)
          ((string=? s (car xs)) #t)
          (else (loop (cdr xs))))))

(define (mod:symbol-member? s xs)
  (let loop ((xs xs))
    (cond ((null? xs) #f)
          ((eq? s (car xs)) #t)
          (else (loop (cdr xs))))))

(define (mod:type? t)
  (and (symbol? t) (hash-table-exists? *types* t)))

(define (mod-arg args key)
  (let ((hit (assq key args)))
    (if (and hit (pair? (cdr hit))) (cadr hit) #f)))

;; ---- recursive whitelist checks --------------------------------------------

(define (mod:cond-errors c depth)
  (cond
    ((or (eq? c #t) (eq? c #f)) '())
    ((not (pair? c)) (list "条件必须是列表"))
    ((> depth 3) (list "条件嵌套太深"))
    ((eq? (car c) 'all)
     (apply append (map (lambda (x) (mod:cond-errors x (+ depth 1))) (cdr c))))
    ((eq? (car c) 'any)
     (apply append (map (lambda (x) (mod:cond-errors x (+ depth 1))) (cdr c))))
    ((eq? (car c) 'not)
     (if (= (length c) 2)
         (mod:cond-errors (cadr c) (+ depth 1))
         (list "not 只能带一个条件")))
    ((eq? (car c) 'same)
     (if (and (= (length c) 3)
              (mod:symbol-member? (cadr c) *mod-roles*)
              (mod:symbol-member? (caddr c) *mod-roles*))
         '() (list "same 只能引用 host/actor/instrument/target")))
    ((eq? (car c) 'param)
     (if (and (= (length c) 3) (symbol? (cadr c))) '() (list "param 需要键与值")))
    ((eq? (car c) 'prop)
     (if (and (= (length c) 4) (mod:symbol-member? (cadr c) *mod-roles*)
              (symbol? (caddr c)))
         '() (list "prop 需要角色、键与值")))
    ((or (eq? (car c) 'has) (eq? (car c) 'type))
     (if (and (= (length c) 3) (mod:symbol-member? (cadr c) *mod-roles*))
         '() (list "has/type 需要角色与 id")))
    ((eq? (car c) 'fact)
     (if (and (= (length c) 3) (symbol? (cadr c))
              (not (string-prefix? "ford." (symbol->string (cadr c)))))
         '() (list "补丁不能读写受保护事实 ford.*")))
    (else (list "未知条件"))))

(define (mod:effect-errors e host)
  (if (not (and (pair? e) (symbol? (car e))))
      (list "效果必须是列表")
      (let ((op (car e)) (args (cdr e)))
        (cond
          ((eq? op 'log)
           (if (string? (mod-arg args 'text))
               '() (list "log 的 text 必须是字面字符串")))
          ((eq? op 'vfx)
           (if (mod:string-member? (mod-arg args 'fx) *mod-fx*)
               '() (list "vfx 用了未授权的 fx")))
          ((eq? op 'spawn)
           (let* ((ty (mod-arg args 'type)) (n (mod-arg args 'count)))
             (cond ((not (mod:type? ty)) (list "spawn 的类型不存在"))
                   ((eq? ty host) (list "spawn 不能复制宿主自身（无限产出）"))
                   ((not (and (number? n) (>= n 1) (<= n 3)))
                    (list "spawn 数量只能是 1-3"))
                   (else '()))))
          ((eq? op 'transform)
           (let ((into (mod-arg args 'into)))
             (cond ((not (mod:type? into)) (list "transform 的目标类型不存在"))
                   ((eq? into host) (list "transform 不能变回宿主自身"))
                   (else '()))))
          ((eq? op 'emit)
           (let ((imp (mod-arg args 'impulse)) (to (mod-arg args 'to)))
             (cond ((not (mod:symbol-member? imp *mod-impulses*))
                    (list "emit 的 impulse 未授权"))
                   ((eq? to 'host) (list "emit 不能打回宿主自身"))
                   ((not (mod:symbol-member? to *mod-roles*))
                    (list "emit 的目标角色无效"))
                   (else '()))))
          (else (list "未知效果 op"))))))

(define (mod:tree-errors t host depth)
  (cond
    ((or (eq? t 'inherit) (eq? t #f)) '())
    ((not (pair? t)) (list "树的叶必须是 inherit 或 (do ...)"))
    ((> depth 3) (list "条件树太深"))
    ((eq? (car t) 'if)
     (if (not (= (length t) 4))
         (list "(if 条件 则 否则) 必须四元")
         (append (mod:cond-errors (cadr t) (+ depth 1))
                 (mod:tree-errors (caddr t) host (+ depth 1))
                 (mod:tree-errors (cadddr t) host (+ depth 1)))))
    ((eq? (car t) 'do)
     (let* ((effects (cdr t))
            (has-spawn (any? (lambda (e) (and (pair? e) (eq? (car e) 'spawn))) effects))
            (has-transform (any? (lambda (e) (and (pair? e) (eq? (car e) 'transform))) effects))
            (has-emit (any? (lambda (e) (and (pair? e) (eq? (car e) 'emit))) effects)))
       (append
         (if (or (< (length effects) 1) (> (length effects) 3))
             (list "do 只能带 1-3 个效果")
             '())
         ;; Economy guard: a thing that makes things must be changed or used
         ;; up in the same rule, otherwise repeated E presses yield forever.
         (if (and has-spawn (not has-transform))
             (list "spawn 必须和 transform 一起写（产物要有代价）")
             '())
         (if (and has-emit (not has-transform))
             (list "emit 必须和 transform 一起写（冲击要有代价）")
             '())
         (apply append (map (lambda (e) (mod:effect-errors e host)) effects)))))
    (else (list "未知树节点"))))

(define (mod:validate p)
  (if (not (and (pair? p) (eq? (car p) 'patch)))
      (list #f '("补丁顶层必须是 (patch ...)"))
      (let* ((fields (cdr p))
             (id (mod-arg fields 'id))
             (on (mod-arg fields 'on))
             (host (mod-arg fields 'host))
             (tree (mod-arg fields 'tree))
             (errs
               (append
                 (if (and (string? id) (string-prefix? "mod/" id)
                          (< (string-length id) 40)) '() (list "id 必须以 mod/ 开头"))
                 (if (mod:string-member? on *mod-events*) '() (list "事件 kind 未授权"))
                 (if (mod:type? host) '() (list "宿主类型不存在"))
                 (if tree (mod:tree-errors tree host 0) (list "补丁缺少 tree")))))
        (if (null? errs)
            (list #t '())
            (list #f errs)))))

;; ---- learned library --------------------------------------------------------

(define (mod:drop-id id rows)
  (cond ((null? rows) '())
        ((equal? (caar rows) id) (mod:drop-id id (cdr rows)))
        (else (cons (car rows) (mod:drop-id id (cdr rows))))))

(define (mod:install p)
  (let ((result (mod:validate p)))
    (if (car result)
        (let* ((fields (cdr p))
               ;; rules.scm expects host to be a selector table, not a bare
               ;; symbol; build the same shape the authored data produces.
               (sel (make-hash-table))
               (host-type (mod-arg fields 'host)))
          (hash-table-set! sel 'type host-type)
          (set! *learned-rules*
                (cons (list (mod-arg fields 'id) (mod-arg fields 'on)
                            sel (mod-arg fields 'tree))
                      (mod:drop-id (mod-arg fields 'id) *learned-rules*)))
          (rebuild-rules!)
          (list #t '() (length *learned-rules*)))
        (list #f (cadr result) (length *learned-rules*)))))

;; Two fixed patches let the whole path be exercised before a model exists.
(define *mod-demo*
  '(patch
     (id "mod/demo-stone")
     (on "impulse/handle")
     (host fixture/demo-stone)
     (tree (do
             (log (text "试炼石泛起水光，像在回应你。"))
             (vfx (fx "splash"))))))

;; Batch A: a learned rule that actually changes the world — the stone crumbles
;; into a stump. Transforming the host also gates the patch: the learned rule no
;; longer matches once the host type changed, so one E press has one effect.
(define *mod-transform*
  '(patch
     (id "mod/stone-crumble")
     (on "impulse/handle")
     (host fixture/demo-stone)
     (tree (do
             (log (text "试炼石裂开了，露出底下的泥土。"))
             (transform (into fixture/stump))))))

;; Batch B: the stone drops ore as it crumbles. spawn is paired with transform
;; so one E press yields at most once; the ore lands beside the stone and the
;; normal magnet pickup puts it in the bag.
(define *mod-spawn*
  '(patch
     (id "mod/stone-ore")
     (on "impulse/handle")
     (host fixture/demo-stone)
     (tree (do
             (log (text "试炼石裂开，掉出两块铁矿石。"))
             (spawn (type item/material/ore) (at host) (count 2))
             (transform (into fixture/stump))))))

;; Batch C: a learned rule strikes the actor (the player) once as the stone
;; crumbles. The emit is paired with transform, so one press deals one hit.
(define *mod-emit*
  '(patch
     (id "mod/stone-strike")
     (on "impulse/handle")
     (host fixture/demo-stone)
     (tree (do
             (log (text "试炼石里钻出一道水刃，擦过了你。"))
             (emit (impulse strike) (to actor))
             (transform (into fixture/stump))))))

;; Stub answer for the real stele: deterministic stand-in for the model so the
;; gameplay path can be verified without depending on a stochastic generation.
(define *mod-stele*
  '(patch
     (id "mod/stele-glow")
     (on "impulse/handle")
     (host fixture/stele)
     (tree (do
             (log (text "石碑上的字迹微微发亮：渡口的风还在讲旧事。"))
             (vfx (fx "sparkle"))))))

;; Stub answer for the fog-woods ancient tree.
(define *mod-ancient*
  '(patch
     (id "mod/ancient-mark")
     (on "impulse/handle")
     (host fixture/ancient-tree)
     (tree (do
             (log (text "古树的刻痕里渗出微光：旧渡口的方向。"))
             (vfx (fx "leaves"))))))

(define *mod-bad*
  '(patch
     (id "mod/bad-op")
     (on "impulse/handle")
     (host fixture/demo-stone)
     (tree (do (destroy)))))

;; ---- bridge -----------------------------------------------------------------

(define (mod:by-name which)
  (cond ((string=? which "bad") *mod-bad*)
        ((string=? which "transform") *mod-transform*)
        ((string=? which "spawn") *mod-spawn*)
        ((string=? which "emit") *mod-emit*)
        (else *mod-demo*)))

(define (game:mod-install which) (mod:install (mod:by-name which)))

(define (game:mod-clear)
  (set! *learned-rules* '())
  (set! *mod-pending* '())
  (rebuild-rules!)
  (length *learned-rules*))

(define (game:mod-rules)
  (map car *learned-rules*))

(define (game:debug-mod-check which)
  (mod:validate (mod:by-name which)))

;; The demo target is spawned by Godot only while a patch is installed; the
;; registry entry is added/removed here so the rule engine sees it like any
;; other scene entity, without replacing the whole registry.
(define (game:mod-register-target id)
  (entity-register! (string->symbol id) 'fixture/demo-stone
                    '("stone" "readable") '())
  (length *entities*))

(define (game:mod-unregister-target id)
  (entity-destroy! (string->symbol id))
  (length *entities*))

;; ---- runtime pipeline: undefined event -> proposal -> install -> replay ------

(define *mod-mode* 'model)      ; model | stub-good | stub-bad (dev/test only)
(define *mod-pending* '())      ; signature -> #t, so one event asks only once
(define *mod-smpl* #f)
(define *mod-ctx* #f)

(define (game:mod-set-mode mode)
  (set! *mod-mode* (string->symbol mode))
  (symbol->string *mod-mode*))

(define (mod:signature kind host)
  (string-append kind "/" (symbol->string host)))

;; Called from rules.scm when a top-level event has no answer. Only E on a
;; fixture is opened to the mod layer; F/strikes stay deterministic.
(define (mod:undefined kind host)
  (let* ((sig (if host (mod:signature kind host) ""))
         (ty (if (and host (entity-get host)) (entity-type host) #f)))
    (if (and (string=? kind "impulse/handle")
             ty
             (or (eq? ty 'fixture/demo-stone) (eq? ty 'fixture/sign)
                 (eq? ty 'fixture/stele)
                 (eq? ty 'fixture/ancient-tree))
             (not (assoc sig *mod-pending*)))
        (list (list "mod-request" (symbol->string ty)
                    (symbol->string host) kind))
        '())))

(set! *undefined-hook* mod:undefined)

;; ---- a tiny s-expression reader (data only, never eval) ---------------------

(define (mod:skip-space s i)
  (let ((n (string-length s)))
    (let loop ((i i))
      (if (and (< i n)
               (or (char=? (string-ref s i) #\space)
                   (char=? (string-ref s i) #\newline)
                   (char=? (string-ref s i) #\tab)))
          (loop (+ i 1))
          i))))

(define (mod:digits ds c)
  (let loop ((i 0))
    (cond ((>= i (string-length ds)) #f)
          ((char=? c (string-ref ds i)) i)
          (else (loop (+ i 1))))))

(define (mod:digit? c) (if (mod:digits "0123456789" c) #t #f))

(define (mod:all-digits? s)
  (let loop ((i 0))
    (cond ((>= i (string-length s)) #t)
          ((mod:digit? (string-ref s i)) (loop (+ i 1)))
          (else #f))))

(define (mod:atoi s)
  (let loop ((i 0) (n 0))
    (if (>= i (string-length s))
        n
        (loop (+ i 1) (+ (* n 10) (mod:digits "0123456789" (string-ref s i)))))))

(define (mod:parse-string s i acc)
  (let ((n (string-length s)))
    (if (>= i n)
        #f
        (let ((c (string-ref s i)))
          (cond ((char=? c #\") (cons acc (+ i 1)))
                ((char=? c #\\)
                 (if (>= (+ i 1) n) #f
                     (mod:parse-string s (+ i 2)
                       (string-append acc (substring s (+ i 1) (+ i 2))))))
                (else (mod:parse-string s (+ i 1)
                        (string-append acc (substring s i (+ i 1))))))))))

(define (mod:parse-atom s i)
  (let ((n (string-length s)))
    (let loop ((j i))
      (if (or (>= j n)
              (char=? (string-ref s j) #\space)
              (char=? (string-ref s j) #\newline)
              (char=? (string-ref s j) #\tab)
              (char=? (string-ref s j) #\()
              (char=? (string-ref s j) #\))
              (char=? (string-ref s j) #\"))
          (if (= j i)
              #f
              (let ((tok (substring s i j)))
                (cons (if (mod:all-digits? tok)
                          (mod:atoi tok)
                          (string->symbol tok))
                      j)))
          (loop (+ j 1))))))

(define (mod:parse-expr s i)
  (let ((i (mod:skip-space s i)))
    (if (>= i (string-length s))
        #f
        (let ((c (string-ref s i)))
          (cond ((char=? c #\() (mod:parse-list s (+ i 1) '()))
                ((char=? c #\") (mod:parse-string s (+ i 1) ""))
                (else (mod:parse-atom s i)))))))

(define (mod:parse-list s i acc)
  (let ((i (mod:skip-space s i)))
    (if (>= i (string-length s))
        #f
        (if (char=? (string-ref s i) #\))
            (cons (reverse acc) (+ i 1))
            (let ((r (mod:parse-expr s i)))
              (if r
                  (mod:parse-list s (cdr r) (cons (car r) acc))
                  #f))))))

(define (mod:parse s)
  (let ((r (mod:parse-expr s 0)))
    (if r (car r) #f)))

;; ---- constrained generation of the same s-expression -----------------------

(define *mod-grammar*
  (string-append
    "root ::= \"(\" sp \"patch\" sp idf sp onf sp hostf sp treef \")\" sp\n"
    "sp ::= [ \\n\\t]+\n"
    "idf ::= \"(\" sp \"id\" sp \"\\\"mod/\" modtail \"\\\"\" sp \")\"\n"
    "modtail ::= [a-z0-9-]+\n"
    "onf ::= \"(\" sp \"on\" sp \"\\\"\" event \"\\\"\" sp \")\"\n"
    "event ::= \"impulse/handle\" | \"act/use\"\n"
    "hostf ::= \"(\" sp \"host\" sp hosttype sp \")\"\n"
    "hosttype ::= \"fixture/demo-stone\" | \"fixture/sign\" | \"fixture/stele\" | \"fixture/ancient-tree\"\n"
    "treef ::= \"(\" sp \"tree\" sp tree sp \")\"\n"
    "tree ::= do | if | \"inherit\"\n"
    "do ::= \"(\" sp \"do\" sp effect+ \")\"\n"
    "effect ::= loge | vfxe | transforme | spawne | emite\n"
    "loge ::= \"(\" sp \"log\" sp \"(\" sp \"text\" sp \"\\\"\" text \"\\\"\" sp \")\" sp \")\"\n"
    "vfxe ::= \"(\" sp \"vfx\" sp \"(\" sp \"fx\" sp \"\\\"\" fxname \"\\\"\" sp \")\" sp \")\"\n"
    "transforme ::= \"(\" sp \"transform\" sp \"(\" sp \"into\" sp transformtype sp \")\" sp \")\"\n"
    "transformtype ::= \"fixture/stump\" | \"fixture/tree\"\n"
    "spawne ::= \"(\" sp \"spawn\" sp \"(\" sp \"type\" sp itemtype sp \")\" sp \"(\" sp \"at\" sp \"host\" sp \")\" sp \"(\" sp \"count\" sp [123] sp \")\" sp \")\"\n"
    "itemtype ::= \"item/material/ore\" | \"item/material/log\" | \"item/material/gel\"\n"
    "emite ::= \"(\" sp \"emit\" sp \"(\" sp \"impulse\" sp \"strike\" sp \")\" sp \"(\" sp \"to\" sp \"actor\" sp \")\" sp \")\"\n"
    "if ::= \"(\" sp \"if\" sp cond sp tree sp tree sp \")\"\n"
    "cond ::= \"(\" sp \"param\" sp [a-z]+ sp \"\\\"\" [a-z]+ \"\\\"\" sp \")\"\n"
    "text ::= [^\\\"]+\n"
    "fxname ::= \"splash\" | \"leaves\" | \"poof\" | \"sparkle\""))

(define *mod-prompt-template*
  (string-append
    "<|im_start|>system\n你是《渡口》的规则作者。只输出一条 Scheme 规则补丁，"
    "不要解释、不要 markdown、不要 JSON。格式严格如下：\n"
    "(patch (id \"mod/名字\") (on \"事件\") (host 类型) (tree (do 效果 ...)))\n"
    "宿主只能是：fixture/demo-stone、fixture/sign、fixture/stele 或 fixture/ancient-tree。事件只能是：impulse/handle 或 act/use。\n"
    "fixture/stele 是村口渡口石碑，字迹模糊，和渡船缆绳被剪的旧事有关。\n"
    "fixture/ancient-tree 是雾林里的古树，树身刻着旧渡口的记号。\n"
    "效果可用：(log (text \"台词\"))、(vfx (fx \"特效\"))、(transform (into fixture/stump))。\n"
    "也可写 (spawn (type item/material/ore) (at host) (count 2))，但 spawn 必须与 transform 同写。\n"
    "也可写 (emit (impulse strike) (to actor)) 打玩家一下，但 emit 也必须与 transform 同写。\n"
    "特效只能是：splash、leaves、poof、sparkle。台词写一句中文，别超过 30 字。\n"
    "transform 会把宿主变成另一种东西，用来表现一次性的世界变化。\n"
    "示例：\n"
    "(patch (id \"mod/stone-glow\") (on \"impulse/handle\") (host fixture/demo-stone) "
    "(tree (do (log (text \"石头微微发亮\")) (vfx (fx \"splash\")))))\n"
    "<|im_end|>\n<|im_start|>user\n{scene}\n为宿主 {type} 的事件 {kind} 写一条补丁<|im_end|>\n"
    "<|im_start|>assistant\n"))

(define (mod:ensure-sampler)
  (if (not *mod-smpl*)
      (begin
        (set! *mod-ctx* (llm-context-new *model* (list (cons 'n-ctx 2048))))
        (set! *mod-smpl*
              (llm-sampler-new *model*
                (list (cons 'temp 0.2) (cons 'top-k 10) (cons 'top-p 0.9)
                      (cons 'grammar *mod-grammar*)))))))

(define (mod:scene-line type)
  (cond ((string=? type "fixture/stele")
         "现在是渡口村，游客在广场东侧的旧石碑前按了 E。石碑字迹模糊，和渡船缆绳被剪的旧事有关。")
        ((string=? type "fixture/ancient-tree")
         "现在玩家在雾林小径的一棵古树下按了 E。树身刻着旧渡口的记号，雾气很重。")
        (else "现在玩家在一块没有作者规则的物件前按了 E。")))

(define (mod:generate type host kind)
  (mod:ensure-sampler)
  (llm-reset *mod-ctx*)
  (llm-sampler-reset *mod-smpl*)
  (let ((prompt (string-fill *mod-prompt-template*
                             (list (cons "{type}" type) (cons "{kind}" kind)
                                   (cons "{scene}" (mod:scene-line type))))))
    (string-trim
      (strip-special
        (llm-generate *mod-ctx* *mod-smpl* prompt
          (lambda (piece) #t)
          (list (cons 'max-tokens 256) (cons 'parse-special #t)))))))

;; Stub modes keep the whole runtime path testable without depending on a
;; stochastic model; 'model' is the real path used in play.
(define (game:mod-propose type host kind)
  (let* ((sig (mod:signature kind (string->symbol host)))
         (raw (cond ((eq? *mod-mode* 'stub-good) "")
                    ((eq? *mod-mode* 'stub-bad) "")
                    (else (mod:generate type host kind))))
         (parsed (cond ((eq? *mod-mode* 'stub-good)
                        (cond ((string=? type "fixture/stele") *mod-stele*)
                              ((string=? type "fixture/ancient-tree") *mod-ancient*)
                              (else *mod-demo*)))
                       ((eq? *mod-mode* 'stub-bad) *mod-bad*)
                       (else (mod:parse raw)))))
    ;; Remember the signature either way: a rejected proposal must not make
    ;; every subsequent E press ask the model again.
    (set! *mod-pending* (alist-put *mod-pending* sig #t))
    (if (not parsed)
        (list #f (list "模型输出无法解析") raw "")
        (let ((result (mod:install parsed)))
          (if (car result)
              (list #t '() raw (mod-arg (cdr parsed) 'id))
              (list #f (cadr result) raw ""))))))

(define (game:mod-replay kind host)
  (let ((id (string->symbol host)))
    (fire kind (make-roles id 'player #f id) '())))

(define (game:mod-status)
  (list (symbol->string *mod-mode*)
        (if *use-llm* *model-desc* "")
        (length *learned-rules*)
        (length *mod-pending*)))

(define (game:mod-raw-propose type host kind)
  (if (eq? *mod-mode* 'model)
      (mod:generate type host kind)
      ""))

;; Dev-only: run N constrained generations and report how many parsed and how
;; many passed the validator. Used to compare the shipped 0.6B with a 1.7B.
(define (game:mod-eval n)
  (let loop ((i 0) (valid 0) (parsed 0) (samples '()))
    (if (>= i n)
        (list valid parsed (reverse samples))
        (let* ((raw (mod:generate "fixture/demo-stone" "demo-stone" "impulse/handle"))
               (p (mod:parse raw))
               (ok (if p (car (mod:validate p)) #f))
               (short (substring raw 0 (min 600 (string-length raw)))))
          (loop (+ i 1)
                (+ valid (if ok 1 0))
                (+ parsed (if p 1 0))
                (cons short samples))))))

;; ---- save / load: revalidate every stored rule ------------------------------

(define (mod:selector-from-plain plain)
  (let ((h (make-hash-table)))
    (for-each (lambda (p) (hash-table-set! h (car p) (cadr p))) plain)
    h))

(define (mod:restore-rows rows)
  (set! *learned-rules* '())
  (set! *mod-pending* '())
  (let loop ((rs rows) (kept 0) (dropped 0))
    (if (null? rs)
        (begin (rebuild-rules!) (list kept dropped))
        (let* ((row (car rs))
               (id (car row))
               (on (cadr row))
               (sel (caddr row))
               (tree (cadddr row))
               (raw-host (let ((hit (assq 'type sel))) (if hit (cadr hit) #f)))
               (host (if (string? raw-host) (string->symbol raw-host) raw-host))
               (patch (list 'patch (list 'id id) (list 'on on)
                            (list 'host host) (list 'tree tree))))
          (if (and host (car (mod:validate patch)))
              (begin
                (set! *learned-rules*
                      (cons (list id on (mod:selector-from-plain sel) tree)
                            *learned-rules*))
                (loop (cdr rs) (+ kept 1) dropped))
              (loop (cdr rs) kept (+ dropped 1)))))))

(define (mod:patch-to-row p)
  (let* ((f (cdr p))
         (id (mod-arg f 'id))
         (on (mod-arg f 'on))
         (host (mod-arg f 'host))
         (tree (mod-arg f 'tree)))
    (list id on (list (list 'type host)) tree)))

;; The save slot stores only data; game:load calls the setter above, which
;; revalidates each row and silently drops anything no longer legal.
(register-save-slot! 'mod-rules
  (lambda ()
    (map (lambda (r)
           (list (car r) (cadr r)
                 (map (lambda (kv) (list (car kv) (cdr kv)))
                      (hash-table->alist (caddr r)))
                 (cadddr r)))
         *learned-rules*))
  (lambda (rows) (mod:restore-rows rows))
  '())

(define (game:mod-restore-test)
  (mod:restore-rows (list (mod:patch-to-row *mod-demo*)
                          (mod:patch-to-row *mod-bad*))))
