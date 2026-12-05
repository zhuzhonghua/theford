;; commission.scm — the village notice board: repeatable work that rotates by day.
;;
;; The board posts a few commissions each game day. The rotation is derived from
;; the day number and the pool order in data/commissions.scm, so the same day
;; always shows the same work without storing anything; only what the player
;; accepted or claimed is state:
;;
;;   *commission-state*  alist id -> (status day)
;;     status = accepted   the player took the job (stays until claimed)
;;     status = claimed    paid out on `day` (it can be offered again tomorrow)
;;
;; A commission is a bag-item delivery: accept it, collect `need` of its item,
;; then claim from the board. Claiming removes the items and grants xp/items
;; through the same inventory and growth modules every other reward uses.
;;
;; Bridge surface:
;;   game:commissions        (day ((id title desc item have need xp reward status icon) ...))
;;   game:commission-accept  id -> (ok? reason)
;;   game:commission-claim   id -> (ok? reason)
;;   game:commission-drop    id -> (ok? reason)
;; Status strings: offer | accepted | ready | claimed.

(require "game.util")
(require "game.data.commissions")
(require "game.data.types")
(require "game.inventory")
(require "game.progress")
(require "game.time")

;; ---- state ------------------------------------------------------------------

(define *commission-state* '())   ; alist id -> (status day)

(define (commission-day)
  (car (clock-at *tick*)))

(define (commission-def id)
  (let loop ((xs *commission-pool*))
    (cond ((null? xs) #f)
          ((eq? (table-ref (car xs) 'id) id) (car xs))
          (else (loop (cdr xs))))))

(define (commission-entry id)
  (alist-get *commission-state* id))

(define (commission-status id day)
  (let ((e (commission-entry id)))
    (cond ((not e) #f)
          ((eq? (car e) 'accepted) 'accepted)
          ((= (cadr e) day) 'claimed)
          (else #f))))

(define (commission-set! id status day)
  (set! *commission-state* (alist-put *commission-state* id (list status day))))

;; ---- daily rotation ---------------------------------------------------------

;; k-th offer index for a day. 104729 is prime, so for any pool shorter than it
;; consecutive k values land on distinct indices; the day shifts the whole run.
(define (commission-index day k n)
  (modulo (+ (* day 7919) (* k 104729) 31337) n))

(define (commission-rotation day)
  (let ((n (length *commission-pool*)))
    (if (< n *commission-offer-count*)
        (map (lambda (row) (table-ref row 'id)) *commission-pool*)
        (let loop ((k 0) (out '()))
          (if (>= k *commission-offer-count*)
              (reverse out)
              (let* ((id (table-ref (list-ref *commission-pool*
                                              (commission-index day k n))
                                    'id)))
                (if (member id out)
                    (loop (+ k 1) out)
                    (loop (+ k 1) (cons id out)))))))))

(define (commission-accepted-ids)
  (let loop ((st *commission-state*) (out '()))
    (cond ((null? st) (reverse out))
          ((eq? (car (cdar st)) 'accepted)
           (loop (cdr st) (cons (caar st) out)))
          (else (loop (cdr st) out)))))

;; Today's rotation first, then any accepted job the rotation no longer lists:
;; taking a job must not make it vanish from the board the next morning.
(define (commission-offers day)
  (let loop ((extra (commission-accepted-ids)) (out (commission-rotation day)))
    (cond ((null? extra) out)
          ((member (car extra) out) (loop (cdr extra) out))
          (else (loop (cdr extra) (append out (list (car extra))))))))

;; ---- rows -------------------------------------------------------------------

(define (commission-items def)
  (let ((items (table-ref def 'items #f)))
    (cond ((not items) '())
          ((pair? items) items)   ; a list of (type count) tables
          (else (list items)))))  ; one table

(define (commission-reward-text def)
  (let ((xp (table-ref def 'xp 0))
        (items (commission-items def)))
    (string-join
      (cons (string-append "经验 " (number->string xp))
            (map (lambda (e)
                   (let ((type (string->symbol (table-ref e 'type))))
                     (string-append (type-name type)
                                    " x" (number->string (table-ref e 'count 1)))))
                 items))
      " · ")))

(define (commission-row id day)
  (let ((def (commission-def id)))
    (if (not def)
        '()
        (let* ((type (table-ref def 'type #f))
               (need (table-ref def 'need 0))
               (have (if type (bag-count (string->symbol type)) 0))
               (status (or (commission-status id day) 'offer))
               (shown (if (and (eq? status 'accepted) (>= have need))
                          'ready
                          status)))
          (list (symbol->string id)
                (table-ref def 'title "")
                (table-ref def 'desc "")
                (if type (type-name (string->symbol type)) "")
                have
                need
                (table-ref def 'xp 0)
                (commission-reward-text def)
                (symbol->string shown)
                ;; Icon key of the tracked item, so the board can draw the
                ;; same catalog icon the bag uses. Last field on purpose: the
                ;; status stays at index 8 for existing readers.
                (if type (type-field (string->symbol type) 'sprite "") ""))))))

(define (game:commissions)
  (let ((day (commission-day)))
    (list day (map (lambda (id) (commission-row id day))
                   (commission-offers day)))))

;; ---- intents ----------------------------------------------------------------

(define (commission-offered? id day)
  (if (member id (commission-offers day)) #t #f))

(define (game:commission-accept id-string)
  (let* ((id (string->symbol id-string))
         (day (commission-day))
         (status (commission-status id day)))
    (cond ((not (commission-def id)) (list #f "unknown"))
          ((eq? status 'accepted) (list #f "accepted"))
          ((eq? status 'claimed) (list #f "claimed"))
          ((not (commission-offered? id day)) (list #f "not-offered"))
          (else
           (commission-set! id 'accepted day)
           (list #t "ok")))))

;; Give an accepted job back. Resources are finite, so a job taken by mistake
;; (or one the player cannot finish) must not sit on the board forever.
(define (game:commission-drop id-string)
  (let* ((id (string->symbol id-string))
         (day (commission-day))
         (status (commission-status id day)))
    (cond ((not (commission-def id)) (list #f "unknown"))
          ((eq? status 'accepted)
           (set! *commission-state*
                 (alist-delete id *commission-state* eq?))
           (list #t "ok"))
          ((eq? status 'claimed) (list #f "claimed"))
          (else (list #f "not-accepted")))))

;; Can the reward items fit after the delivered stack is taken out? Check each
;; reward against the slots left, the same slot math the bag itself uses.
(define (commission-reward-fits? def)
  (let loop ((xs (commission-items def)) (used (bag-slots-used)))
    (cond ((null? xs) #t)
          (else
           (let* ((e (car xs))
                  (type (string->symbol (table-ref e 'type)))
                  (n (table-ref e 'count 1))
                  (have (bag-count type)))
             (if (rows-fit? used have bag-slots type n)
                 (loop (cdr xs)
                       (+ (- used (row-slots type have))
                          (row-slots type (+ have n))))
                 #f))))))

(define (game:commission-claim id-string)
  (let* ((id (string->symbol id-string))
         (day (commission-day))
         (def (commission-def id))
         (status (commission-status id day)))
    (cond ((not def) (list #f "unknown"))
          ((eq? status 'claimed) (list #f "claimed"))
          ((not (eq? status 'accepted)) (list #f "not-accepted"))
          (else
           (let* ((type (string->symbol (table-ref def 'type)))
                  (need (table-ref def 'need 0))
                  (have (bag-count type)))
             (cond ((< have need) (list #f "short"))
                   ((not (commission-reward-fits? def)) (list #f "full"))
                   (else
                    (bag-remove! type need)
                    (progress:add-xp! (table-ref def 'xp 0))
                    (for-each
                      (lambda (e)
                        (bag-add! (string->symbol (table-ref e 'type))
                                  (table-ref e 'count 1)))
                      (commission-items def))
                    (commission-set! id 'claimed day)
                    (list #t "ok"))))))))

;; ---- reset ------------------------------------------------------------------

(define (reset-commissions!)
  (set! *commission-state* '()))

;; ---- save slot --------------------------------------------------------------
(register-save-slot! 'commissions (lambda () *commission-state*)
  (lambda (v) (set! *commission-state* v)) '())
