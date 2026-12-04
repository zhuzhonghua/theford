;; map-text.scm — short place names for generated maps, proposed by the local
;; model and remembered by the village.
;;
;; Layout (seed/size/walls) stays deterministic; only the *label* is generated.
;; A map opts in with `(pcg-title = #t)` in data/maps.scm. Author names are
;; untouched: the HUD and map panel keep showing `name`, while a readable
;; fixture on a generated map uses its rememberable title as the panel headline
;; and as the narrator's `物件` name. Quest targets, facts and portals never
;; read this value, so an odd name is a flavour issue, never a progression bug.
;;
;; The cache follows the same tier rule as learned lines: an answer made at a
;; higher quality serves lower settings, never the other way around. Stubbed
;; entries are stored at the highest tier so acceptance is deterministic. The
;; cache survives a save/load round trip and is cleared by a hot reload.

(require "game.util")
(require "game.data.maps")
(require "game.data.map-text")
(require "game.llm")

(define *map-titles* '())

(define (map-title-sym id)
  (cond ((symbol? id) id)
        ((string? id) (string->symbol id))
        (else #f)))

(define (map-title-key id)
  (let* ((mid (map-title-sym id))
         (m (if mid (map-get mid) #f)))
    (string-append (if mid (symbol->string mid) "unknown") "/"
                   (number->string (if m (table-ref m 'seed 0) 0)) "/"
                   (if m (table-ref m 'theme "forest") "forest"))))

(define (map-title-enabled? id)
  (let* ((mid (map-title-sym id))
         (m (if mid (map-get mid) #f)))
    (and m (table-ref m 'pcg-title #f))))

(define (map-title-entry id)
  (alist-get *map-titles* (map-title-key id)))

(define (map-title-hit? e)
  (and (pair? e) (pair? (cdr e)) (pair? (cddr e))
       (string? (car e)) (tier-serves? (cadr e))))

(define (map-title-put! id text source)
  (set! *map-titles*
        (alist-put *map-titles* (map-title-key id)
                   (list text *ai-quality* source)))
  (list text source))

(define (map-title-tokens)
  (cond ((eq? *ai-quality* 'low) 16)
        ((eq? *ai-quality* 'high) 32)
        (else 24)))

(define (map-title-theme id)
  (let* ((m (map-get (map-title-sym id)))
         (theme (if m (table-ref m 'theme "forest") "forest")))
    (table-ref *map-theme-labels* (string->symbol theme) theme)))

(define (map-title-prompt id)
  (let* ((m (map-get (map-title-sym id)))
         (name (if m (table-ref m 'name "") ""))
         (author (if m (table-ref m 'sign-text "") "")))
    (string-fill *map-title-template*
      (list (cons "{sys}" *map-title-sys*)
            (cons "{name}" name)
            (cons "{theme}" (map-title-theme id))
            (cons "{author}" author)))))

;; The model sometimes wraps the name in quotes or adds a full stop. Keep the
;; first short piece only; 18 bytes is six Chinese characters at most, well
;; above the 2–4 the prompt asks for.
(define (map-title-clean text)
  (let* ((s (if (string? text) text ""))
         (a (string-replace-all s "\"" ""))
         (b (string-replace-all a "“" ""))
         (c (string-replace-all b "”" ""))
         (d (string-replace-all c "「" ""))
         (e (string-replace-all d "」" ""))
         (f (string-replace-all e "。" ""))
         (g (string-replace-all f "，" ""))
         (h (string-replace-all g " " ""))
         (i (string-replace-all h "\n" "")))
    (if (> (string-length i) 18) (substring i 0 18) i)))

;; (map-title:for id) → (title source) | #f
;; source ∈ llm | cache | stub | fallback. #f means "no generated title here".
(define (map-title:for id)
  (if (not (map-title-enabled? id))
      #f
      (let ((hit (map-title-entry id)))
        (cond ((map-title-hit? hit) (list (car hit) (caddr hit)))
              ((not (ai-asks?)) #f)
              (else
                (let ((clean (map-title-clean
                               (generate-line (map-title-prompt id)
                                              (map-title-tokens)))))
                  (if (string=? clean "")
                      (begin (map-title-put! id "" "fallback") #f)
                      (map-title-put! id clean "llm"))))))))

;; (map-text:host-title host default) — entity ids on generated maps are
;; "<map>:sign" / "<map>:ancient-tree"; a colon is the marker. Authored
;; fixtures have bare ids and keep their type name ("木牌" etc.).
(define (map-text:host-title host default)
  (let* ((s (cond ((symbol? host) (symbol->string host))
                  ((string? host) host)
                  (else "")))
         (i (string-index s ":")))
    (if i
        (let ((t (map-title:for (substring s 0 i))))
          (if t (car t) default))
        default)))

(define (reset-map-text!)
  (set! *map-titles* '()))

;; ---- bridge entries ---------------------------------------------------------
;; (title source key); source = none when nothing is cached yet.
(define (game:debug-map-title id)
  (let ((e (map-title-entry (map-title-sym id))))
    (list (if (map-title-hit? e) (car e) "")
          (if e (caddr e) "none")
          (map-title-key id))))

;; Injection point for acceptance: a stubbed name is a high-tier cache entry,
;; so it wins at every quality setting and never calls the model.
(define (game:debug-set-map-title id title)
  (map-title-put! (map-title-sym id)
                  (if (string? title) (map-title-clean title) "")
                  "stub")
  (game:debug-map-title id))

;; The prompt without running the model (same contract as debug-talk-prompt).
(define (game:debug-map-title-prompt id)
  (if (map-title-enabled? (map-title-sym id))
      (map-title-prompt (map-title-sym id))
      ""))

;; Model smoke: generate without waiting for the player to walk to a sign.
(define (game:debug-gen-map-title id)
  (map-title:for (map-title-sym id)))

(register-save-slot! 'map-titles (lambda () *map-titles*)
  (lambda (v) (set! *map-titles* (if v v '()))) '())
