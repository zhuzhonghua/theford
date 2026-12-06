;; economy.scm — 统一经济：铜钱、商贩卖买、熟人折扣与无套利校验。
;;
;; Scheme owns every number and every decision: the panel only paints rows and
;; forwards clicks. Prices come from data/economy.scm; the relation tier is read
;; from relation.scm, the bag from inventory.scm, and the clock is not involved.
;; The model never sets a price, a coin count or a trade result.
;;
;; Bridge surface:
;;   game:coins                       → N (整数文)
;;   game:shop npc-id                 → (coins title tier rows discount-percent)
;;     row = (id name icon buy-price sell-price have can-buy can-sell)
;;     A price of 0 means that side of the trade is not offered here.
;;   game:buy npc-id type n           → (ok? reason coins)
;;   game:sell npc-id type n          → (ok? reason coins)
;;   game:economy-audit               → ((id sell-price ingredient-buy-cost safe?) ...)
;;   game:debug-coins n               → N (GM / acceptance only)
;;
;; Both intents check everything before touching state: unknown shop/item,
;; quantity, coins, bag room (buy) or carried count (sell). A failed trade
;; leaves coins and the bag exactly as they were.

(require "game.util")
(require "game.data.economy")
(require "game.data.types")
(require "game.data.relations")
(require "game.inventory")
(require "game.relation")

;; ---- state ------------------------------------------------------------------

(define *coins* *economy-starting-coins*)

(define (reset-economy!)
  (set! *coins* *economy-starting-coins*))

;; ---- prices -----------------------------------------------------------------

(define (base-price type)
  (let ((p (table-ref *economy-prices* type #f)))
    (if (number? p) p 0)))

(define (ceil-div a b)
  (quotient (+ a (- b 1)) b))

;; Highest discount any tier can reach. The audit uses this worst case so a
;; data edit cannot create an arbitrage that only opens up at 亲近.
(define (best-discount)
  (let loop ((tiers *relation-tier-order*) (best 0))
    (cond ((null? tiers) best)
          (else
           (let ((d (table-ref *shop-discount* (car tiers) 0)))
             (loop (cdr tiers) (if (> d best) d best)))))))

(define (discount-percent npc)
  (let ((d (table-ref *shop-discount* (relation-tier npc) 0)))
    (if (number? d) d 0)))

;; 买入价向上取整，避免折扣算出半文钱。
(define (buy-price npc type discount)
  (let ((base (base-price type)))
    (if (= base 0)
        0
        (ceil-div (* base *buy-rate* (- 100 discount)) 10000))))

;; 卖出价向下取整；对所有商贩一致，防止倒卖赚差价。
(define (sell-price type)
  (quotient (* (base-price type) *sell-rate*) 100))

;; ---- shops ------------------------------------------------------------------

(define (shop-def npc)
  (table-ref *shops* npc #f))

(define (shopkeeper? npc)
  (if (shop-def npc) #t #f))

(define (shop-field npc key default)
  (let ((s (shop-def npc)))
    (if s (table-ref s key default) default)))

(define (shop-offers npc)
  (let ((s (shop-def npc)))
    (if s (table-ref s 'sells '()) '())))

(define (shop-buys npc)
  (let ((s (shop-def npc)))
    (if s (table-ref s 'buys '()) '())))

;; One row per item, sells first. A buy-only material shows a 0 买入 price;
;; a sell-only item shows a 0 卖出 price. 0 = that side is not offered here.
(define (merge-types sells buys)
  (let loop ((xs buys) (out sells))
    (cond ((null? xs) out)
          ((member (car xs) out) (loop (cdr xs) out))
          (else (loop (cdr xs) (append out (list (car xs))))))))

(define (shop-row npc type discount)
  (let* ((offered (if (member type (shop-offers npc)) #t #f))
         (taken (if (member type (shop-buys npc)) #t #f))
         ;; A type can be in the merged row because it sits on the other side
         ;; of the ledger. Zero that side out so the painted button agrees
         ;; with game:buy / game:sell instead of offering a trade that would
         ;; be rejected on click.
         (buy (if offered (buy-price npc type discount) 0))
         (sell (if taken (sell-price type) 0))
         (have (bag-count type))
         (sprite (type-field type 'sprite "")))
    (list (symbol->string type)
          (type-name type)
          (if sprite sprite "")
          buy
          sell
          have
          (if (and (> buy 0) (>= *coins* buy) (bag-fits? type 1)) #t #f)
          (if (and (> sell 0) (>= have 1)) #t #f))))

(define (game:shop npc-string)
  (let* ((npc (string->symbol npc-string))
         (def (shop-def npc)))
    (if (not def)
        (list *coins* "" "" '() 0)
        (let ((discount (discount-percent npc)))
          (list *coins*
                (table-ref def 'title "小铺")
                (relation-label npc)
                (map (lambda (t) (shop-row npc t discount))
                     (merge-types (shop-offers npc) (shop-buys npc)))
                ;; Appended, not inserted: existing callers keep rows at [3].
                discount)))))

;; ---- intents ----------------------------------------------------------------

;; 买入：货单里有 + 钱够 + 背包放得下。全部检查通过后才扣钱、入包。
(define (game:buy npc-string type-string n)
  (let* ((npc (string->symbol npc-string))
         (type (string->symbol type-string))
         (count (if (and (number? n) (> n 0)) n 0))
         (unit (buy-price npc type (discount-percent npc))))
    (cond ((not (shop-def npc)) (list #f "unknown" *coins*))
          ((not (member type (shop-offers npc))) (list #f "not-sold" *coins*))
          ((= count 0) (list #f "bad-count" *coins*))
          ((= unit 0) (list #f "not-sold" *coins*))
          ((< *coins* (* unit count)) (list #f "poor" *coins*))
          ((not (bag-fits? type count)) (list #f "full" *coins*))
          (else
           (set! *coins* (- *coins* (* unit count)))
           (bag-add! type count)
           (list #t "ok" *coins*)))))

;; 卖出：只收货单上声明的货物，先点清背包再给钱。
(define (game:sell npc-string type-string n)
  (let* ((npc (string->symbol npc-string))
         (type (string->symbol type-string))
         (count (if (and (number? n) (> n 0)) n 0))
         (unit (sell-price type)))
    (cond ((not (shop-def npc)) (list #f "unknown" *coins*))
          ((not (member type (shop-buys npc))) (list #f "not-bought" *coins*))
          ((= count 0) (list #f "bad-count" *coins*))
          ((= unit 0) (list #f "not-bought" *coins*))
          ((< (bag-count type) count) (list #f "short" *coins*))
          (else
           (bag-remove! type count)
           (set! *coins* (+ *coins* (* unit count)))
           (list #t "ok" *coins*)))))

;; ---- no-arbitrage audit -----------------------------------------------------

;; Cheapest legal buying price for `type` across all shops at the best tier.
;; #f when nobody sells it: a recipe using such an ingredient cannot be bought
;; into, so it cannot be an arbitrage even if its product sells for a lot.
(define (cheapest-buy type)
  (let loop ((rows (hash-table->alist *shops*)) (best #f))
    (cond ((null? rows) best)
          ((member type (table-ref (cdar rows) 'sells '()))
           (let ((p (buy-price (caar rows) type (best-discount))))
             (loop (cdr rows) (if (or (not best) (< p best)) p best))))
          (else (loop (cdr rows) best)))))

(define (best-sell type)
  (let loop ((rows (hash-table->alist *shops*)) (best 0))
    (cond ((null? rows) best)
          ((member type (table-ref (cdar rows) 'buys '()))
           (let ((p (sell-price type)))
             (loop (cdr rows) (if (> p best) p best))))
          (else (loop (cdr rows) best)))))

(define (ingredient-cost needs)
  (let loop ((xs needs) (total 0))
    (cond ((null? xs) total)
          (else
           (let ((p (cheapest-buy (caar xs))))
             (if p
                 (loop (cdr xs) (+ total (* p (cadr (car xs)))))
                 ;; This ingredient cannot be bought; no arbitrage path exists.
                 ;; Stop here — carrying #f into the next addition would fail.
                 #f))))))

;; Every priced craftable recipe gets one row. `safe?` is #t when the product
;; cannot be sold, some ingredient cannot be bought, or buying the ingredients
;; costs at least as much as selling the product (best tiers included).
(define (economy-audit-rows)
  (let loop ((rows (hash-table->alist *types*)) (out '()))
    (cond ((null? rows) (reverse out))
          (else
           (let* ((id (caar rows))
                  (t (cdar rows))
                  (makeup (table-ref t 'makeup #f))
                  (station (table-ref t 'station #f))
                  (sell (best-sell id)))
             (if (and makeup station)
                 (let* ((cost (ingredient-cost makeup))
                        (safe (or (= sell 0)
                                  (not cost)
                                  (>= cost sell))))
                   (loop (cdr rows)
                         (cons (list (symbol->string id) sell
                                     (if cost cost 0) (if safe #t #f))
                               out)))
                 (loop (cdr rows) out)))))))

(define (game:economy-audit)
  (economy-audit-rows))

;; ---- bridge / debug ---------------------------------------------------------

(define (game:coins)
  *coins*)

(define (game:debug-coins n)
  (if (number? n)
      (set! *coins* n))
  *coins*)

;; ---- save slot --------------------------------------------------------------

(register-save-slot! 'economy (lambda () *coins*)
  (lambda (v) (if (number? v) (set! *coins* v))) *economy-starting-coins*)
