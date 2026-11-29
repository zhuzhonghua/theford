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
           (if (mod:type? (mod-arg args 'into))
               '() (list "transform 的目标类型不存在")))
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
     (let ((effects (cdr t)))
       (if (or (< (length effects) 1) (> (length effects) 3))
           (list "do 只能带 1-3 个效果")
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

(define *mod-bad*
  '(patch
     (id "mod/bad-op")
     (on "impulse/handle")
     (host fixture/demo-stone)
     (tree (do (destroy)))))

;; ---- bridge -----------------------------------------------------------------

(define (mod:by-name which)
  (if (string=? which "bad") *mod-bad* *mod-demo*))

(define (game:mod-install which) (mod:install (mod:by-name which)))

(define (game:mod-clear)
  (set! *learned-rules* '())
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
