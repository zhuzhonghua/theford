;; llm.scm — optional local-model plumbing (scmllama) and output cleanup.
;;
;; The game is fully playable without a model: *use-llm* stays #f and every
;; NPC falls back to a placeholder. No pcall anywhere on purpose: the VM call
;; boundary already catches everything (scm_apply reports an error string to
;; Godot), and degradation happens there — a failed boot means canned lines,
;; a failed turn means the silent-turn message. Internal helpers are written
;; plainly.

(require "game.util")

;; ---- raw output cleanup -----------------------------------------------------

;; Drop Qwen3 think blocks and special tokens from raw generation output.
(define *think-open* "<think>")
(define *think-close* "</think>")

(define (strip-think text)
  (let ((start (string-index text *think-open*)))
    (cond ((not start) text)
          (else
            (let ((end (string-index-from text *think-close* start)))
              (cond ((not end) (substring text 0 start))
                    (else (strip-think
                            (string-append (substring text 0 start)
                                           (substring text end (string-length text)))))))))))

(define (strip-special text)
  (let ((clean (strip-think text)))
    (let ((start (string-index clean "<|im_start|>")))
      (if (not start)
          clean
          (let ((eos (string-index clean "<|im_end|>")))
            (if eos (substring clean 0 eos) clean))))))

;; ---- single-line replies -----------------------------------------------------
;; The prompt asks for one short line; Qwen still sometimes writes paragraphs.
;; Scheme decides what the village actually hears: collapse the whitespace and
;; keep the first sentence. Strings here are UTF-8 byte strings, so punctuation
;; is found with string-index (whole 3-byte needles), never one byte at a time.
;; The stream may still show raw tokens; the stored/replayed line is one line.
;; A very high defensive cap only guards against a runaway no-punctuation reply.
(define *line-hard-max* 600)

(define (collapse-space s)
  (let ((n (string-length s)))
    (let loop ((i 0) (acc "") (pending #f))
      (if (= i n)
          acc
          (if (whitespace? (string-ref s i))
              (loop (+ i 1) acc #t)
              (loop (+ i 1)
                    (string-append acc
                                   (if (and pending (not (string=? acc ""))) " " "")
                                   (substring s i (+ i 1)))
                    #f))))))

(define (end-after s needle)
  (let ((i (string-index s needle)))
    (if i (+ i (string-length needle)) #f)))

(define (earliest-index a b)
  (cond ((not a) b)
        ((not b) a)
        ((< a b) a)
        (else b)))

(define (sentence-end s)
  (let ((a (end-after s "。"))
        (b (end-after s "！"))
        (c (end-after s "？"))
        (d (end-after s "!"))
        (e (end-after s "?")))
    (earliest-index (earliest-index (earliest-index a b) c)
                    (earliest-index d e))))

;; The local model occasionally code-switches into English inside a Chinese
;; line ("这味道 smells 怪"). The village speaks Chinese: drop ASCII letter runs
;; before the one-line cleanup, so a slip never reaches the dialogue box. Latin
;; is never content in this game (names, items and quests are all Chinese).
(define *latin-letters*
  "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")

(define (strip-latin s)
  (let ((n (string-length s)))
    (let loop ((i 0) (acc ""))
      (if (= i n)
          acc
          (let ((c (substring s i (+ i 1))))
            (if (string-index *latin-letters* c)
                (loop (+ i 1) acc)
                (loop (+ i 1) (string-append acc c))))))))

(define (tidy-line text)
  (let ((s (collapse-space (string-trim (strip-latin text)))))
    (if (string=? s "") ""
        (let ((end (sentence-end s)))
          (let ((one (if end (substring s 0 end) s)))
            (if (> (string-length one) *line-hard-max*)
                (substring one 0 *line-hard-max*)
                one))))))

;; Debug hook: acceptance feeds a deliberately long/paragraph reply and asserts
;; that the deterministic cleanup turns it into one short line.
(define (game:debug-tidy text)
  (if (string? text) (tidy-line text) ""))

;; ---- AI quality -------------------------------------------------------------
;; How much the local model does, mirroring the reference's AI setting: a
;; player preference (not world state, so never saved) with three levels.
;; There is no "off": the GGUF ships with the product and boot failure blocks
;; entry in the shell. A level only sets the generation budget and which
;; learned answers may be replayed:
;;   low     short replies (64 tokens)
;;   medium  default (120 tokens)
;;   high    long replies (200 tokens)
;; A learned line remembers the level it was made at: a higher answer serves
;; every lower setting, a lower one never serves a higher. Entries made before
;; tiers existed count as medium.
(define *ai-quality* 'medium)

;; 1..3 and names are both accepted. off / 0 are rejected to low: the product
;; always boots the local model, so there is no silent tier to disable it.
(define (quality-of x)
  (cond ((eq? x 'low) 'low)
        ((eq? x 'medium) 'medium)
        ((eq? x 'high) 'high)
        ((number? x)
         (cond ((<= x 1) 'low)
               ((= x 2) 'medium)
               (else 'high)))
        ((string? x)
         (cond ((or (string=? x "0") (string=? x "off") (string=? x "1") (string=? x "low")) 'low)
               ((or (string=? x "2") (string=? x "medium")) 'medium)
               ((or (string=? x "3") (string=? x "high")) 'high)
               (else 'medium)))
        (else 'medium)))

(define (quality-allows-ai?) #t)

(define (quality-tokens)
  (cond ((eq? *ai-quality* 'low) 64)
        ((eq? *ai-quality* 'high) 200)
        (else 120)))

(define (quality-rank)
  (cond ((eq? *ai-quality* 'low) 1)
        ((eq? *ai-quality* 'high) 3)
        (else 2)))

(define (tier-rank tier)
  (cond ((eq? tier 'low) 1)
        ((eq? tier 'medium) 2)
        ((eq? tier 'high) 3)
        (else 2)))

;; Does an answer made at `tier` serve the current setting? Higher tiers
;; serve lower settings; lower answers never serve a higher setting.
(define (tier-serves? tier)
  (>= (tier-rank tier) (quality-rank)))

;; ---- model / llm infra ------------------------------------------------------

(define *model-path* #f)
(define *use-llm* #f)
(define *model* #f)
(define *ctx* #f)
(define *smpl* #f)
;; Optional post-boot hook. The debug module (gm.scm) installs a thunk here
;; that creates its own samplers once the model is loaded; deleting gm.scm
;; leaves this #f and the game runs unchanged.
(define *post-boot-hook* #f)
;; Shown in the mechanism HUD: which local model the village is speaking with.
(define *model-desc* "")
(define *llama-version* "")
;; llm-perf hash-table of the latest generation (prefill/decode t/s), or #f.
(define *last-perf* #f)
;; The host's token sink (a native fn registered by the extension). Bound at
;; boot so a host without it fails there, not on the first generated token.
(define *stream-sink* #f)

(define (game:set-model-path path)
  (set! *model-path* path))

;; The player's AI setting. Returning engine-info lets the bridge refresh the
;; HUD from one reply. The model is always booted at startup; changing tier
;; never unloads it.
(define (game:set-ai-quality q)
  (set! *ai-quality* (quality-of q))
  (if (and (quality-allows-ai?) (not *use-llm*) (string? *model-path*))
      (boot-llm))
  (game:engine-info))

(define (ai-asks?)
  (and *use-llm* (quality-allows-ai?)))

(define (boot-llm)
  ;; Host contract first: the extension registers `llm-stream-push`; the bare
  ;; CLI vm does not, so this reference raises "undefined global var" here at
  ;; boot instead of mid-generation. That forbids model use without the
  ;; extension while canned-line play still works everywhere.
  (set! *stream-sink* llm-stream-push)
  (llm-quiet! #t)
  (set! *model* (llm-model-load *model-path*))
  (set! *ctx* (llm-context-new *model* (list (cons 'n-ctx 1024))))
  (set! *smpl* (llm-sampler-new *model*
                                (list (cons 'temp 0.85)
                                      (cons 'top-k 40)
                                      (cons 'top-p 0.92)
                                      (cons 'penalty-last-n 64)
                                      (cons 'penalty-repeat 1.15)
                                      (cons 'penalty-freq 0.4)
                                      (cons 'penalty-present 0.2))))
  ;; Metadata is safe here: if model-load succeeded the handle is valid,
  ;; and llm-model-info/llm-version never throw on a valid handle.
  (set! *llama-version* (llm-version))
  (set! *model-desc*
        (hash-table-ref (llm-model-info *model*) "desc"))
  (set! *use-llm* #t)
  (if *post-boot-hook* (*post-boot-hook*))
  )

(define (game:boot)
  (if (string? *model-path*)
      (begin
        (boot-llm)
        *use-llm*)
      #f))

;; (model-desc use-llm? llama.cpp-version quality) — read by the bridge for the HUD.
(define (game:engine-info)
  (list (if (string? *model-desc*) *model-desc* "")
        (if *use-llm* #t #f)
        (if (string? *llama-version*) *llama-version* "")
        (symbol->string *ai-quality*)))

(define (generate-line prompt tokens)
  ;; Any error aborts the whole turn; the call boundary degrades it to the
  ;; silent-turn line. talk.scm only touches history/cache after this
  ;; returns, so a mid-generation failure leaves no half-updated state.
  ;; Each turn rebuilds the prompt from history, so start from a clean KV
  ;; cache: otherwise cached tokens accumulate across turns and eventually
  ;; overflow n-ctx. Perf counters are per-turn too.
  (llm-reset *ctx*)
  (llm-perf-reset *ctx*)
  (let ((text (tidy-line
                (strip-special
                  (llm-generate
                    *ctx* *smpl* prompt
                    (stream-callback)
                    (list (cons 'max-tokens tokens)
                          (cons 'parse-special #t)))))))
    (snapshot-perf)
    text))

;; Snapshot the perf table into a plain (prefill decode) pair. Done once,
;; right where the context is known good, so the HUD path is a plain read.
(define (snapshot-perf)
  (let ((t (llm-perf *ctx*)))
    (set! *last-perf* (list (hash-table-ref t "prefill-tps")
                            (hash-table-ref t "decode-tps")))))

;; (prefill-tps decode-tps) of the latest LLM generation; zeros for canned
;; turns, so the HUD never shows a stale model speed next to a scripted line.
(define (game:last-perf)
  (if *last-perf* *last-perf* (list 0.0 0.0)))

;; Per-token streaming: forward human-visible pieces to the host (Godot
;; drains them live), while llm-generate keeps collecting the full text.
;; Qwen3 think-blocks and special-token markers are muted on the way out.
;; *stream-sink* is the host's registered push fn, bound in boot-llm.
(define (stream-callback)
  (let ((sup #f))
    (lambda (piece)
      (cond ((string-index piece "etak") (set! sup #t))
            (sup (let ((e (string-index piece "=>")))
                   (if e (set! sup #f))))
            ((string-index piece "<|"))
            (else (*stream-sink* piece)))
      #t)))
