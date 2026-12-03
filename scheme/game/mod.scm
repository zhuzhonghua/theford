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
(require "game.data.mod")
(require "game.rules")
(require "game.llm")   ; separate sampler/context for patch generation

;; Vocabulary lives in data/mod.scm. The sampler grammar and the prompt are
;; regenerated from it at every rebuild, so adding a host/event/fx is a data
;; edit only (no source change here).
(define *mod-events* (mod-data 'events '()))
(define *mod-fx* (mod-data 'fx '()))
(define *mod-impulses* (mod-data 'impulses '()))
(define *mod-roles* '(host actor instrument target))
(define *mod-conds* '(param fact has type prop same all any not))
(define *mod-effects* (mod-data 'effects '()))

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
                   ;; Reading must not rewrite the thing being read: a stele
                   ;; that turns into a tree (and blocks the road) is not a
                   ;; rule the player can read. The lore-only patch stays.
                   ((type-has-tag? host "readable")
                    (list "readable 物件不能 transform，阅读不该改变物件"))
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

;; ---- open-leaf check --------------------------------------------------------
;;
;; openworld places a learned patch at a type's open leaf in its rule tree: it
;; may never redefine a behaviour the authored rules already answer exactly.
;; Our rule engine has no literal tree, so the equivalent guard checks the
;; authored *rule-data*: a patch whose (kind, host-type) pair is already
;; answered by an authored rule with the SAME kind and SAME host type is
;; rejected. Broader authored rules (a parent type, or a shallower `act` kind)
;; do not claim this leaf — learning there is still allowed.

(define (mod:leaf-claimed? kind host)
  (let loop ((rows (hash-table->alist *rule-data*)))
    (cond ((null? rows) #f)
          (else
            (let* ((row (cdar rows))
                   (on (table-ref row 'on ""))
                   (sel (table-ref row 'host (table)))
                   (ty (table-ref sel 'type #f)))
              (if (and (string=? on kind) (eq? ty host))
                  #t
                  (loop (cdr rows))))))))

(define (mod:leaf-errors p)
  (let* ((fields (cdr p))
         (on (mod-arg fields 'on))
         (host (mod-arg fields 'host)))
    (if (mod:leaf-claimed? on host)
        (list "该事件与宿主类型已有作者规则（开放叶已被占据）")
        '())))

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
                 (if tree (mod:tree-errors tree host 0) (list "补丁缺少 tree"))
                  (mod:leaf-errors p))))
        (if (null? errs)
            (list #t '())
            (list #f errs)))))

;; ---- sandbox replay ---------------------------------------------------------
;;
;; openworld validates a patch by replaying its triggering event in an isolated
;; engine, including 12 back-to-back replays to catch endless yields. Our rules
;; engine mutates a handful of globals; the sandbox backs them up, installs the
;; candidate patch alone, replays the event N times with no time passing, counts
;; productive effects (spawn / hit) and restores everything. A rule that keeps
;; producing on later replays is rejected — one E press may not mine forever.

(define (mod:productive? e)
  (and (pair? e)
       (or (equal? (car e) "spawn") (equal? (car e) "hit"))))

(define (mod:count-productive effects)
  (let loop ((es effects) (n 0))
    (cond ((null? es) n)
          ((mod:productive? (car es)) (loop (cdr es) (+ n 1)))
          (else (loop (cdr es) n)))))

(define (mod:sandbox p)
  (let* ((fields (cdr p))
         (id (mod-arg fields 'id))
         (on (mod-arg fields 'on))
         (host (mod-arg fields 'host))
         (kind (if (string? on) on ""))
         (fake-host 'mod:sandbox-host)
         (bak-entities *entities*)
         (bak-rules *rules*)
         (bak-learned *learned-rules*)
         (bak-hook *undefined-hook*)
         (bak-fire *fire-effects*)
         (bak-pending *pending-effects*)
         (bak-depth *depth*)
         (sel (make-hash-table)))
    (hash-table-set! sel 'type host)
    ;; Isolated world: only the host and the actor exist, and only the
    ;; candidate rule can answer. No mod hook (no nested proposal storms).
    (set! *entities* '())
    ;; Build the fake entity directly, bypassing entity-register!'s type-hp
    ;; lookup: a dev-only host type may not be in data/types.scm, and the
    ;; sandbox only cares about effects, not durability.
    (set! *entities* (alist-put *entities* fake-host (list host 10 '() '())))
    (set! *entities* (alist-put *entities* 'player
                                (list 'actor/person/player 10 '() '())))
    (set! *learned-rules* (list (list id kind sel (mod-arg fields 'tree))))
    (set! *undefined-hook* #f)
    (set! *fire-effects* '())
    (set! *pending-effects* '())
    (set! *depth* 0)
    (rebuild-rules!)
    (let replay ((i 0) (counts '()) (endless #f) (first-effects '()))
      (if (or endless (>= i 8))
          (begin
            (set! *entities* bak-entities)
            (set! *rules* bak-rules)
            (set! *learned-rules* bak-learned)
            (set! *undefined-hook* bak-hook)
            (set! *fire-effects* bak-fire)
            (set! *pending-effects* bak-pending)
            (set! *depth* bak-depth)
            (rebuild-rules!)
            (if endless
                (list #f (list "沙箱重放：事件可无限产出，补丁被拒") counts first-effects)
                (list #t '() counts first-effects)))
          (let* ((fx (fire kind (make-roles fake-host 'player #f fake-host) '()))
                 (n (mod:count-productive fx)))
            ;; Replays 2..8 must not keep producing: a cost was paid on the
            ;; first press (normally a transform), so later presses are silent.
            (replay (+ i 1) (cons n counts)
                    (and (>= i 1) (> n 0))
                    (if (= i 0) fx first-effects)))))))

;; ---- patch self-tests -------------------------------------------------------
;;
;; A patch may carry one optional test row:
;;   (test (expect "log" 1) (expect "vfx" 1))
;; The validator replays the patch in the sandbox and checks that each named
;; effect appears the expected number of times. Tests are OPTIONAL — the model
;; is not required to emit them (that would lengthen its constrained output and
;; hurt success rate); authored/dev patches can carry them to prove behaviour.

(define (mod:effect-count effects kind)
  (let loop ((es effects) (n 0))
    (cond ((null? es) n)
          ((and (pair? (car es)) (equal? (car (car es)) kind))
           (loop (cdr es) (+ n 1)))
          (else (loop (cdr es) n)))))

(define (mod:test-errors p sandbox-result)
  (let* ((hit (assq 'test (cdr p)))
         (test (if hit hit #f)))
    (if (not test)
        '()
        (let ((effects (if (and (list? sandbox-result)
                                (>= (length sandbox-result) 4))
                           (cadddr sandbox-result)
                           '())))
          (let loop ((es (cdr test)) (errs '()))
            (cond ((null? es) errs)
                  ((not (and (pair? (car es))
                             (eq? (car (car es)) 'expect)
                             (= (length (car es)) 3)))
                   (loop (cdr es)
                         (cons "test 只支持 (expect 效果名 数量)" errs)))
                  (else
                   (let* ((spec (car es))
                          (kind (cadr spec))
                          (want (caddr spec))
                          (have (if (string? kind)
                                    (mod:effect-count effects kind)
                                    0)))
                     (loop (cdr es)
                           (if (and (string? kind) (number? want) (= have want))
                               errs
                               (cons (string-append "test 期望 " kind " x"
                                                    (number->string want)
                                                    "，实际 x"
                                                    (number->string have))
                                     errs)))))))))))

;; ---- learned library --------------------------------------------------------

(define (mod:drop-id id rows)
  (cond ((null? rows) '())
        ((equal? (caar rows) id) (mod:drop-id id (cdr rows)))
        (else (cons (car rows) (mod:drop-id id (cdr rows))))))

(define (mod:install p)
  (let ((result (mod:validate p)))
    (if (not (car result))
        (list #f (cadr result) (length *learned-rules*))
        (let ((sandbox (mod:sandbox p)))
          (if (not (car sandbox))
              (list #f (cadr sandbox) (length *learned-rules*))
              (let ((test-errs (mod:test-errors p sandbox)))
                (if (not (null? test-errs))
                    (list #f test-errs (length *learned-rules*))
                    (let* ((fields (cdr p))
                           ;; rules.scm expects a selector table, not a bare
                           ;; symbol; build the authored data shape.
                           (sel (make-hash-table))
                           (host-type (mod-arg fields 'host)))
                      (hash-table-set! sel 'type host-type)
                      (set! *learned-rules*
                            (cons (list (mod-arg fields 'id) (mod-arg fields 'on)
                                        sel (mod-arg fields 'tree))
                                  (mod:drop-id (mod-arg fields 'id) *learned-rules*)))
                      (rebuild-rules!)
                      (list #t '() (length *learned-rules*))))))))))

;; ---- bridge -----------------------------------------------------------------

;; Optional debug module can install a thunk here to supply deterministic
;; stub patches instead of calling the model. Production leaves it #f, so the
;; shipped game only ever gets patches from the LLM.
(define *mod-propose-hook* #f)

(define (game:mod-install patch-data)
  (mod:install patch-data))

(define (game:mod-clear)
  (set! *learned-rules* '())
  (set! *mod-pending* '())
  (rebuild-rules!)
  (length *learned-rules*))

(define (game:mod-rules)
  (map car *learned-rules*))


;; ---- runtime pipeline: undefined event -> proposal -> install -> replay ------

(define *mod-pending* '())      ; signature -> #t, so one event asks only once
(define *mod-smpl* #f)
(define *mod-smpl-readable* #f)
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
             (mod-host? ty)
             (not (type-has-tag? ty "readable"))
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

;; ---- generated grammar / prompt --------------------------------------------

;; A quoted | alternation from a list of strings, e.g. "a" | "b".
(define (mg-quoted-alternation xs)
  (let loop ((xs xs) (acc ""))
    (cond ((null? xs) acc)
          ((string=? acc "")
           (loop (cdr xs) (string-append "\"" (car xs) "\"")))
          (else (loop (cdr xs)
                      (string-append acc " | \"" (car xs) "\""))))))

(define (mg-mod-grammar readable?)
  (string-append
    "root ::= \"(\" sp \"patch\" sp idf sp onf sp hostf sp treef \")\" sp\n"
    "sp ::= [ \\n\\t]+\n"
    "idf ::= \"(\" sp \"id\" sp \"\\\"mod/\" modtail \"\\\"\" sp \")\"\n"
    "modtail ::= [a-z0-9-]+\n"
    "onf ::= \"(\" sp \"on\" sp \"\\\"\" event \"\\\"\" sp \")\"\n"
    "event ::= " (mg-quoted-alternation *mod-events*) "\n"
    "hostf ::= \"(\" sp \"host\" sp hosttype sp \")\"\n"
    "hosttype ::= " (mg-quoted-alternation (mod-host-types)) "\n"
    "treef ::= \"(\" sp \"tree\" sp tree sp \")\"\n"
    "tree ::= do | if | \"inherit\"\n"
    "do ::= \"(\" sp \"do\" sp effect+ \")\"\n"
    "effect ::= " (if readable? "loge | vfxe" "loge | vfxe | transforme | spawne | emite") "\n"
    "loge ::= \"(\" sp \"log\" sp \"(\" sp \"text\" sp \"\\\"\" text \"\\\"\" sp \")\" sp \")\"\n"
    "vfxe ::= \"(\" sp \"vfx\" sp \"(\" sp \"fx\" sp \"\\\"\" fxname \"\\\"\" sp \")\" sp \")\"\n"
    "transforme ::= \"(\" sp \"transform\" sp \"(\" sp \"into\" sp transformtype sp \")\" sp \")\"\n"
    "transformtype ::= " (mg-quoted-alternation (mod-data 'transform-types '())) "\n"
    "spawne ::= \"(\" sp \"spawn\" sp \"(\" sp \"type\" sp itemtype sp \")\" sp \"(\" sp \"at\" sp \"host\" sp \")\" sp \"(\" sp \"count\" sp [123] sp \")\" sp \")\"\n"
    "itemtype ::= " (mg-quoted-alternation (mod-data 'spawn-types '())) "\n"
    "emite ::= \"(\" sp \"emit\" sp \"(\" sp \"impulse\" sp \"strike\" sp \")\" sp \"(\" sp \"to\" sp emitrole sp \")\" sp \")\" | elemente\n"
    "elemente ::= \"(\" sp \"emit\" sp \"(\" sp \"impulse\" sp \"element\" sp \")\" sp \"(\" sp \"to\" sp emitrole sp \")\" sp \"(\" sp \"params\" sp \"(\" sp \"element\" sp element sp \")\" sp \")\" sp \")\"\n"
    "element ::= " (mg-quoted-alternation (map symbol->string (mod-data 'elements '()))) "\n"
    "emitrole ::= \"actor\" | \"target\"\n"
    "if ::= \"(\" sp \"if\" sp cond sp tree sp tree sp \")\"\n"
    "cond ::= cond-param | cond-not | cond-fact\n"
    "cond-param ::= \"(\" sp \"param\" sp [a-z]+ sp \"\\\"\" [a-z]+ \"\\\"\" sp \")\"\n"
    "cond-not ::= \"(\" sp \"not\" sp cond-param sp \")\"\n"
    "cond-fact ::= \"(\" sp \"fact\" sp factkey sp \"\\\"\" [01] \"\\\"\" sp \")\"\n"
    "factkey ::= " (mg-quoted-alternation (map symbol->string (mod-data 'fact-keys '()))) "\n"
    "text ::= [^\\\\\"]+\n"
    "fxname ::= " (mg-quoted-alternation *mod-fx*)))

(define *mod-grammar* (mg-mod-grammar #f))
(define *mod-grammar-readable* (mg-mod-grammar #t))

;; Render a patch (plain s-expression data) back to one-line source text for
;; the prompt example. Quoted strings stay quoted; symbols/numbers print plain.
(define (mg-expr->text x)
  (cond ((string? x) (string-append "\"" x "\""))
        ((pair? x)
         (string-append "(" (mg-join-with-space
                              (map mg-expr->text
                                   (let loop ((xs x) (acc '()))
                                     (if (pair? xs)
                                         (loop (cdr xs) (cons (car xs) acc))
                                         (reverse acc))))) ")"))
        ((symbol? x) (symbol->string x))
        ((number? x) (number->string x))
        (else "")))

(define (mg-join-with-space xs)
  (let loop ((xs xs) (acc ""))
    (cond ((null? xs) acc)
          ((string=? acc "") (loop (cdr xs) (car xs)))
          (else (loop (cdr xs) (string-append acc " " (car xs)))))))

(define (mg-join-lines xs)
  (let loop ((xs xs) (acc ""))
    (cond ((null? xs) acc)
          ((string=? acc "") (loop (cdr xs) (car xs)))
          (else (loop (cdr xs) (string-append acc "\n" (car xs)))))))

(define (mg-mod-prompt readable?)
  (string-append
    "<|im_start|>system\n你是《渡口》的规则作者。只输出一条 Scheme 规则补丁，"
    "不要解释、不要 markdown、不要 JSON。格式严格如下：\n"
    "(patch (id \"mod/名字\") (on \"事件\") (host 类型) (tree (do 效果 ...)))\n"
    "宿主只能是：" (string-join (mod-host-types) "、") "。事件只能是："
    (string-join *mod-events* " 或 ") "。\n"
    (mg-join-lines
      (map (lambda (h) (string-append h "（" (mod-host-name h) "）："
                                       (mod-host-scene h)))
           (mod-host-types)))
    (if readable?
        (string-append
          "\n这个宿主是阅读型（readable）：E 只是阅读。效果只能用 (log (text \"台词\")) 和 (vfx (fx \"特效\"))，"
          "不要写 transform / spawn / emit。台词是玩家此刻读到的一句话，用叙事口吻；"
          "只写读到的内容本身，不要加系统口吻的确认、归档尾注，也不要照抄上面的情境原句。\n")
        (string-append
          "\n效果可用：(log (text \"台词\"))、(vfx (fx \"特效\"))、(transform (into fixture/stump))。\n"
          "也可写 (spawn (type item/material/ore) (at host) (count 2))，但 spawn 必须与 transform 同写。\n"
          "也可写 (emit (impulse strike) (to actor)) 打玩家一下，或 (to target) 打目标，但 emit 也必须与 transform 同写。\n"
          "冲击也可写 (emit (impulse element) (to actor) (params (element fire)))，元素有："
          (string-join (map symbol->string (mod-data 'elements '())) "、") "。\n"
          "transform 目标：" (string-join (mod-data 'transform-types '()) "、") "。\n"))
    "可用树形：(do 效果 ...) 或 (if 条件 (do ...) (do ...))；条件写 (param 键 \"值\")、(not (param 键 \"值\")) 或 "
    "(fact 剧情事实 \"1\")（事实键：" (string-join (map symbol->string (mod-data 'fact-keys '())) "、") "）。\n"
    "特效只能是：" (string-join *mod-fx* "、") "。台词写一句中文，别超过 30 字。\n"
    (if readable? "" "transform 会把宿主变成另一种东西，用来表现一次性的世界变化。\n")
    "示例：\n"
    (mg-expr->text (mod-data 'example '(patch)))
    "\n{retry}"
    "<|im_end|>\n<|im_start|>user\n{scene}\n为宿主 {type} 的事件 {kind} 写一条补丁<|im_end|>\n"
    "<|im_start|>assistant\n"))

(define *mod-prompt-template* (mg-mod-prompt #f))
(define *mod-prompt-template-readable* (mg-mod-prompt #t))

(define (mod:ensure-sampler)
  ;; Rebuild the grammar and prompt from data each time: a GM `reload` can
  ;; change data/mod.scm, and the sampler must pick up new hosts/fx/events.
  (set! *mod-grammar* (mg-mod-grammar #f))
  (set! *mod-grammar-readable* (mg-mod-grammar #t))
  (set! *mod-prompt-template* (mg-mod-prompt #f))
  (set! *mod-prompt-template-readable* (mg-mod-prompt #t))
  (when (not *mod-ctx*)
    (set! *mod-ctx* (llm-context-new *model* (list (cons 'n-ctx 2048)))))
  (when (not *mod-smpl*)
    (set! *mod-smpl*
          (llm-sampler-new *model*
            (list (cons 'temp 0.2) (cons 'top-k 10) (cons 'top-p 0.9)
                  (cons 'grammar *mod-grammar*)))))
  (when (not *mod-smpl-readable*)
    (set! *mod-smpl-readable*
          (llm-sampler-new *model*
            (list (cons 'temp 0.2) (cons 'top-k 10) (cons 'top-p 0.9)
                  (cons 'grammar *mod-grammar-readable*))))))

(define (mod:scene-line type)
  (mod-host-scene type))

;; The prompt carries the real scene: Godot supplies a compact snapshot
;; (map/clock/weather/nearby entities), Scheme adds the rules that already
;; cover this event so the model never writes a duplicate of authored content.
(define (mod:situation-line host kind scenario)
  (let* ((existing (map car (candidates kind (string->symbol host))))
         (parts (append (if (and scenario (pair? scenario)) scenario '())
                        (list (string-append "known-rules="
                                             (if (null? existing)
                                                 "none"
                                                 (string-join existing "、")))))))
    (string-append "现场：" (string-join parts "，") "。")))

(define (mod:build-prompt type host kind scenario)
  (mod:ensure-sampler)
  (let ((tpl (if (mod:readable-host? type)
                 *mod-prompt-template-readable*
                 *mod-prompt-template*)))
    (string-fill tpl
      (list (cons "{type}" type)
            (cons "{kind}" kind)
            (cons "{scene}"
                  (string-append (mod:scene-line type) " "
                                 (mod:situation-line host kind scenario)))))))

(define (mod:readable-host? type)
  (and type (type-has-tag? (string->symbol type) "readable")))

;; A 1.7B model sometimes ends a lore line with a bookkeeping tail ("，已记录")
;; because the prompt talks about learning a rule. The line is player-facing
;; prose, not a system receipt, so drop the common tails before parsing.
(define (mod:tidy-output s)
  (let* ((a (string-replace-all s "，已记录" ""))
         (b (string-replace-all a "。已记录。" ""))
         (c (string-replace-all b "（已记录）" ""))
         (d (string-replace-all c "(已记录)" ""))
         (e (string-replace-all d "，已发现" ""))
         (f (string-replace-all e "，已归档" "")))
    f))

(define (mod:generate type host kind scenario retry-text)
  (mod:ensure-sampler)
  (let* ((readable (mod:readable-host? type))
         (smpl (if readable *mod-smpl-readable* *mod-smpl*))
         (tpl (if readable *mod-prompt-template-readable* *mod-prompt-template*))
         (prompt (string-fill tpl
                   (list (cons "{type}" type) (cons "{kind}" kind)
                         (cons "{scene}"
                               (string-append (mod:scene-line type) " "
                                              (mod:situation-line host kind scenario)))
                         (cons "{retry}" retry-text)))))
    (llm-reset *mod-ctx*)
    (llm-sampler-reset smpl)
    (mod:tidy-output
      (string-trim
        (strip-special
          (llm-generate *mod-ctx* smpl prompt
            (lambda (piece) #t)
            (list (cons 'max-tokens 256) (cons 'parse-special #t))))))))


;; One propose attempt: generate (or ask the test hook), parse, validate+sandbox.
;; Returns (ok errors raw patch-id). Errors feed the next attempt's prompt.
(define (mod:attempt type host kind scenario retry-text)
  (let* ((stub (if *mod-propose-hook* (*mod-propose-hook* type host kind retry-text) #f))
         (raw (if stub "" (mod:generate type host kind scenario retry-text)))
         (parsed (if stub stub (mod:parse raw))))
    (if (not parsed)
        (list #f '("模型输出无法解析") raw "")
        (let ((result (mod:install parsed)))
          (if (car result)
              (list #t '() raw (mod-arg (cdr parsed) 'id))
              (list #f (cadr result) raw ""))))))

;; Validation/sandbox errors are handed back to the model with its last output,
;; up to *mod-max-attempts* total tries. The debug hook sees the same retry text,
;; so the whole loop is testable without a model.
(define *mod-max-attempts* 3)
(define *mod-last-attempts* 0)

(define (mod:retry-text raw errors)
  (if (string=? raw "")
      (string-append "\n上次提案未通过校验：" (string-join errors "；") "。请重写。\n")
      (string-append "\n上次输出：" raw "\n未通过校验：" (string-join errors "；")
                     "。只输出修正后的补丁。\n")))

(define (game:mod-propose type host kind scenario)
  ;; Reading a stele is not a puzzle: one model try, then keep the authored
  ;; line. Three retries just make the player wait for a lore line.
  (let ((max-tries (if (mod:readable-host? type) 1 *mod-max-attempts*)))
   (let ((sig (mod:signature kind (string->symbol host))))
    (let loop ((i 1) (retry "") (last #f))
      (let ((result (mod:attempt type host kind scenario retry)))
        (if (or (car result) (>= i max-tries))
            ;; Remember the signature either way: a rejected proposal must not
            ;; make every subsequent E press ask the model again.
            (begin
              (set! *mod-pending* (alist-put *mod-pending* sig #t))
              (set! *mod-last-attempts* i)
              (list (car result) (cadr result) (caddr result)
                    (cadddr result) i))
            (loop (+ i 1)
                  (mod:retry-text (caddr result) (cadr result))
                  result)))))))

(define (game:mod-replay kind host)
  (let ((id (string->symbol host)))
    (fire kind (make-roles id 'player #f id) '())))

(define (game:mod-status)
  (list "model"
        (if *use-llm* *model-desc* "")
        (length *learned-rules*)
        (length *mod-pending*)))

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
          (if (and host
                   (not (type-has-tag? host "readable"))
                   (car (mod:validate patch))
                   (car (mod:sandbox patch)))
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


